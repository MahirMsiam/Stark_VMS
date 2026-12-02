package com.starkgroup.vms.service;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.orm.ObjectOptimisticLockingFailureException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.dto.DriverRequest;
import com.starkgroup.vms.dto.DriverResponse;
import com.starkgroup.vms.dto.DriverSearch;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.entity.Driver;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.repository.DriverRepository;
import com.starkgroup.vms.repository.DriverSpecifications;

/** Driver business rules. The only place drivers are created, changed or deleted. */
@Service
@Transactional
public class DriverService {

	private final DriverRepository repository;
	private final ExpiryRules expiry;
	private final AuditLog audit;

	public DriverService(DriverRepository repository, ExpiryRules expiry, AuditLog audit) {
		this.repository = repository;
		this.expiry = expiry;
		this.audit = audit;
	}

	/** @param personal whether the caller may see phone, licence number and address (admins only) */
	@Transactional(readOnly = true)
	public PageResponse<DriverResponse> search(DriverSearch search, boolean personal) {
		Sort sort = Sort.by(Sort.Direction.fromString(search.direction()), search.sort());
		if (!"id".equals(search.sort())) {
			sort = sort.and(Sort.by("id")); // ties keep a fixed order, so pages never repeat or skip rows
		}
		var spec = DriverSpecifications.matching(search, expiry.today(), expiry.soonDays(), personal);
		return PageResponse.from(repository.findAll(spec, PageRequest.of(search.page(), search.size(), sort)),
				driver -> toResponse(driver, personal));
	}

	@Transactional(readOnly = true)
	public DriverResponse findById(Long id, boolean personal) {
		return toResponse(getDriver(id), personal);
	}

	public DriverResponse create(DriverRequest request) {
		if (repository.existsByLicenceNumber(request.licenceNumber())) {
			throw duplicateLicence(request.licenceNumber());
		}
		Driver driver = save(Driver.create(request.fullName(), request.phone(), request.licenceNumber(),
				request.licenceExpiry(), request.status(), request.address()));
		audit.record("CREATE", "driver", driver.getId());
		return toResponse(driver, true);
	}

	public DriverResponse update(Long id, DriverRequest request) {
		Driver driver = getDriver(id);
		// Checked first: a stale form must be told to reload, whatever else is wrong with it.
		if (request.version() == null || request.version() != driver.getVersion()) {
			throw stale(id);
		}
		if (repository.existsByLicenceNumberAndIdNot(request.licenceNumber(), id)) {
			throw duplicateLicence(request.licenceNumber());
		}
		driver.update(request.fullName(), request.phone(), request.licenceNumber(), request.licenceExpiry(),
				request.status(), request.address());
		Driver saved = save(driver);
		audit.record("UPDATE", "driver", id);
		return toResponse(saved, true);
	}

	public void delete(Long id) {
		repository.delete(getDriver(id));
		audit.record("DELETE", "driver", id);
	}

	private DriverResponse toResponse(Driver driver, boolean personal) {
		return DriverResponse.from(driver, expiry.statusOf(driver.getLicenceExpiry()), null, personal);
	}

	private Driver getDriver(Long id) {
		return repository.findById(id).orElseThrow(() -> new ResourceNotFoundException("Driver " + id + " not found"));
	}

	/** The database is the final guard for both rules: the unique key for the licence, the version column for edits. */
	private Driver save(Driver driver) {
		try {
			return repository.saveAndFlush(driver);
		} catch (ObjectOptimisticLockingFailureException ex) {
			throw stale(driver.getId());
		} catch (DataIntegrityViolationException ex) {
			if (String.valueOf(ex.getMostSpecificCause().getMessage()).toLowerCase().contains("uk_drivers_licence_number")) {
				throw duplicateLicence(driver.getLicenceNumber());
			}
			throw ex;
		}
	}

	private static ConflictException duplicateLicence(String licence) {
		return new ConflictException("DUPLICATE_LICENCE_NUMBER", "Licence number " + licence + " is already registered");
	}

	private static ConflictException stale(Long id) {
		return new ConflictException("STALE_VERSION", "Driver " + id + " was changed by someone else. Reload it and try again.");
	}
}

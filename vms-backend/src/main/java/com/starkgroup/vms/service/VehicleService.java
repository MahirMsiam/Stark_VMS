package com.starkgroup.vms.service;

import java.util.EnumMap;
import java.util.Map;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.orm.ObjectOptimisticLockingFailureException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.dto.VehicleRequest;
import com.starkgroup.vms.dto.VehicleResponse;
import com.starkgroup.vms.dto.VehicleSearch;
import com.starkgroup.vms.dto.VehicleSummary;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.exception.DuplicateVehicleNumberException;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.exception.StaleVehicleException;
import com.starkgroup.vms.exception.UnknownCompanyException;
import com.starkgroup.vms.repository.CompanyRepository;
import com.starkgroup.vms.repository.DocumentRepository;
import com.starkgroup.vms.repository.MaintenanceRepository;
import com.starkgroup.vms.repository.VehicleAssignmentRepository;
import com.starkgroup.vms.repository.VehicleRepository;
import com.starkgroup.vms.repository.VehicleSpecifications;

/** Vehicle business rules. The only place vehicles are created, changed or deleted. */
@Service
@Transactional
public class VehicleService {

	private final VehicleRepository repository;
	private final CompanyRepository companies;
	private final VehicleAssignmentRepository assignments;
	private final MaintenanceRepository maintenance;
	private final DocumentRepository documents;
	private final AuditLog audit;

	public VehicleService(VehicleRepository repository, CompanyRepository companies, VehicleAssignmentRepository assignments,
			MaintenanceRepository maintenance, DocumentRepository documents, AuditLog audit) {
		this.repository = repository;
		this.companies = companies;
		this.assignments = assignments;
		this.maintenance = maintenance;
		this.documents = documents;
		this.audit = audit;
	}

	@Transactional(readOnly = true)
	public PageResponse<VehicleResponse> search(VehicleSearch search) {
		Sort sort = Sort.by(Sort.Direction.fromString(search.direction()), search.sort());
		if (!"id".equals(search.sort())) {
			sort = sort.and(Sort.by("id")); // vehicles tied on the sort field keep a fixed order, so pages never repeat or skip rows
		}
		return PageResponse.from(
				repository.findAll(VehicleSpecifications.matching(search), PageRequest.of(search.page(), search.size(), sort)),
				VehicleResponse::from);
	}

	@Transactional(readOnly = true)
	public VehicleSummary summary() {
		Map<VehicleStatus, Long> byStatus = new EnumMap<>(VehicleStatus.class);
		for (VehicleStatus status : VehicleStatus.values()) {
			byStatus.put(status, 0L);
		}
		repository.countByStatus().forEach(row -> byStatus.put(row.getStatus(), row.getCount()));
		return new VehicleSummary(byStatus.values().stream().mapToLong(Long::longValue).sum(), byStatus);
	}

	@Transactional(readOnly = true)
	public VehicleResponse findById(Long id) {
		return VehicleResponse.from(getVehicle(id));
	}

	public VehicleResponse create(VehicleRequest request) {
		String number = request.vehicleNumber(); // already normalized by VehicleRequest
		String company = listedCompany(request.company());
		if (repository.existsByVehicleNumber(number)) {
			throw new DuplicateVehicleNumberException(number);
		}
		VehicleResponse saved = save(Vehicle.create(number, company, request.type(), request.brand(),
				request.model(), request.status()));
		audit.record("CREATE", "vehicle", saved.id(), saved.id());
		return saved;
	}

	public VehicleResponse update(Long id, VehicleRequest request) {
		Vehicle vehicle = getVehicle(id);
		// Checked first: a stale form must be told to reload, whatever else is wrong with it.
		if (request.version() == null || request.version() != vehicle.getVersion()) {
			throw new StaleVehicleException(id);
		}
		if (request.status() == VehicleStatus.INACTIVE && vehicle.getDriver() != null) {
			throw new ConflictException("VEHICLE_HAS_DRIVER", "Unassign the driver before setting the vehicle to Inactive");
		}
		String number = request.vehicleNumber(); // already normalized by VehicleRequest
		String company = listedCompany(request.company());
		if (repository.existsByVehicleNumberAndIdNot(number, id)) {
			throw new DuplicateVehicleNumberException(number);
		}
		vehicle.update(number, company, request.type(), request.brand(), request.model(), request.status());
		VehicleResponse saved = save(vehicle);
		audit.record("UPDATE", "vehicle", id, id);
		return saved;
	}

	public void delete(Long id) {
		Vehicle vehicle = getVehicle(id);
		// A vehicle with history (drivers, maintenance or documents) is retired (Inactive), never deleted.
		if (assignments.existsByVehicleId(id)) {
			throw hasHistory(vehicle, "assignment");
		}
		if (maintenance.existsByVehicleId(id)) {
			throw hasHistory(vehicle, "maintenance");
		}
		if (documents.existsByVehicleId(id)) {
			throw hasHistory(vehicle, "document");
		}
		repository.delete(vehicle);
		audit.record("DELETE", "vehicle", id, id);
	}

	private static ConflictException hasHistory(Vehicle vehicle, String kind) {
		return new ConflictException("VEHICLE_HAS_HISTORY", "Vehicle " + vehicle.getVehicleNumber() + " has " + kind
				+ " history and cannot be deleted. Set it to Inactive instead.");
	}

	/** The company as the list spells it. The foreign key on vehicles.company is the final guard. */
	private String listedCompany(String name) {
		return companies.findCanonicalName(name).orElseThrow(UnknownCompanyException::new);
	}

	private Vehicle getVehicle(Long id) {
		return repository.findById(id)
				.orElseThrow(() -> new ResourceNotFoundException("Vehicle " + id + " not found"));
	}

	/**
	 * The database is the final guard for both rules: two simultaneous requests can both pass the checks above.
	 * The unique key catches a duplicate number; the version column catches a concurrent edit.
	 */
	private VehicleResponse save(Vehicle vehicle) {
		try {
			return VehicleResponse.from(repository.saveAndFlush(vehicle));
		} catch (ObjectOptimisticLockingFailureException ex) {
			throw new StaleVehicleException(vehicle.getId());
		} catch (DataIntegrityViolationException ex) {
			if (isVehicleNumberConflict(ex)) {
				throw new DuplicateVehicleNumberException(vehicle.getVehicleNumber());
			}
			throw ex;
		}
	}

	/** MySQL and H2 both name the violated key in the message; only that key means "duplicate number". */
	private static boolean isVehicleNumberConflict(DataIntegrityViolationException ex) {
		String message = String.valueOf(ex.getMostSpecificCause().getMessage());
		return message.toLowerCase().contains("uk_vehicles_vehicle_number");
	}
}

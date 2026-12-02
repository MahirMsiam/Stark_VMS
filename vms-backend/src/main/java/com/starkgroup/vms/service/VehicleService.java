package com.starkgroup.vms.service;

import java.util.List;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Sort;
import org.springframework.orm.ObjectOptimisticLockingFailureException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.dto.VehicleRequest;
import com.starkgroup.vms.dto.VehicleResponse;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.exception.DuplicateVehicleNumberException;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.exception.StaleVehicleException;
import com.starkgroup.vms.exception.UnknownCompanyException;
import com.starkgroup.vms.repository.CompanyRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/** Vehicle business rules. The only place vehicles are created, changed or deleted. */
@Service
@Transactional
public class VehicleService {

	private final VehicleRepository repository;
	private final CompanyRepository companies;
	private final AuditLog audit;

	public VehicleService(VehicleRepository repository, CompanyRepository companies, AuditLog audit) {
		this.repository = repository;
		this.companies = companies;
		this.audit = audit;
	}

	@Transactional(readOnly = true)
	public List<VehicleResponse> findAll() {
		return repository.findAll(Sort.by("id")).stream().map(VehicleResponse::from).toList();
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
		audit.record("CREATE", "vehicle", saved.id());
		return saved;
	}

	public VehicleResponse update(Long id, VehicleRequest request) {
		Vehicle vehicle = getVehicle(id);
		// Checked first: a stale form must be told to reload, whatever else is wrong with it.
		if (request.version() == null || request.version() != vehicle.getVersion()) {
			throw new StaleVehicleException(id);
		}
		String number = request.vehicleNumber(); // already normalized by VehicleRequest
		String company = listedCompany(request.company());
		if (repository.existsByVehicleNumberAndIdNot(number, id)) {
			throw new DuplicateVehicleNumberException(number);
		}
		vehicle.update(number, company, request.type(), request.brand(), request.model(), request.status());
		VehicleResponse saved = save(vehicle);
		audit.record("UPDATE", "vehicle", id);
		return saved;
	}

	public void delete(Long id) {
		repository.delete(getVehicle(id));
		audit.record("DELETE", "vehicle", id);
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

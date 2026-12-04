package com.starkgroup.vms.service;

import java.time.Clock;
import java.time.Instant;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.dao.ConcurrencyFailureException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.config.CurrentUser;
import com.starkgroup.vms.dto.AssignDriverRequest;
import com.starkgroup.vms.dto.AssignmentResponse;
import com.starkgroup.vms.dto.PageParams;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.dto.VehicleResponse;
import com.starkgroup.vms.entity.Driver;
import com.starkgroup.vms.entity.DriverStatus;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleAssignment;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.repository.DriverRepository;
import com.starkgroup.vms.repository.VehicleAssignmentRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/**
 * Who drives which vehicle. The ONLY writer of the assignment history and of Vehicle.driver: both change in one
 * transaction, so the log always agrees with the vehicle. Two keys back this up in the database: UNIQUE(vehicles.driver_id)
 * (one vehicle per driver, whatever two simultaneous requests saw) and the vehicle's version column.
 */
@Service
@Transactional
public class AssignmentService {

	private final VehicleRepository vehicles;
	private final DriverRepository drivers;
	private final VehicleAssignmentRepository assignments;
	private final ExpiryRules expiry;
	private final Clock clock;
	private final AuditLog audit;

	public AssignmentService(VehicleRepository vehicles, DriverRepository drivers, VehicleAssignmentRepository assignments,
			ExpiryRules expiry, Clock clock, AuditLog audit) {
		this.vehicles = vehicles;
		this.drivers = drivers;
		this.assignments = assignments;
		this.expiry = expiry;
		this.clock = clock;
		this.audit = audit;
	}

	/** Assigns a driver, or changes the current one (the old assignment is closed, never deleted). */
	public VehicleResponse assign(Long vehicleId, AssignDriverRequest request) {
		Vehicle vehicle = getVehicle(vehicleId);
		requireCurrentVersion(vehicle, request.vehicleVersion());
		Driver driver = drivers.findById(request.driverId())
				.orElseThrow(() -> new ResourceNotFoundException("Driver " + request.driverId() + " not found"));
		Driver current = vehicle.getDriver();
		if (current != null && current.getId().equals(driver.getId())) {
			return VehicleResponse.from(vehicle); // already the driver: nothing to change, nothing to log
		}

		if (vehicle.getStatus() != VehicleStatus.ACTIVE) {
			throw new ConflictException("VEHICLE_NOT_ASSIGNABLE",
					"Vehicle " + vehicle.getVehicleNumber() + " is not Active, so it cannot be given a driver");
		}
		if (driver.getStatus() != DriverStatus.ACTIVE) {
			throw new ConflictException("DRIVER_NOT_ASSIGNABLE", driver.getFullName() + " is not Active");
		}
		if (expiry.statusOf(driver.getLicenceExpiry()) == ExpiryStatus.EXPIRED) {
			throw new ConflictException("DRIVER_NOT_ASSIGNABLE", driver.getFullName() + "'s licence has expired");
		}
		vehicles.findByDriverId(driver.getId()).ifPresent(other -> {
			throw alreadyDriving(driver, other.getVehicleNumber());
		});

		Instant now = Instant.now(clock);
		String by = CurrentUser.name();
		if (current != null) {
			closeCurrentAssignment(vehicle, now, by);
		}
		vehicle.assignDriver(driver);
		assignments.save(VehicleAssignment.open(vehicle, driver, now, by));
		VehicleResponse saved = flush(vehicle, driver);
		audit.record("ASSIGN", "vehicle", vehicleId, vehicleId);
		return saved;
	}

	public VehicleResponse unassign(Long vehicleId, Long vehicleVersion) {
		Vehicle vehicle = getVehicle(vehicleId);
		requireCurrentVersion(vehicle, vehicleVersion);
		if (vehicle.getDriver() == null) {
			return VehicleResponse.from(vehicle);
		}
		closeCurrentAssignment(vehicle, Instant.now(clock), CurrentUser.name());
		Driver driver = vehicle.getDriver();
		vehicle.removeDriver();
		VehicleResponse saved = flush(vehicle, driver);
		audit.record("UNASSIGN", "vehicle", vehicleId, vehicleId);
		return saved;
	}

	@Transactional(readOnly = true)
	public PageResponse<AssignmentResponse> historyOfVehicle(Long vehicleId, PageParams params) {
		if (!vehicles.existsById(vehicleId)) {
			throw new ResourceNotFoundException("Vehicle " + vehicleId + " not found");
		}
		return PageResponse.from(assignments.findByVehicleId(vehicleId, newestFirst(params)), AssignmentResponse::from);
	}

	@Transactional(readOnly = true)
	public PageResponse<AssignmentResponse> historyOfDriver(Long driverId, PageParams params) {
		if (!drivers.existsById(driverId)) {
			throw new ResourceNotFoundException("Driver " + driverId + " not found");
		}
		return PageResponse.from(assignments.findByDriverId(driverId, newestFirst(params)), AssignmentResponse::from);
	}

	// ---------- helpers ----------

	/** Newest first; rows with the same time keep a fixed order (higher id = later). */
	private static PageRequest newestFirst(PageParams params) {
		return PageRequest.of(params.page(), params.size(), Sort.by(Sort.Order.desc("assignedAt"), Sort.Order.desc("id")));
	}

	private Vehicle getVehicle(Long id) {
		return vehicles.findById(id).orElseThrow(() -> new ResourceNotFoundException("Vehicle " + id + " not found"));
	}

	/** A missing version counts as stale, like on a vehicle edit: the client must say what it last saw. */
	private static void requireCurrentVersion(Vehicle vehicle, Long version) {
		if (version == null || version != vehicle.getVersion()) {
			throw stale(vehicle.getId());
		}
	}

	private void closeCurrentAssignment(Vehicle vehicle, Instant at, String by) {
		VehicleAssignment open = assignments.findByVehicleIdAndEndedAtIsNull(vehicle.getId()).orElseThrow(
				() -> new IllegalStateException("Vehicle " + vehicle.getId() + " has a driver but no open assignment"));
		open.close(at, by);
	}

	/** The database is the final guard: the unique key catches two vehicles claiming one driver, the version column (or a lock conflict) a concurrent edit. */
	private VehicleResponse flush(Vehicle vehicle, Driver driver) {
		try {
			return VehicleResponse.from(vehicles.saveAndFlush(vehicle));
		} catch (ConcurrencyFailureException ex) {
			// A concurrent edit (version column) or, on some databases, a lock conflict or deadlock between racing
			// requests: either way the answer for the caller is "someone else got there first, try again", never a 500.
			throw stale(vehicle.getId());
		} catch (DataIntegrityViolationException ex) {
			if (String.valueOf(ex.getMostSpecificCause().getMessage()).toLowerCase().contains("uk_vehicles_driver_id")) {
				throw new ConflictException("DRIVER_ALREADY_ASSIGNED",
						driver.getFullName() + " was just assigned to another vehicle. Unassign them there first.");
			}
			throw ex;
		}
	}

	private static ConflictException alreadyDriving(Driver driver, String vehicleNumber) {
		return new ConflictException("DRIVER_ALREADY_ASSIGNED",
				driver.getFullName() + " already drives vehicle " + vehicleNumber + ". Unassign them there first.");
	}

	private static ConflictException stale(Long vehicleId) {
		return new ConflictException("STALE_VERSION", "Vehicle " + vehicleId + " was changed by someone else. Reload it and try again.");
	}
}

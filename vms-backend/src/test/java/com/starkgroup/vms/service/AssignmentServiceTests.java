package com.starkgroup.vms.service;

import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.springframework.dao.CannotAcquireLockException;
import org.springframework.dao.DeadlockLoserDataAccessException;

import com.starkgroup.vms.dto.AssignDriverRequest;
import com.starkgroup.vms.entity.Driver;
import com.starkgroup.vms.entity.DriverStatus;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.entity.VehicleType;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.repository.DriverRepository;
import com.starkgroup.vms.repository.VehicleAssignmentRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/** What the database cannot be made to do on demand in an integration test: report lock conflicts under contention. */
class AssignmentServiceTests {

	private final VehicleRepository vehicles = mock(VehicleRepository.class);
	private final DriverRepository drivers = mock(DriverRepository.class);
	private final VehicleAssignmentRepository assignments = mock(VehicleAssignmentRepository.class);
	private final Clock clock = Clock.fixed(Instant.parse("2026-12-03T06:00:00Z"), ZoneId.of("Asia/Dhaka"));
	private final AssignmentService service = new AssignmentService(vehicles, drivers, assignments, new ExpiryRules(clock, 30),
			clock, mock(AuditLog.class));

	/** A request that passes every rule and reaches the database write. */
	private void readyToWrite() {
		Vehicle vehicle = Vehicle.create("RACE-0001", "Stark Motors", VehicleType.CAR, "Toyota", "Premio", VehicleStatus.ACTIVE);
		Driver driver = Driver.create("Rahim Uddin", "+8801711123456", "DK-0001", LocalDate.parse("2099-01-01"),
				DriverStatus.ACTIVE, null);
		when(vehicles.findById(1L)).thenReturn(Optional.of(vehicle));
		when(drivers.findById(2L)).thenReturn(Optional.of(driver));
		when(vehicles.findByDriverId(any())).thenReturn(Optional.empty());
	}

	@Test
	void aLockConflictOrDeadlockBetweenRacingRequestsIsAConflictNotAServerError() {
		// TiDB and MySQL can answer a collision with a lock timeout or deadlock instead of a duplicate-key message.
		for (RuntimeException failure : new RuntimeException[] { new CannotAcquireLockException("lock wait timeout"),
				new DeadlockLoserDataAccessException("deadlock", null) }) {
			readyToWrite(); // fresh entities each time: a failed request's changes are rolled back and forgotten
			doThrow(failure).when(vehicles).saveAndFlush(any()); // doThrow: the mock may already be set to throw

			assertThatThrownBy(() -> service.assign(1L, new AssignDriverRequest(2L, 0L)))
					.isInstanceOfSatisfying(ConflictException.class, ex -> org.assertj.core.api.Assertions.assertThat(ex.getCode())
							.isEqualTo("STALE_VERSION"));
		}
	}
}

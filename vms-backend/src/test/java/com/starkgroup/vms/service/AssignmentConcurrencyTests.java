package com.starkgroup.vms.service;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import com.starkgroup.vms.dto.AssignDriverRequest;
import com.starkgroup.vms.dto.DriverRequest;
import com.starkgroup.vms.dto.VehicleRequest;
import com.starkgroup.vms.entity.DriverStatus;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.entity.VehicleType;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.repository.DriverRepository;
import com.starkgroup.vms.repository.VehicleAssignmentRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/**
 * Real concurrent requests, each in its own database transaction (so this test is not @Transactional).
 * Two admins assigning the same driver at the same moment must not both win: the unique key on vehicles.driver_id
 * is the final guard, whatever the checks in the service saw.
 */
@SpringBootTest
@ActiveProfiles("h2")
class AssignmentConcurrencyTests {

	@Autowired
	VehicleService vehicleService;
	@Autowired
	DriverService driverService;
	@Autowired
	AssignmentService assignmentService;
	@Autowired
	VehicleRepository vehicles;
	@Autowired
	DriverRepository drivers;
	@Autowired
	VehicleAssignmentRepository assignments;

	/** Not rolled back by the framework, so clean up: other tests expect empty tables. */
	@AfterEach
	void cleanUp() {
		assignments.deleteAll();
		vehicles.deleteAll();
		drivers.deleteAll();
	}

	@Test
	void oneDriverAssignedToManyVehiclesAtOnceYieldsExactlyOneWinner() throws Exception {
		int callers = 4;
		long driverId = driverService.create(new DriverRequest("Rahim Uddin", "+8801711123456", "DK-9001",
				LocalDate.parse("2099-01-01"), DriverStatus.ACTIVE, null, null)).id();
		List<Long> vehicleIds = new ArrayList<>();
		for (int i = 0; i < callers; i++) {
			vehicleIds.add(vehicleService.create(new VehicleRequest("RACE-000" + i, "Stark Motors", VehicleType.CAR, "Toyota",
					"Premio", VehicleStatus.ACTIVE, null)).id());
		}

		CountDownLatch start = new CountDownLatch(1);
		ExecutorService pool = Executors.newFixedThreadPool(callers);
		List<Future<String>> results = new ArrayList<>();
		for (Long vehicleId : vehicleIds) {
			Callable<String> assign = () -> {
				start.await();
				try {
					assignmentService.assign(vehicleId, new AssignDriverRequest(driverId, 0L));
					return "assigned";
				} catch (ConflictException ex) {
					return ex.getCode();
				}
			};
			results.add(pool.submit(assign));
		}
		start.countDown();
		List<String> outcomes = new ArrayList<>();
		for (Future<String> f : results) {
			outcomes.add(f.get());
		}
		pool.shutdown();

		assertThat(outcomes.stream().filter("assigned"::equals)).hasSize(1);
		assertThat(outcomes.stream().filter(o -> !o.equals("assigned"))).hasSize(callers - 1).containsOnly("DRIVER_ALREADY_ASSIGNED");
		assertThat(vehicles.findAll().stream().filter(v -> v.getDriver() != null)).hasSize(1);
		assertThat(assignments.findAll()).hasSize(1); // the losers left no history behind
		assertThat(assignments.findAll().get(0).getEndedAt()).isNull();
	}
}

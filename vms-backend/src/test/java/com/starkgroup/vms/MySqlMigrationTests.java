package com.starkgroup.vms;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.mysql.MySQLContainer;

import com.starkgroup.vms.dto.VehicleRequest;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.entity.VehicleType;
import com.starkgroup.vms.exception.DuplicateVehicleNumberException;
import com.starkgroup.vms.service.VehicleService;

/**
 * Same database engine as production: the Flyway migrations run on real MySQL, and the unique key
 * still turns a race between two identical creates into a clean "duplicate" error. Skipped without Docker.
 */
@SpringBootTest(properties = { "app.jwt.secret=mysql-test-key-not-for-production-use-0000",
		"spring.datasource.username=test", "spring.datasource.password=test" }) // replaced by the container
@Testcontainers(disabledWithoutDocker = true)
class MySqlMigrationTests {

	@Container
	@ServiceConnection
	static MySQLContainer mysql = new MySQLContainer("mysql:8.4");

	@Autowired
	VehicleService service;

	@Test
	void simultaneousDuplicateCreatesYieldExactlyOneVehicle() throws Exception {
		VehicleRequest request = new VehicleRequest("RACE-0001", "Stark Motors", VehicleType.CAR, "Toyota",
				"Premio", VehicleStatus.ACTIVE, null);
		int callers = 4;
		CountDownLatch start = new CountDownLatch(1);
		ExecutorService pool = Executors.newFixedThreadPool(callers);
		List<Future<String>> results = new ArrayList<>();
		for (int i = 0; i < callers; i++) {
			Callable<String> create = () -> {
				start.await();
				try {
					service.create(request);
					return "created";
				} catch (DuplicateVehicleNumberException ex) {
					return "duplicate";
				}
			};
			results.add(pool.submit(create));
		}
		start.countDown();
		List<String> outcomes = new ArrayList<>();
		for (Future<String> result : results) {
			outcomes.add(result.get()); // any other exception fails the test here
		}
		pool.shutdown();

		assertThat(outcomes).containsOnlyOnce("created");
		assertThat(outcomes).filteredOn("duplicate"::equals).hasSize(callers - 1);
	}
}

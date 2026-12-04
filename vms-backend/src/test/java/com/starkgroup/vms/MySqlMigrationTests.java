package com.starkgroup.vms;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.Arrays;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.mysql.MySQLContainer;

import org.springframework.mock.web.MockMultipartFile;

import com.starkgroup.vms.dto.DocumentRequest;
import com.starkgroup.vms.dto.VehicleRequest;
import com.starkgroup.vms.entity.DocumentType;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.entity.VehicleType;
import com.starkgroup.vms.exception.DuplicateVehicleNumberException;
import com.starkgroup.vms.service.DocumentService;
import com.starkgroup.vms.service.VehicleService;
import com.starkgroup.vms.validation.UploadedFile;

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

	@Autowired
	DocumentService documents;

	@Autowired
	JdbcTemplate jdbc;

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

	/** MEDIUMBLOB holds the largest allowed file, and the bytes come back unchanged. */
	@Test
	void aFiveMiBFileSurvivesARoundTripOnRealMySql() {
		Long vehicle = service.create(new VehicleRequest("BLOB-0001", "Stark Motors", VehicleType.TRUCK, "Tata",
				"LPT 1613", VehicleStatus.ACTIVE, null)).id();
		byte[] content = Arrays.copyOf("%PDF-1.7".getBytes(), UploadedFile.MAX_BYTES);
		content[content.length - 1] = 42;
		Long id = documents.add(vehicle, new DocumentRequest(DocumentType.INSURANCE, null, null, null),
				new MockMultipartFile("file", "big.pdf", "application/pdf", content)).id();

		assertThat(documents.download(vehicle, id).content()).isEqualTo(content);
	}

	/**
	 * A download writes its audit event in the download's own transaction. A read-only transaction would refuse or drop
	 * that insert on MySQL (H2 does not show it), so this runs on the real engine.
	 */
	@Test
	void downloadStoresAnEventOnMySql() {
		Long vehicle = service.create(new VehicleRequest("AUDIT-0001", "Stark Motors", VehicleType.TRUCK, "Tata",
				"LPT 1613", VehicleStatus.ACTIVE, null)).id();
		byte[] content = "%PDF-1.7 audit".getBytes();
		Long id = documents.add(vehicle, new DocumentRequest(DocumentType.FITNESS, null, null, null),
				new MockMultipartFile("file", "f.pdf", "application/pdf", content)).id();

		assertThat(documents.download(vehicle, id).content()).isEqualTo(content);
		assertThat(jdbc.queryForObject("select count(*) from audit_events where action = 'DOWNLOAD' and entity_id = ?",
				Integer.class, id)).isEqualTo(1);
	}
}

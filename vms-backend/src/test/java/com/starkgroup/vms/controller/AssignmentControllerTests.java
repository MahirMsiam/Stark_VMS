package com.starkgroup.vms.controller;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.List;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.http.MediaType;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleAssignment;
import com.starkgroup.vms.repository.VehicleAssignmentRepository;
import com.starkgroup.vms.repository.VehicleRepository;

import jakarta.persistence.EntityManager;

/** Assigning drivers to vehicles, and the history of it, on the real schema (H2). "Today" is 3 Dec 2026 in Dhaka. */
@SpringBootTest
@ActiveProfiles("h2")
@Transactional
@WithMockUser(username = "admin@test.local", roles = "ADMIN")
@Import(AssignmentControllerTests.FixedClock.class)
class AssignmentControllerTests {

	@TestConfiguration
	static class FixedClock {
		@Bean
		@Primary
		Clock fixedClock() {
			return Clock.fixed(Instant.parse("2026-12-03T06:00:00Z"), ZoneId.of("Asia/Dhaka"));
		}
	}

	@Autowired
	WebApplicationContext context;
	@Autowired
	VehicleRepository vehicles;
	@Autowired
	VehicleAssignmentRepository assignments;
	@Autowired
	EntityManager entityManager;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	// ---------- helpers ----------

	private ResultActions send(MockHttpServletRequestBuilder request, String body) throws Exception {
		return mvc.perform(request.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	private long createVehicle(String number, String state) throws Exception {
		String location = send(post("/api/vehicles"), """
				{"vehicleNumber": "%s", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "%s"}""".formatted(number, state))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private long createDriver(String name, String licence, String expiry, String state) throws Exception {
		String location = send(post("/api/drivers"), """
				{"fullName": "%s", "phone": "+8801711123456", "licenceNumber": "%s", "licenceExpiry": "%s", "status": "%s"}"""
				.formatted(name, licence, expiry, state))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private ResultActions assign(long vehicleId, long driverId, long vehicleVersion) throws Exception {
		return send(put("/api/vehicles/" + vehicleId + "/driver"),
				"{\"driverId\": %d, \"vehicleVersion\": %d}".formatted(driverId, vehicleVersion));
	}

	private ResultActions unassign(long vehicleId, long vehicleVersion) throws Exception {
		return mvc.perform(delete("/api/vehicles/" + vehicleId + "/driver").param("vehicleVersion", "" + vehicleVersion));
	}

	/**
	 * The invariant that makes the history trustworthy: at most one open row per vehicle and per driver, and the
	 * vehicle's current driver is exactly the driver of its open row.
	 */
	private void assertHistoryMatchesCurrentAssignments() {
		entityManager.flush();
		entityManager.clear();
		List<VehicleAssignment> open = assignments.findAll().stream().filter(a -> a.getEndedAt() == null).toList();
		assertThat(open.stream().map(a -> a.getVehicle().getId()).distinct()).hasSameSizeAs(open);
		assertThat(open.stream().map(a -> a.getDriver().getId()).distinct()).hasSameSizeAs(open);
		for (Vehicle v : vehicles.findAll()) {
			var row = open.stream().filter(a -> a.getVehicle().getId().equals(v.getId())).findFirst();
			assertThat(row.map(a -> a.getDriver().getId()).orElse(null)).isEqualTo(v.getDriver() == null ? null : v.getDriver().getId());
		}
		assignments.findAll().stream().filter(a -> a.getEndedAt() != null)
				.forEach(a -> assertThat(a.getEndedAt()).isAfterOrEqualTo(a.getAssignedAt()));
	}

	// ---------- the flow ----------

	@Test
	void assignChangeAndUnassignKeepAFullHistory() throws Exception {
		long v = createVehicle("AS-0001", "ACTIVE");
		long d1 = createDriver("Rahim Uddin", "DK-5001", "2028-05-01", "ACTIVE");
		long d2 = createDriver("Karim Mia", "DK-5002", "2028-05-01", "ACTIVE");

		assign(v, d1, 0).andExpect(status().isOk())
				.andExpect(jsonPath("$.driver.id").value(d1)).andExpect(jsonPath("$.driver.fullName").value("Rahim Uddin"))
				.andExpect(jsonPath("$.version").value(1));
		mvc.perform(get("/api/drivers/" + d1)).andExpect(jsonPath("$.currentVehicle.vehicleNumber").value("AS-0001"));
		assertHistoryMatchesCurrentAssignments();

		assign(v, d2, 1).andExpect(status().isOk()).andExpect(jsonPath("$.driver.id").value(d2));
		mvc.perform(get("/api/drivers/" + d1)).andExpect(jsonPath("$.currentVehicle").doesNotExist());
		mvc.perform(get("/api/drivers/" + d2)).andExpect(jsonPath("$.currentVehicle.id").value(v));
		assertHistoryMatchesCurrentAssignments();

		mvc.perform(get("/api/vehicles/" + v + "/assignments")).andExpect(status().isOk())
				.andExpect(jsonPath("$.totalItems").value(2))
				.andExpect(jsonPath("$.items[0].driverName").value("Karim Mia")) // newest first
				.andExpect(jsonPath("$.items[0].endedAt").doesNotExist())
				.andExpect(jsonPath("$.items[0].assignedBy").value("admin@test.local"))
				.andExpect(jsonPath("$.items[1].driverName").value("Rahim Uddin"))
				.andExpect(jsonPath("$.items[1].endedAt").exists())
				.andExpect(jsonPath("$.items[1].endedBy").value("admin@test.local"))
				.andExpect(jsonPath("$.items[1].vehicleNumber").value("AS-0001"));

		unassign(v, 2).andExpect(status().isOk()).andExpect(jsonPath("$.driver").doesNotExist());
		mvc.perform(get("/api/drivers/" + d2 + "/assignments")).andExpect(jsonPath("$.totalItems").value(1))
				.andExpect(jsonPath("$.items[0].endedAt").exists());
		assertHistoryMatchesCurrentAssignments();
		mvc.perform(get("/api/vehicles")).andExpect(jsonPath("$.items[0].driver").doesNotExist());
	}

	@Test
	void vehicleListCarriesTheCurrentDriverAndDriverListTheCurrentVehicle() throws Exception {
		long v = createVehicle("AS-0002", "ACTIVE");
		long d = createDriver("Rahim Uddin", "DK-5003", "2028-05-01", "ACTIVE");
		assign(v, d, 0).andExpect(status().isOk());

		mvc.perform(get("/api/vehicles")).andExpect(jsonPath("$.items[0].driver.fullName").value("Rahim Uddin"));
		mvc.perform(get("/api/drivers")).andExpect(jsonPath("$.items[0].currentVehicle.vehicleNumber").value("AS-0002"));
	}

	@Test
	void assigningTheSameDriverAgainChangesNothing() throws Exception {
		long v = createVehicle("AS-0003", "ACTIVE");
		long d = createDriver("Rahim Uddin", "DK-5004", "2028-05-01", "ACTIVE");
		assign(v, d, 0).andExpect(status().isOk());

		assign(v, d, 1).andExpect(status().isOk()).andExpect(jsonPath("$.version").value(1));
		mvc.perform(get("/api/vehicles/" + v + "/assignments")).andExpect(jsonPath("$.totalItems").value(1));
		assertHistoryMatchesCurrentAssignments();
	}

	@Test
	void aStaleOrMissingVehicleVersionIs409() throws Exception {
		long v = createVehicle("AS-0004", "ACTIVE");
		long d = createDriver("Rahim Uddin", "DK-5005", "2028-05-01", "ACTIVE");

		assign(v, d, 7).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
		send(put("/api/vehicles/" + v + "/driver"), "{\"driverId\": " + d + "}")
				.andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
		assign(v, d, 0).andExpect(status().isOk());
		unassign(v, 0).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
		mvc.perform(get("/api/vehicles/" + v)).andExpect(jsonPath("$.driver.id").value(d)); // nothing changed
	}

	// ---------- the rules ----------

	@Test
	void onlyActiveVehiclesAndDriversWithAValidLicenceCanBeAssigned() throws Exception {
		long active = createVehicle("AS-0005", "ACTIVE");
		long maintenance = createVehicle("AS-0006", "MAINTENANCE");
		long ok = createDriver("Valid One", "DK-6001", "2027-06-01", "ACTIVE");
		long soon = createDriver("Soon One", "DK-6002", "2026-12-20", "ACTIVE");
		long expired = createDriver("Expired One", "DK-6003", "2026-11-30", "ACTIVE");
		long inactive = createDriver("Inactive One", "DK-6004", "2028-01-01", "INACTIVE");

		assign(maintenance, ok, 0).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("VEHICLE_NOT_ASSIGNABLE"));
		assign(active, expired, 0).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("DRIVER_NOT_ASSIGNABLE"))
				.andExpect(jsonPath("$.detail").value("Expired One's licence has expired"));
		assign(active, inactive, 0).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("DRIVER_NOT_ASSIGNABLE"));
		mvc.perform(get("/api/vehicles/" + active)).andExpect(jsonPath("$.driver").doesNotExist());
		assign(active, soon, 0).andExpect(status().isOk()); // expiring soon is allowed (the screens warn)
	}

	@Test
	void aDriverCannotDriveTwoVehiclesAtOnce() throws Exception {
		long v1 = createVehicle("AS-0007", "ACTIVE");
		long v2 = createVehicle("AS-0008", "ACTIVE");
		long d = createDriver("Rahim Uddin", "DK-7001", "2028-05-01", "ACTIVE");
		assign(v1, d, 0).andExpect(status().isOk());

		assign(v2, d, 0).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("DRIVER_ALREADY_ASSIGNED"))
				.andExpect(jsonPath("$.detail").value("Rahim Uddin already drives vehicle AS-0007. Unassign them there first."));
		mvc.perform(get("/api/vehicles/" + v2)).andExpect(jsonPath("$.driver").doesNotExist());
		assertHistoryMatchesCurrentAssignments();
	}

	@Test
	void anAssignedVehicleOrDriverCannotBeSetInactive() throws Exception {
		long v = createVehicle("AS-0009", "ACTIVE");
		long d = createDriver("Rahim Uddin", "DK-7002", "2028-05-01", "ACTIVE");
		assign(v, d, 0).andExpect(status().isOk());

		send(put("/api/vehicles/" + v), """
				{"vehicleNumber": "AS-0009", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "INACTIVE", "version": 1}""")
				.andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("VEHICLE_HAS_DRIVER"));
		send(put("/api/drivers/" + d), """
				{"fullName": "Rahim Uddin", "phone": "+8801711123456", "licenceNumber": "DK-7002", "licenceExpiry": "2028-05-01",
				 "status": "INACTIVE", "version": 0}""")
				.andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("DRIVER_HAS_VEHICLE"));

		// Maintenance keeps the driver; after unassigning, inactive is allowed.
		send(put("/api/vehicles/" + v), """
				{"vehicleNumber": "AS-0009", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "MAINTENANCE", "version": 1}""").andExpect(status().isOk());
		unassign(v, 2).andExpect(status().isOk());
		send(put("/api/drivers/" + d), """
				{"fullName": "Rahim Uddin", "phone": "+8801711123456", "licenceNumber": "DK-7002", "licenceExpiry": "2028-05-01",
				 "status": "INACTIVE", "version": 0}""").andExpect(status().isOk());
	}

	@Test
	void recordsWithHistoryCannotBeDeletedButOthersCan() throws Exception {
		long used = createVehicle("AS-0010", "ACTIVE");
		long unused = createVehicle("AS-0011", "ACTIVE");
		long driver = createDriver("Rahim Uddin", "DK-7003", "2028-05-01", "ACTIVE");
		long spare = createDriver("Karim Mia", "DK-7004", "2028-05-01", "ACTIVE");
		assign(used, driver, 0).andExpect(status().isOk());
		unassign(used, 1).andExpect(status().isOk()); // no longer assigned, but it happened

		mvc.perform(delete("/api/vehicles/" + used)).andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("VEHICLE_HAS_HISTORY"));
		mvc.perform(delete("/api/drivers/" + driver)).andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("DRIVER_HAS_HISTORY"));
		mvc.perform(delete("/api/vehicles/" + unused)).andExpect(status().isNoContent());
		mvc.perform(delete("/api/drivers/" + spare)).andExpect(status().isNoContent());
	}

	@Test
	void historyIsPagedNewestFirst() throws Exception {
		long v = createVehicle("AS-0012", "ACTIVE");
		long d1 = createDriver("First One", "DK-8001", "2028-05-01", "ACTIVE");
		long d2 = createDriver("Second One", "DK-8002", "2028-05-01", "ACTIVE");
		assign(v, d1, 0);
		assign(v, d2, 1);
		assign(v, d1, 2);

		mvc.perform(get("/api/vehicles/" + v + "/assignments").param("size", "2"))
				.andExpect(jsonPath("$.totalItems").value(3)).andExpect(jsonPath("$.totalPages").value(2))
				.andExpect(jsonPath("$.items[0].driverName").value("First One"))
				.andExpect(jsonPath("$.items[1].driverName").value("Second One"));
		mvc.perform(get("/api/vehicles/" + v + "/assignments").param("size", "2").param("page", "1"))
				.andExpect(jsonPath("$.items.length()").value(1));
		mvc.perform(get("/api/vehicles/" + v + "/assignments").param("size", "101")).andExpect(status().isBadRequest());
		assertHistoryMatchesCurrentAssignments();
	}

	@Test
	void unknownVehiclesAndDriversAre404AndABadBodyIs400() throws Exception {
		long v = createVehicle("AS-0013", "ACTIVE");
		assign(v, 999999, 0).andExpect(status().isNotFound());
		assign(999999, 1, 0).andExpect(status().isNotFound());
		unassign(999999, 0).andExpect(status().isNotFound());
		mvc.perform(get("/api/vehicles/999999/assignments")).andExpect(status().isNotFound());
		mvc.perform(get("/api/drivers/999999/assignments")).andExpect(status().isNotFound());
		send(put("/api/vehicles/" + v + "/driver"), "{}").andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.driverId").value("Driver is required"));
	}
}

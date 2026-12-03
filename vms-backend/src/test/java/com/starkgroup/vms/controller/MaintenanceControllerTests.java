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

/**
 * Maintenance records and history on the real schema (H2). The clock is 18:30 UTC on 3 Dec 2026, which is already
 * 00:30 on 4 Dec in Dhaka: "today" must be the 4th.
 */
@SpringBootTest
@ActiveProfiles("h2")
@Transactional
@WithMockUser(username = "admin@test.local", roles = "ADMIN")
@Import(MaintenanceControllerTests.FixedClock.class)
class MaintenanceControllerTests {

	@TestConfiguration
	static class FixedClock {
		@Bean
		@Primary
		Clock fixedClock() {
			return Clock.fixed(Instant.parse("2026-12-03T18:30:00Z"), ZoneId.of("Asia/Dhaka"));
		}
	}

	@Autowired
	WebApplicationContext context;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	// ---------- helpers ----------

	private ResultActions send(MockHttpServletRequestBuilder request, String body) throws Exception {
		return mvc.perform(request.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	private long createVehicle(String number) throws Exception {
		String location = send(post("/api/vehicles"), """
				{"vehicleNumber": "%s", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "ACTIVE"}""".formatted(number))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private static String record(String serviceDate, String type, String cost, String nextDue) {
		return """
				{"serviceDate": "%s", "type": "%s", "cost": %s, "vendor": "Dhaka Motors", "notes": "ok", "nextServiceDue": %s}"""
				.formatted(serviceDate, type, cost, nextDue == null ? "null" : "\"" + nextDue + "\"");
	}

	private long add(long vehicle, String body) throws Exception {
		String location = send(post("/api/vehicles/" + vehicle + "/maintenance"), body)
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private ResultActions history(long vehicle) throws Exception {
		return mvc.perform(get("/api/vehicles/" + vehicle + "/maintenance"));
	}

	// ---------- records ----------

	@Test
	void recordRoundTripNewestFirst() throws Exception {
		long v = createVehicle("MT-0001");
		history(v).andExpect(status().isOk())
				.andExpect(jsonPath("$.records.totalItems").value(0))
				.andExpect(jsonPath("$.totalCost").value(0.0))
				.andExpect(jsonPath("$.nextService").doesNotExist());

		long old = add(v, record("2026-01-10", "OIL_CHANGE", "1500", null));
		long recent = add(v, """
				{"serviceDate": "2026-11-02", "type": "REPAIR", "cost": 250.50, "vendor": "  City Garage ", "notes": "   "}""");

		history(v).andExpect(jsonPath("$.records.items[0].id").value(recent))
				.andExpect(jsonPath("$.records.items[0].serviceDate").value("2026-11-02"))
				.andExpect(jsonPath("$.records.items[0].type").value("REPAIR"))
				.andExpect(jsonPath("$.records.items[0].cost").value(250.50))
				.andExpect(jsonPath("$.records.items[0].vendor").value("City Garage"))
				.andExpect(jsonPath("$.records.items[0].notes").doesNotExist())
				.andExpect(jsonPath("$.records.items[0].version").value(0))
				.andExpect(jsonPath("$.records.items[1].id").value(old));

		send(put("/api/vehicles/" + v + "/maintenance/" + old), """
				{"serviceDate": "2026-01-11", "type": "OIL_CHANGE", "cost": 1600, "vendor": "Dhaka Motors", "version": 0}""")
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.cost").value(1600.0))
				.andExpect(jsonPath("$.version").value(1));
		history(v).andExpect(jsonPath("$.totalCost").value(1850.50));

		mvc.perform(delete("/api/vehicles/" + v + "/maintenance/" + old)).andExpect(status().isNoContent());
		history(v).andExpect(jsonPath("$.records.totalItems").value(1))
				.andExpect(jsonPath("$.totalCost").value(250.50));
	}

	@Test
	void totalCostCoversAllPagesAndKeepsCents() throws Exception {
		long v = createVehicle("MT-0002");
		add(v, record("2026-01-01", "REPAIR", "1234.56", null));
		add(v, record("2026-01-02", "REPAIR", "0.10", null));
		add(v, record("2026-01-03", "REPAIR", "0.20", null));
		String json = mvc.perform(get("/api/vehicles/" + v + "/maintenance").param("size", "1"))
				.andExpect(jsonPath("$.records.items.length()").value(1))
				.andExpect(jsonPath("$.records.totalPages").value(3))
				.andReturn().getResponse().getContentAsString();
		assertThat(json).contains("\"totalCost\":1234.86");
	}

	@Test
	void largestAndZeroCostsAreAccepted() throws Exception {
		long v = createVehicle("MT-0003");
		add(v, record("2026-01-01", "REPAIR", "9999999999.99", null));
		add(v, record("2026-01-02", "INSPECTION", "0", null));
		history(v).andExpect(status().isOk()).andExpect(jsonPath("$.records.items[1].cost").value(9999999999.99));
	}

	// ---------- next service due ----------

	@Test
	void nextServiceComesFromTheNewestRecordOfEachType() throws Exception {
		long v = createVehicle("MT-0004");
		add(v, record("2026-06-01", "OIL_CHANGE", "100", "2026-12-20"));
		// A later job of another type, with no due date, must not cancel the oil change reminder.
		add(v, record("2026-11-01", "REPAIR", "100", null));
		history(v).andExpect(jsonPath("$.nextService.type").value("OIL_CHANGE"))
				.andExpect(jsonPath("$.nextService.dueDate").value("2026-12-20"))
				.andExpect(jsonPath("$.nextService.status").value("EXPIRING_SOON"));

		// The earliest outstanding type wins.
		add(v, record("2026-11-02", "BATTERY", "100", "2026-12-10"));
		history(v).andExpect(jsonPath("$.nextService.type").value("BATTERY"));

		// A newer record of the same type replaces the old reminder.
		add(v, record("2026-12-01", "BATTERY", "100", null));
		history(v).andExpect(jsonPath("$.nextService.type").value("OIL_CHANGE"));
		add(v, record("2026-12-02", "OIL_CHANGE", "100", "2027-06-01"));
		history(v).andExpect(jsonPath("$.nextService.dueDate").value("2027-06-01"))
				.andExpect(jsonPath("$.nextService.status").value("VALID"));
	}

	@Test
	void sameDayRecordsOfATypeAreOrderedByEntry() throws Exception {
		long v = createVehicle("MT-0005");
		add(v, record("2026-11-01", "OIL_CHANGE", "100", "2026-12-20"));
		add(v, record("2026-11-01", "OIL_CHANGE", "100", "2027-03-01"));
		history(v).andExpect(jsonPath("$.nextService.dueDate").value("2027-03-01"));
	}

	@Test
	void nextServiceIsJudgedInDhaka() throws Exception {
		long v = createVehicle("MT-0006");
		// 3 Dec is still "today" in UTC but already yesterday in Dhaka.
		add(v, record("2026-11-01", "TYRES", "100", "2026-12-03"));
		history(v).andExpect(jsonPath("$.nextService.status").value("EXPIRED"));
	}

	// ---------- refusals ----------

	@Test
	void invalidRecordsReturnFieldErrors() throws Exception {
		long v = createVehicle("MT-0007");
		String url = "/api/vehicles/" + v + "/maintenance";
		send(post(url), "{}").andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.serviceDate").value("Service date is required"))
				.andExpect(jsonPath("$.errors.type").value("Maintenance type is required"))
				.andExpect(jsonPath("$.errors.cost").value("Cost is required"))
				.andExpect(jsonPath("$.errors.vendor").value("Workshop or vendor is required"));
		send(post(url), record("2026-01-01", "REPAIR", "-1", null))
				.andExpect(jsonPath("$.errors.cost").value("Cost cannot be negative"));
		send(post(url), record("2026-01-01", "REPAIR", "1.005", null))
				.andExpect(jsonPath("$.errors.cost").value("Cost can have at most 10 digits and 2 decimals"));
		send(post(url), record("2026-01-01", "REPAIR", "10000000000", null))
				.andExpect(status().isBadRequest());
		send(post(url), record("1999-12-31", "REPAIR", "1", null))
				.andExpect(jsonPath("$.errors.serviceDate").value("Service date year must be between 2000 and 2100"));
		send(post(url), record("2026-01-01", "REPAIR", "1", "9999-01-01"))
				.andExpect(jsonPath("$.errors.nextServiceDue").value("Next service year must be between 2000 and 2100"));
		send(post(url), """
				{"serviceDate": "2026-01-01", "type": "REPAIR", "cost": 1, "vendor": "%s", "notes": "%s"}"""
				.formatted("v".repeat(101), "n".repeat(1001)))
				.andExpect(jsonPath("$.errors.vendor").value("Workshop or vendor must be 100 characters or fewer"))
				.andExpect(jsonPath("$.errors.notes").value("Notes must be 1000 characters or fewer"));
		send(post(url), record("2026-01-01", "FLYING", "1", null)).andExpect(jsonPath("$.errors.type").exists());
		history(v).andExpect(jsonPath("$.records.totalItems").value(0));
	}

	@Test
	void datesAreCheckedAgainstTodayAndEachOther() throws Exception {
		long v = createVehicle("MT-0008");
		String url = "/api/vehicles/" + v + "/maintenance";
		add(v, record("2026-12-04", "REPAIR", "1", null)); // today in Dhaka, "tomorrow" in UTC
		send(post(url), record("2026-12-05", "REPAIR", "1", null)).andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.serviceDate").value("Service date cannot be in the future"));
		send(post(url), record("2026-11-01", "REPAIR", "1", "2026-11-01")).andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.nextServiceDue").value("Next service must be after the service date"));
	}

	@Test
	void staleOrUnversionedEditIsRefused() throws Exception {
		long v = createVehicle("MT-0009");
		long id = add(v, record("2026-01-01", "REPAIR", "1", null));
		String url = "/api/vehicles/" + v + "/maintenance/" + id;
		send(put(url), record("2026-01-01", "REPAIR", "2", null)).andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("STALE_VERSION"));
		send(put(url), """
				{"serviceDate": "2026-01-01", "type": "REPAIR", "cost": 2, "vendor": "X", "version": 5}""")
				.andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("STALE_VERSION"));
		history(v).andExpect(jsonPath("$.totalCost").value(1.0));
	}

	@Test
	void recordOfAnotherVehicleIsNotFound() throws Exception {
		long mine = createVehicle("MT-0010");
		long other = createVehicle("MT-0011");
		long id = add(mine, record("2026-01-01", "REPAIR", "1", null));
		send(put("/api/vehicles/" + other + "/maintenance/" + id), """
				{"serviceDate": "2026-01-01", "type": "REPAIR", "cost": 99, "vendor": "X", "version": 0}""")
				.andExpect(status().isNotFound());
		mvc.perform(delete("/api/vehicles/" + other + "/maintenance/" + id)).andExpect(status().isNotFound());
		history(mine).andExpect(jsonPath("$.records.totalItems").value(1)).andExpect(jsonPath("$.totalCost").value(1.0));
	}

	@Test
	void unknownVehicleIsNotFound() throws Exception {
		history(999999).andExpect(status().isNotFound());
		send(post("/api/vehicles/999999/maintenance"), record("2026-01-01", "REPAIR", "1", null))
				.andExpect(status().isNotFound());
	}

	@Test
	void aVehicleWithMaintenanceCannotBeDeleted() throws Exception {
		long v = createVehicle("MT-0012");
		long id = add(v, record("2026-01-01", "REPAIR", "1", null));
		mvc.perform(delete("/api/vehicles/" + v)).andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("VEHICLE_HAS_HISTORY"));
		// Once the (mistaken) record is removed the vehicle can go.
		mvc.perform(delete("/api/vehicles/" + v + "/maintenance/" + id)).andExpect(status().isNoContent());
		mvc.perform(delete("/api/vehicles/" + v)).andExpect(status().isNoContent());
	}
}

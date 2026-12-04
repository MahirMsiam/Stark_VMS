package com.starkgroup.vms.controller;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.sql.Timestamp;
import java.time.Instant;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

/** One vehicle's stored audit events, newest first. Events are inserted directly so their times are exact. */
@SpringBootTest
@ActiveProfiles("h2")
@Transactional
@WithMockUser(username = "admin@test.local", roles = "ADMIN")
class ActivityControllerTests {

	@Autowired
	WebApplicationContext context;

	@Autowired
	JdbcTemplate jdbc;

	MockMvc mvc;

	long vehicle;
	long other;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
		vehicle = insertVehicle("ACT-0001");
		other = insertVehicle("ACT-0002");
	}

	private long insertVehicle(String number) {
		jdbc.update("""
				insert into vehicles (vehicle_number, company, type, brand, model, status, version)
				values (?, (select min(name) from companies), 'TRUCK', 'Tata', 'LPT', 'ACTIVE', 0)""", number);
		return jdbc.queryForObject("select id from vehicles where vehicle_number = ?", Long.class, number);
	}

	private long event(String at, String action, String entity, long entityId, Long vehicleId) {
		jdbc.update("""
				insert into audit_events (occurred_at, actor, action, entity, entity_id, vehicle_id)
				values (?, 'boss@test.local', ?, ?, ?, ?)""", Timestamp.from(Instant.parse(at)), action, entity, entityId,
				vehicleId);
		return jdbc.queryForObject("select max(id) from audit_events", Long.class);
	}

	private String url(long id) {
		return "/api/vehicles/" + id + "/activity";
	}

	@Test
	void listsNewestFirstAndPages() throws Exception {
		long oldest = event("2026-12-01T08:00:00Z", "CREATE", "vehicle", vehicle, vehicle);
		long tieFirst = event("2026-12-02T08:00:00Z", "CREATE", "document", 5, vehicle);
		long tieSecond = event("2026-12-02T08:00:00Z", "DOWNLOAD", "document", 5, vehicle);

		mvc.perform(get(url(vehicle)).param("size", "2")).andExpect(status().isOk())
				.andExpect(jsonPath("$.totalItems").value(3))
				.andExpect(jsonPath("$.items.length()").value(2))
				.andExpect(jsonPath("$.items[0].id").value(tieSecond))
				.andExpect(jsonPath("$.items[0].occurredAt").value("2026-12-02T08:00:00Z"))
				.andExpect(jsonPath("$.items[0].actor").value("boss@test.local"))
				.andExpect(jsonPath("$.items[0].action").value("DOWNLOAD"))
				.andExpect(jsonPath("$.items[0].entity").value("document"))
				.andExpect(jsonPath("$.items[0].entityId").value(5))
				.andExpect(jsonPath("$.items[0].vehicleId").value(vehicle))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("ACT-0001"))
				.andExpect(jsonPath("$.items[1].id").value(tieFirst));
		mvc.perform(get(url(vehicle)).param("size", "2").param("page", "1"))
				.andExpect(jsonPath("$.items.length()").value(1))
				.andExpect(jsonPath("$.items[0].id").value(oldest));
	}

	@Test
	void onlyThisVehicle() throws Exception {
		event("2026-12-01T08:00:00Z", "CREATE", "vehicle", other, other);
		event("2026-12-01T09:00:00Z", "CREATE", "driver", 3, null);
		mvc.perform(get(url(vehicle))).andExpect(jsonPath("$.totalItems").value(0));
	}

	@Test
	@WithMockUser(username = "viewer@test.local", roles = "VIEWER")
	void viewerSeesNoActor() throws Exception {
		event("2026-12-01T08:00:00Z", "UPDATE", "vehicle", vehicle, vehicle);
		mvc.perform(get(url(vehicle))).andExpect(status().isOk())
				.andExpect(jsonPath("$.items[0].action").value("UPDATE"))
				.andExpect(jsonPath("$.items[0].actor").doesNotExist()); // nulls are left out of the JSON
	}

	@Test
	void unknownVehicleIs404() throws Exception {
		mvc.perform(get(url(999_999))).andExpect(status().isNotFound());
	}

	@Test
	void badPageSizeIs400() throws Exception {
		mvc.perform(get(url(vehicle)).param("size", "101")).andExpect(status().isBadRequest());
	}

	@Test
	void eventsCannotBeChangedOrRemoved() throws Exception {
		mvc.perform(put(url(vehicle))).andExpect(status().isMethodNotAllowed());
		mvc.perform(delete(url(vehicle))).andExpect(status().isMethodNotAllowed());
	}
}

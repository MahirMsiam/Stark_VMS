package com.starkgroup.vms.controller;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

import com.jayway.jsonpath.JsonPath;

/**
 * The dashboard on the real schema (H2). Today is 1 Dec 2026 in Dhaka: 00:30 local, still 30 Nov in UTC. Rows are
 * inserted directly so dates are exact; the whole table is cleared first because other test classes commit rows.
 */
@SpringBootTest
@ActiveProfiles("h2")
@Transactional
@WithMockUser(username = "admin@test.local", roles = "ADMIN")
@Import(DashboardControllerTests.FixedClock.class)
class DashboardControllerTests {

	@TestConfiguration
	static class FixedClock {
		@Bean
		@Primary
		Clock fixedClock() {
			return Clock.fixed(Instant.parse("2026-11-30T18:30:00Z"), ZoneId.of("Asia/Dhaka"));
		}
	}

	@Autowired
	WebApplicationContext context;

	@Autowired
	JdbcTemplate jdbc;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
		for (String table : new String[] { "document_files", "vehicle_documents", "maintenance_records",
				"vehicle_assignments", "audit_events" }) {
			jdbc.update("delete from " + table);
		}
		jdbc.update("update vehicles set driver_id = null");
		jdbc.update("delete from vehicles");
		jdbc.update("delete from drivers");
	}

	// ---------- helpers ----------

	private long vehicle(String number, String status) {
		jdbc.update("""
				insert into vehicles (vehicle_number, company, type, brand, model, status, version)
				values (?, (select min(name) from companies), 'TRUCK', 'Tata', 'LPT', ?, 0)""", number, status);
		return jdbc.queryForObject("select id from vehicles where vehicle_number = ?", Long.class, number);
	}

	private long document(long vehicle, String type, String expiry) {
		jdbc.update("""
				insert into vehicle_documents (vehicle_id, type, expiry_date, file_name, content_type, size_bytes, uploaded_at)
				values (?, ?, ?, 'scan.pdf', 'application/pdf', 10, ?)""", vehicle, type, java.sql.Date.valueOf(expiry),
				Timestamp.from(Instant.parse("2026-01-01T00:00:00Z")));
		return jdbc.queryForObject("select max(id) from vehicle_documents", Long.class);
	}

	private long driver(String name, String licence, String expiry, String status) {
		jdbc.update("""
				insert into drivers (full_name, phone, licence_number, licence_expiry, status, version)
				values (?, '+8801711123456', ?, ?, ?, 0)""", name, licence, java.sql.Date.valueOf(expiry), status);
		return jdbc.queryForObject("select id from drivers where licence_number = ?", Long.class, licence);
	}

	private long maintenance(long vehicle, String date, String type, String cost, String nextDue) {
		jdbc.update("""
				insert into maintenance_records (vehicle_id, service_date, type, cost, vendor, next_service_due, version)
				values (?, ?, ?, ?, 'Dhaka Motors', ?, 0)""", vehicle, java.sql.Date.valueOf(date), type,
				new java.math.BigDecimal(cost), nextDue == null ? null : java.sql.Date.valueOf(nextDue));
		return jdbc.queryForObject("select max(id) from maintenance_records", Long.class);
	}

	private String dashboard() throws Exception {
		return mvc.perform(get("/api/dashboard")).andExpect(status().isOk()).andReturn().getResponse()
				.getContentAsString();
	}

	// ---------- tests ----------

	@Test
	void countsByStatusMatchTheSummary() throws Exception {
		vehicle("DSH-0001", "ACTIVE");
		vehicle("DSH-0002", "ACTIVE");
		vehicle("DSH-0003", "INACTIVE");
		String summary = mvc.perform(get("/api/vehicles/summary")).andReturn().getResponse().getContentAsString();

		assertThat(JsonPath.<Map<String, Object>>read(dashboard(), "$.vehicles"))
				.isEqualTo(JsonPath.<Map<String, Object>>read(summary, "$"));
	}

	@Test
	void renewedDocumentIsNotExpired() throws Exception {
		long v = vehicle("DSH-0010", "ACTIVE");
		document(v, "INSURANCE", "2026-10-01");
		mvc.perform(get("/api/dashboard")).andExpect(jsonPath("$.documents.expired").value(1));

		document(v, "INSURANCE", "2027-10-01");
		mvc.perform(get("/api/dashboard")).andExpect(jsonPath("$.documents.expired").value(0))
				.andExpect(jsonPath("$.documents.items.length()").value(0));

		document(v, "OTHER", "2026-10-01");
		document(v, "OTHER", "2027-10-01"); // Other is never a renewal of Other
		mvc.perform(get("/api/dashboard")).andExpect(jsonPath("$.documents.expired").value(1));
	}

	@Test
	void dueListsSplitAndSort() throws Exception {
		long v = vehicle("DSH-0020", "MAINTENANCE");
		document(v, "TAX_TOKEN", "2027-01-01"); // 31 days: not yet due
		long soon = document(v, "FITNESS", "2026-12-31"); // 30 days: expiring soon
		long expired = document(v, "INSURANCE", "2026-11-30"); // yesterday in Dhaka

		mvc.perform(get("/api/dashboard"))
				.andExpect(jsonPath("$.documents.expired").value(1))
				.andExpect(jsonPath("$.documents.expiringSoon").value(1))
				.andExpect(jsonPath("$.documents.items.length()").value(2))
				.andExpect(jsonPath("$.documents.items[0].documentId").value(expired))
				.andExpect(jsonPath("$.documents.items[0].vehicleId").value(v))
				.andExpect(jsonPath("$.documents.items[0].vehicleNumber").value("DSH-0020"))
				.andExpect(jsonPath("$.documents.items[0].type").value("INSURANCE"))
				.andExpect(jsonPath("$.documents.items[0].expiryDate").value("2026-11-30"))
				.andExpect(jsonPath("$.documents.items[0].status").value("EXPIRED"))
				.andExpect(jsonPath("$.documents.items[1].documentId").value(soon))
				.andExpect(jsonPath("$.documents.items[1].status").value("EXPIRING_SOON"));
	}

	@Test
	void listsCapAt20ButCountsAll() throws Exception {
		for (int i = 0; i < 25; i++) {
			driver("Driver " + i, "DK-%04d".formatted(i), "2026-11-01", "ACTIVE");
		}
		mvc.perform(get("/api/dashboard"))
				.andExpect(jsonPath("$.licences.expired").value(25))
				.andExpect(jsonPath("$.licences.items.length()").value(20))
				.andExpect(jsonPath("$.licences.items[0].fullName").value("Driver 0"))
				.andExpect(jsonPath("$.licences.items[0].licenceExpiry").value("2026-11-01"))
				.andExpect(jsonPath("$.licences.items[0].status").value("EXPIRED"));
	}

	@Test
	void inactiveRecordsLeftOut() throws Exception {
		long retired = vehicle("DSH-0030", "INACTIVE");
		document(retired, "INSURANCE", "2026-01-01");
		maintenance(retired, "2026-01-01", "OIL_CHANGE", "100.00", "2026-06-01");
		driver("Gone Driver", "DK-9999", "2026-01-01", "INACTIVE");

		mvc.perform(get("/api/dashboard"))
				.andExpect(jsonPath("$.documents.expired").value(0))
				.andExpect(jsonPath("$.services.expired").value(0))
				.andExpect(jsonPath("$.licences.expired").value(0))
				.andExpect(jsonPath("$.costByMonth[0].month").value("2026-07")); // costs still count every vehicle
	}

	@Test
	void servicesUseLatestRecordPerType() throws Exception {
		long v = vehicle("DSH-0040", "ACTIVE");
		maintenance(v, "2026-01-01", "OIL_CHANGE", "100.00", "2026-06-01"); // overdue, but replaced by the next one
		maintenance(v, "2026-11-01", "OIL_CHANGE", "100.00", "2027-05-01");
		long repair = maintenance(v, "2026-11-20", "REPAIR", "50.00", "2026-12-10");

		mvc.perform(get("/api/dashboard"))
				.andExpect(jsonPath("$.services.expired").value(0))
				.andExpect(jsonPath("$.services.expiringSoon").value(1))
				.andExpect(jsonPath("$.services.items.length()").value(1))
				.andExpect(jsonPath("$.services.items[0].recordId").value(repair))
				.andExpect(jsonPath("$.services.items[0].vehicleNumber").value("DSH-0040"))
				.andExpect(jsonPath("$.services.items[0].type").value("REPAIR"))
				.andExpect(jsonPath("$.services.items[0].dueDate").value("2026-12-10"))
				.andExpect(jsonPath("$.services.items[0].status").value("EXPIRING_SOON"));
	}

	@Test
	void costBySixMonths() throws Exception {
		long v = vehicle("DSH-0050", "ACTIVE");
		maintenance(v, "2026-06-30", "REPAIR", "100.00", null); // before the window
		maintenance(v, "2026-07-01", "REPAIR", "250.50", null);
		maintenance(v, "2026-07-15", "REPAIR", "49.50", null);
		maintenance(v, "2026-12-01", "REPAIR", "10.00", null); // today in Dhaka, still 30 Nov in UTC

		mvc.perform(get("/api/dashboard"))
				.andExpect(jsonPath("$.costByMonth.length()").value(6))
				.andExpect(jsonPath("$.costByMonth[0].month").value("2026-07"))
				.andExpect(jsonPath("$.costByMonth[0].total").value(300.0))
				.andExpect(jsonPath("$.costByMonth[1].month").value("2026-08"))
				.andExpect(jsonPath("$.costByMonth[1].total").value(0.0))
				.andExpect(jsonPath("$.costByMonth[4].month").value("2026-11"))
				.andExpect(jsonPath("$.costByMonth[4].total").value(0.0))
				.andExpect(jsonPath("$.costByMonth[5].month").value("2026-12"))
				.andExpect(jsonPath("$.costByMonth[5].total").value(10.0));
	}

	@Test
	void recentActivityNewestFirst() throws Exception {
		long v = vehicle("DSH-0060", "ACTIVE");
		jdbc.update("""
				insert into audit_events (occurred_at, actor, action, entity, entity_id, vehicle_id)
				values (?, 'boss@test.local', 'CREATE', 'vehicle', ?, ?), (?, 'boss@test.local', 'UPDATE', 'vehicle', ?, ?)""",
				Timestamp.from(Instant.parse("2026-11-01T00:00:00Z")), v, v,
				Timestamp.from(Instant.parse("2026-11-02T00:00:00Z")), v, v);
		mvc.perform(get("/api/dashboard"))
				.andExpect(jsonPath("$.recentActivity.length()").value(2))
				.andExpect(jsonPath("$.recentActivity[0].action").value("UPDATE"))
				.andExpect(jsonPath("$.recentActivity[0].actor").value("boss@test.local"))
				.andExpect(jsonPath("$.recentActivity[0].vehicleNumber").value("DSH-0060"));
	}

	@Test
	@WithMockUser(username = "viewer@test.local", roles = "VIEWER")
	void viewerGetsNoActorAndNoDriverDetails() throws Exception {
		long v = vehicle("DSH-0070", "ACTIVE");
		driver("Rahim Uddin", "DK-0070", "2026-12-05", "ACTIVE");
		jdbc.update("""
				insert into audit_events (occurred_at, actor, action, entity, entity_id, vehicle_id)
				values (?, 'boss@test.local', 'CREATE', 'vehicle', ?, ?)""",
				Timestamp.from(Instant.parse("2026-11-01T00:00:00Z")), v, v);

		String body = dashboard();
		assertThat(JsonPath.<Integer>read(body, "$.recentActivity.length()")).isEqualTo(1);
		assertThat(JsonPath.<String>read(body, "$.licences.items[0].fullName")).isEqualTo("Rahim Uddin");
		assertThat(body).doesNotContain("boss@test.local", "DK-0070", "8801711123456", "licenceNumber", "phone");
	}
}

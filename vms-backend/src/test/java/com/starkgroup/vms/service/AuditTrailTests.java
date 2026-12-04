package com.starkgroup.vms.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

import com.jayway.jsonpath.JsonPath;
import com.starkgroup.vms.repository.AuditEventRepository;

/** Every data change (and every document download) leaves exactly one stored event; a refused change leaves none. */
@SpringBootTest(properties = "app.upload.max-attempts=1000")
@ActiveProfiles("h2")
@Transactional
@WithMockUser(username = "admin@test.local", roles = "ADMIN")
class AuditTrailTests {

	private static final byte[] PDF = "%PDF-1.7 a scan".getBytes(StandardCharsets.US_ASCII);

	@Autowired
	WebApplicationContext context;

	@Autowired
	JdbcTemplate jdbc;

	MockMvc mvc;

	/** Other test classes commit events of their own: only rows written after this point belong to the test. */
	long firstId;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
		firstId = jdbc.queryForObject("select coalesce(max(id), 0) from audit_events", Long.class) + 1;
	}

	private ResultActions send(MockHttpServletRequestBuilder request, String body) throws Exception {
		return mvc.perform(request.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	private static long idFrom(ResultActions result) {
		String location = result.andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private static long version(ResultActions result) throws Exception {
		return JsonPath.<Number>read(result.andReturn().getResponse().getContentAsString(), "$.version").longValue();
	}

	private static String vehicle(String number, long version) {
		return """
				{"vehicleNumber": "%s", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "ACTIVE", "version": %d}""".formatted(number, version);
	}

	private long createVehicle(String number) throws Exception {
		return idFrom(send(post("/api/vehicles"), vehicle(number, 0)).andExpect(status().isCreated()));
	}

	private List<Map<String, Object>> events() {
		return jdbc.queryForList(
				"select actor, action, entity, entity_id, vehicle_id from audit_events where id >= ? order by id", firstId);
	}

	private int eventCount() {
		return jdbc.queryForObject("select count(*) from audit_events where id >= ?", Integer.class, firstId);
	}

	@Test
	void eachWriteStoresOneEvent() throws Exception {
		long v = createVehicle("AUD-0001");
		long v1 = version(send(put("/api/vehicles/" + v), vehicle("AUD-0001B", 0)).andExpect(status().isOk()));
		long record = idFrom(send(post("/api/vehicles/" + v + "/maintenance"), """
				{"serviceDate": "2026-11-02", "type": "REPAIR", "cost": 250.50, "vendor": "City Garage"}""")
				.andExpect(status().isCreated()));
		long doc = idFrom(mvc.perform(multipart("/api/vehicles/" + v + "/documents")
				.file(new MockMultipartFile("file", "scan.pdf", "application/pdf", PDF)).param("type", "INSURANCE"))
				.andExpect(status().isCreated()));
		mvc.perform(get("/api/vehicles/" + v + "/documents/" + doc + "/file")).andExpect(status().isOk());
		mvc.perform(delete("/api/vehicles/" + v + "/documents/" + doc)).andExpect(status().isNoContent());
		long driver = idFrom(send(post("/api/drivers"), """
				{"fullName": "Rahim Uddin", "phone": "+8801711123456", "licenceNumber": "DK-0420",
				 "licenceExpiry": "2028-01-01", "status": "ACTIVE"}""").andExpect(status().isCreated()));
		long v2 = version(send(put("/api/vehicles/" + v + "/driver"),
				"{\"driverId\": %d, \"vehicleVersion\": %d}".formatted(driver, v1)).andExpect(status().isOk()));
		mvc.perform(delete("/api/vehicles/" + v + "/driver").param("vehicleVersion", "" + v2))
				.andExpect(status().isOk());

		List<Map<String, Object>> events = events();
		assertThat(events).extracting(e -> e.get("ACTION")).containsExactly(
				"CREATE", "UPDATE", "CREATE", "CREATE", "DOWNLOAD", "DELETE", "CREATE", "ASSIGN", "UNASSIGN");
		assertThat(events).extracting(e -> e.get("ENTITY")).containsExactly(
				"vehicle", "vehicle", "maintenance", "document", "document", "document", "driver", "vehicle", "vehicle");
		assertThat(events).extracting(e -> ((Number) e.get("ENTITY_ID")).longValue()).containsExactly(
				v, v, record, doc, doc, doc, driver, v, v);
		assertThat(events).extracting(e -> e.get("VEHICLE_ID") == null ? null : ((Number) e.get("VEHICLE_ID")).longValue())
				.containsExactly(v, v, v, v, v, v, null, v, v);
		assertThat(events).allSatisfy(e -> assertThat(e.get("ACTOR")).isEqualTo("admin@test.local"));
	}

	@Test
	void refusedWritesStoreNothing() throws Exception {
		long v = createVehicle("AUD-0002");
		send(put("/api/vehicles/" + v), vehicle("AUD-0002B", 0)).andExpect(status().isOk()); // now version 1
		int before = eventCount();

		send(post("/api/vehicles"), vehicle(" ", 0)).andExpect(status().isBadRequest());
		send(post("/api/vehicles"), vehicle("AUD-0002B", 0)).andExpect(status().isConflict()); // duplicate
		send(put("/api/vehicles/" + v), vehicle("AUD-0002C", 0)).andExpect(status().isConflict()); // stale version

		assertThat(eventCount()).isEqualTo(before);
	}

	@Test
	@WithMockUser(username = "viewer@test.local", roles = "VIEWER")
	void viewerWriteStoresNothing() throws Exception {
		send(post("/api/vehicles"), vehicle("AUD-0003", 0)).andExpect(status().isForbidden());
		assertThat(eventCount()).isZero();
	}

	@Test
	void deletingAVehicleKeepsItsEvents() throws Exception {
		long v = createVehicle("AUD-0004");
		mvc.perform(delete("/api/vehicles/" + v)).andExpect(status().isNoContent());
		assertThat(events()).extracting(e -> e.get("ACTION")).containsExactly("CREATE", "DELETE");
	}

	@Test
	void theRepositoryCannotChangeOrRemoveEvents() {
		assertThat(Arrays.stream(AuditEventRepository.class.getMethods()).map(m -> m.getName()))
				.noneMatch(name -> name.startsWith("delete") || name.startsWith("update"));
	}
}

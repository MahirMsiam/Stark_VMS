package com.starkgroup.vms.controller;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.nio.charset.StandardCharsets;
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
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

import com.jayway.jsonpath.JsonPath;
import com.starkgroup.vms.repository.DocumentRepository;

/**
 * Documents on the real schema (H2). The clock is already 4 Dec 2026 in Dhaka (still the 3rd in UTC). The upload limit
 * is raised because every test signs in as the same admin (the limit itself: DocumentLimitTests).
 */
@SpringBootTest(properties = "app.upload.max-attempts=1000")
@ActiveProfiles("h2")
@Transactional
@WithMockUser(username = "admin@test.local", roles = "ADMIN")
@Import(DocumentControllerTests.FixedClock.class)
class DocumentControllerTests {

	@TestConfiguration
	static class FixedClock {
		@Bean
		@Primary
		Clock fixedClock() {
			return Clock.fixed(Instant.parse("2026-12-03T18:30:00Z"), ZoneId.of("Asia/Dhaka"));
		}
	}

	private static final byte[] PDF = "%PDF-1.7 a scan".getBytes(StandardCharsets.US_ASCII);

	@Autowired
	WebApplicationContext context;

	@Autowired
	JdbcTemplate jdbc;

	@Autowired
	DocumentRepository documents;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	// ---------- helpers ----------

	private long createVehicle(String number) throws Exception {
		String location = mvc.perform(post("/api/vehicles").contentType(MediaType.APPLICATION_JSON).content("""
				{"vehicleNumber": "%s", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "ACTIVE"}""".formatted(number)))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private static String url(long vehicle) {
		return "/api/vehicles/" + vehicle + "/documents";
	}

	private static MockMultipartFile pdf(String name) {
		return new MockMultipartFile("file", name, "application/pdf", PDF);
	}

	/** Fields as name, value, name, value... */
	private ResultActions upload(long vehicle, MockMultipartFile file, String... fields) throws Exception {
		MockMultipartHttpServletRequestBuilder request = multipart(url(vehicle));
		if (file != null) {
			request.file(file);
		}
		for (int i = 0; i < fields.length; i += 2) {
			request.param(fields[i], fields[i + 1]);
		}
		return mvc.perform(request);
	}

	private long add(long vehicle, String... fields) throws Exception {
		String location = upload(vehicle, pdf("scan.pdf"), fields).andExpect(status().isCreated())
				.andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private Map<String, Object> listed(long vehicle, long document) throws Exception {
		String body = mvc.perform(get(url(vehicle))).andExpect(status().isOk()).andReturn().getResponse()
				.getContentAsString();
		return JsonPath.<java.util.List<Map<String, Object>>>read(body, "$[?(@.id == " + document + ")]").getFirst();
	}

	// ---------- tests ----------

	@Test
	void uploadListDownloadDelete() throws Exception {
		long v = createVehicle("DOC-0001");
		mvc.perform(get(url(v))).andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));

		long id = add(v, "type", "INSURANCE", "documentNumber", "  INS-77 ", "issueDate", "2026-01-01",
				"expiryDate", "2027-06-30");
		mvc.perform(get(url(v)))
				.andExpect(jsonPath("$[0].id").value(id))
				.andExpect(jsonPath("$[0].type").value("INSURANCE"))
				.andExpect(jsonPath("$[0].documentNumber").value("INS-77"))
				.andExpect(jsonPath("$[0].issueDate").value("2026-01-01"))
				.andExpect(jsonPath("$[0].expiryDate").value("2027-06-30"))
				.andExpect(jsonPath("$[0].status").value("VALID"))
				.andExpect(jsonPath("$[0].replaced").value(false))
				.andExpect(jsonPath("$[0].fileName").value("scan.pdf"))
				.andExpect(jsonPath("$[0].sizeBytes").value(PDF.length))
				.andExpect(jsonPath("$[0].uploadedAt").value("2026-12-03T18:30:00Z"));

		mvc.perform(get(url(v) + "/" + id + "/file")).andExpect(status().isOk())
				.andExpect(header().string(HttpHeaders.CONTENT_TYPE, "application/pdf"))
				.andExpect(content().bytes(PDF));

		mvc.perform(delete(url(v) + "/" + id)).andExpect(status().isNoContent());
		assertThat(documents.count()).isZero(); // also flushes the delete
		assertThat(jdbc.queryForObject("select count(*) from document_files where document_id = ?", Integer.class, id))
				.isZero();
		mvc.perform(get(url(v) + "/" + id + "/file")).andExpect(status().isNotFound());
	}

	@Test
	void listNeverCarriesFileBytes() throws Exception {
		long v = createVehicle("DOC-0002");
		add(v, "type", "FITNESS", "documentNumber", "F-1", "issueDate", "2026-01-01", "expiryDate", "2027-01-01");
		String body = mvc.perform(get(url(v))).andReturn().getResponse().getContentAsString();
		assertThat(JsonPath.<Map<String, Object>>read(body, "$[0]").keySet()).containsExactlyInAnyOrder("id", "type",
				"documentNumber", "issueDate", "expiryDate", "status", "replaced", "fileName", "sizeBytes",
				"uploadedAt");
	}

	@Test
	void invalidUploadsReturnFieldErrors() throws Exception {
		long v = createVehicle("DOC-0003");
		upload(v, null, "type", "OTHER").andExpect(status().isBadRequest()).andExpect(jsonPath("$.errors.file").exists());
		upload(v, new MockMultipartFile("file", "a.pdf", "application/pdf", "plain text".getBytes()), "type", "OTHER")
				.andExpect(status().isBadRequest()).andExpect(jsonPath("$.errors.file").exists());
		upload(v, pdf("a.pdf")).andExpect(jsonPath("$.errors.type").value("Document type is required"));
		upload(v, pdf("a.pdf"), "type", "PASSPORT").andExpect(jsonPath("$.errors.type").value("Invalid value"));
		upload(v, pdf("a.pdf"), "type", "OTHER", "documentNumber", "x".repeat(51))
				.andExpect(jsonPath("$.errors.documentNumber").exists());
		upload(v, pdf("a.pdf"), "type", "OTHER", "issueDate", "2026-12-05")
				.andExpect(status().isBadRequest()).andExpect(jsonPath("$.errors.issueDate").exists());
		upload(v, pdf("a.pdf"), "type", "OTHER", "issueDate", "2026-01-01", "expiryDate", "2026-01-01")
				.andExpect(jsonPath("$.errors.expiryDate").exists());
		upload(v, pdf("a.pdf"), "type", "OTHER", "issueDate", "1979-12-31")
				.andExpect(jsonPath("$.errors.issueDate").exists());
		upload(v, pdf("a.pdf"), "type", "OTHER", "expiryDate", "2101-01-01")
				.andExpect(jsonPath("$.errors.expiryDate").exists());
		upload(v, pdf("a.pdf"), "type", "OTHER", "expiryDate", "soon")
				.andExpect(jsonPath("$.errors.expiryDate").value("Invalid value"));
		assertThat(documents.count()).isZero();
		// Today is a valid issue date, and empty optional fields mean "not given".
		add(v, "type", "OTHER", "issueDate", "2026-12-04", "documentNumber", "", "expiryDate", "");
	}

	@Test
	void expiryStatusIsJudgedInDhaka() throws Exception {
		long v = createVehicle("DOC-0004");
		long yesterday = add(v, "type", "OTHER", "expiryDate", "2026-12-03");
		long today = add(v, "type", "OTHER", "expiryDate", "2026-12-04");
		long later = add(v, "type", "OTHER", "expiryDate", "2027-01-04");
		long never = add(v, "type", "OTHER");
		assertThat(listed(v, yesterday)).containsEntry("status", "EXPIRED");
		assertThat(listed(v, today)).containsEntry("status", "EXPIRING_SOON");
		assertThat(listed(v, later)).containsEntry("status", "VALID");
		assertThat(listed(v, never)).containsEntry("status", null);
	}

	@Test
	void aRenewalReplacesTheOlderDocument() throws Exception {
		long v = createVehicle("DOC-0005");
		long old = add(v, "type", "INSURANCE", "expiryDate", "2026-01-01");
		long renewed = add(v, "type", "INSURANCE", "expiryDate", "2027-12-01");
		long undated = add(v, "type", "INSURANCE");
		long firstOther = add(v, "type", "OTHER", "expiryDate", "2026-01-01");
		long secondOther = add(v, "type", "OTHER", "expiryDate", "2027-12-01");
		long fitness = add(v, "type", "FITNESS", "expiryDate", "2027-01-01");
		long fitnessAgain = add(v, "type", "FITNESS", "expiryDate", "2027-01-01");

		assertThat(listed(v, old)).containsEntry("replaced", true).containsEntry("status", null);
		assertThat(listed(v, renewed)).containsEntry("replaced", false).containsEntry("status", "VALID");
		assertThat(listed(v, undated)).containsEntry("replaced", false);
		assertThat(listed(v, firstOther)).containsEntry("replaced", false).containsEntry("status", "EXPIRED");
		assertThat(listed(v, secondOther)).containsEntry("replaced", false);
		assertThat(listed(v, fitness)).containsEntry("replaced", true); // same date: the later upload wins
		assertThat(listed(v, fitnessAgain)).containsEntry("replaced", false);

		// By type (enum order), then latest expiry first, undated last.
		String body = mvc.perform(get(url(v))).andReturn().getResponse().getContentAsString();
		assertThat(JsonPath.<java.util.List<Integer>>read(body, "$[*].id")).containsExactly((int) renewed, (int) old,
				(int) undated, (int) fitnessAgain, (int) fitness, (int) secondOther, (int) firstOther);
	}

	@Test
	void documentOfAnotherVehicleIsNotFound() throws Exception {
		long mine = createVehicle("DOC-0006");
		long other = createVehicle("DOC-0007");
		long id = add(mine, "type", "OTHER");
		mvc.perform(get(url(other) + "/" + id + "/file")).andExpect(status().isNotFound());
		mvc.perform(delete(url(other) + "/" + id)).andExpect(status().isNotFound());
		mvc.perform(get(url(mine) + "/" + id + "/file")).andExpect(status().isOk());
		mvc.perform(get(url(999999))).andExpect(status().isNotFound());
		upload(999999, pdf("a.pdf"), "type", "OTHER").andExpect(status().isNotFound());
	}

	@Test
	void downloadIsAnAttachmentWithAnEncodedName() throws Exception {
		long v = createVehicle("DOC-0008");
		String location = upload(v, pdf("বীমা \"2026\"\r\n.pdf"), "type", "INSURANCE").andExpect(status().isCreated())
				.andReturn().getResponse().getHeader("Location");
		String disposition = mvc.perform(get(location + "/file")).andReturn().getResponse()
				.getHeader(HttpHeaders.CONTENT_DISPOSITION);
		assertThat(disposition).startsWith("attachment").contains("filename*=UTF-8''").doesNotContain("\r", "\n");
	}

	@Test
	void aJsonBodyIsNotAnUpload() throws Exception {
		long v = createVehicle("DOC-0009");
		mvc.perform(post(url(v)).contentType(MediaType.APPLICATION_JSON).content("{}"))
				.andExpect(status().isUnsupportedMediaType());
	}

	@Test
	void aVehicleWithDocumentsCannotBeDeleted() throws Exception {
		long v = createVehicle("DOC-0010");
		long id = add(v, "type", "OTHER");
		mvc.perform(delete("/api/vehicles/" + v)).andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("VEHICLE_HAS_HISTORY"))
				.andExpect(jsonPath("$.detail").value(org.hamcrest.Matchers.containsString("document history")));
		mvc.perform(delete(url(v) + "/" + id)).andExpect(status().isNoContent());
		mvc.perform(delete("/api/vehicles/" + v)).andExpect(status().isNoContent());
	}
}

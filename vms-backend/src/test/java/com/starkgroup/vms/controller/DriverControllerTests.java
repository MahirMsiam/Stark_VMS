package com.starkgroup.vms.controller;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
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

/** Driver CRUD, search and licence status, on the real schema (H2). "Today" is fixed at 3 Dec 2026 in Dhaka. */
@SpringBootTest
@ActiveProfiles("h2")
@Transactional
@WithMockUser(roles = "ADMIN")
@Import(DriverControllerTests.FixedClock.class)
class DriverControllerTests {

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

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	private static String json(String name, String licence, String expiry, String state, int version) {
		return """
				{"fullName": "%s", "phone": "+8801711123456", "licenceNumber": "%s", "licenceExpiry": "%s",
				 "status": "%s", "address": "House 1, Road 2, Dhaka", "version": %d}""".formatted(name, licence, expiry, state, version);
	}

	private ResultActions send(MockHttpServletRequestBuilder request, String body) throws Exception {
		return mvc.perform(request.contentType(MediaType.APPLICATION_JSON).content(body));
	}

	private long createDriver(String name, String licence, String expiry) throws Exception {
		String location = send(post("/api/drivers"), json(name, licence, expiry, "ACTIVE", 0))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		return Long.parseLong(location.substring(location.lastIndexOf('/') + 1));
	}

	private ResultActions list(String... paramNamesAndValues) throws Exception {
		var request = get("/api/drivers");
		for (int i = 0; i < paramNamesAndValues.length; i += 2) {
			request = request.param(paramNamesAndValues[i], paramNamesAndValues[i + 1]);
		}
		return mvc.perform(request);
	}

	@Test
	void fullCrudFlow() throws Exception {
		send(post("/api/drivers"), json("Rahim Uddin", " dk 0123 456 ", "2028-05-01", "ACTIVE", 0))
				.andExpect(status().isCreated())
				.andExpect(header().exists("Location"))
				.andExpect(jsonPath("$.licenceNumber").value("DK0123456")) // normalized
				.andExpect(jsonPath("$.licenceExpiry").value("2028-05-01"))
				.andExpect(jsonPath("$.licenceStatus").value("VALID"))
				.andExpect(jsonPath("$.phone").value("+8801711123456")) // an admin sees the full value
				.andExpect(jsonPath("$.address").value("House 1, Road 2, Dhaka"))
				.andExpect(jsonPath("$.version").value(0));
		long id = createDriver("Karim Mia", "DK-7777777", "2027-01-15");

		mvc.perform(get("/api/drivers/" + id)).andExpect(status().isOk()).andExpect(jsonPath("$.fullName").value("Karim Mia"));
		send(put("/api/drivers/" + id), json("Karim Mia", "DK-7777777", "2027-06-30", "INACTIVE", 0))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status").value("INACTIVE"))
				.andExpect(jsonPath("$.version").value(1));
		mvc.perform(delete("/api/drivers/" + id)).andExpect(status().isNoContent());
		mvc.perform(get("/api/drivers/" + id)).andExpect(status().isNotFound());
	}

	@Test
	void duplicateLicenceIs409WithItsOwnCodeEvenWhenWrittenDifferently() throws Exception {
		createDriver("Rahim Uddin", "DK-0001", "2028-05-01");

		send(post("/api/drivers"), json("Someone Else", " dk-0001 ", "2028-05-01", "ACTIVE", 0))
				.andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("DUPLICATE_LICENCE_NUMBER"))
				.andExpect(jsonPath("$.detail").value("Licence number DK-0001 is already registered"));
	}

	@Test
	void staleDriverUpdateIs409() throws Exception {
		long id = createDriver("Rahim Uddin", "DK-0002", "2028-05-01");
		// A real change (an update that changes nothing does not bump the version).
		send(put("/api/drivers/" + id), json("Rahim Uddin", "DK-0002", "2028-06-01", "ACTIVE", 0))
				.andExpect(status().isOk()).andExpect(jsonPath("$.version").value(1));

		send(put("/api/drivers/" + id), json("Rahim Uddin", "DK-0002", "2029-05-01", "ACTIVE", 0)) // still holds version 0
				.andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("STALE_VERSION"));
	}

	@Test
	void missingDriverIs404OnReadUpdateDelete() throws Exception {
		mvc.perform(get("/api/drivers/999999")).andExpect(status().isNotFound());
		send(put("/api/drivers/999999"), json("Rahim Uddin", "DK-0003", "2028-05-01", "ACTIVE", 0)).andExpect(status().isNotFound());
		mvc.perform(delete("/api/drivers/999999")).andExpect(status().isNotFound());
	}

	@Test
	void licenceStatusFilterUsesTodayInDhaka() throws Exception {
		createDriver("Expired One", "DK-1001", "2026-11-30");
		createDriver("Soon One", "DK-1002", "2026-12-20");
		createDriver("Valid One", "DK-1003", "2027-06-01");

		list("licence", "EXPIRED").andExpect(jsonPath("$.totalItems").value(1)).andExpect(jsonPath("$.items[0].fullName").value("Expired One"));
		list("licence", "EXPIRING_SOON").andExpect(jsonPath("$.totalItems").value(1)).andExpect(jsonPath("$.items[0].licenceStatus").value("EXPIRING_SOON"));
		list("licence", "VALID").andExpect(jsonPath("$.totalItems").value(1)).andExpect(jsonPath("$.items[0].fullName").value("Valid One"));
		list().andExpect(jsonPath("$.totalItems").value(3));
	}

	@Test
	void searchMatchesNameAndLicenceIgnoringCaseAndTreatsWildcardsLiterally() throws Exception {
		createDriver("Abdul_Karim", "DK-2001", "2028-01-01");
		createDriver("AbdulXKarim", "DK-2002", "2028-01-01");

		list("q", "abdul karim").andExpect(jsonPath("$.totalItems").value(0)); // a space is not an underscore
		list("q", "l_k").andExpect(jsonPath("$.totalItems").value(1)).andExpect(jsonPath("$.items[0].licenceNumber").value("DK-2001"));
		list("q", "dk-2002").andExpect(jsonPath("$.totalItems").value(1));
		list("q", "%").andExpect(jsonPath("$.totalItems").value(0));
	}

	@Test
	void listIsPagedAndSortedWithAStableOrder() throws Exception {
		createDriver("Zed", "DK-3001", "2028-01-01");
		createDriver("Amin", "DK-3002", "2028-01-01");
		createDriver("Babu", "DK-3003", "2028-01-01");

		list("sort", "fullName", "size", "2").andExpect(jsonPath("$.items[0].fullName").value("Amin"))
				.andExpect(jsonPath("$.items[1].fullName").value("Babu")).andExpect(jsonPath("$.totalPages").value(2));
		list("sort", "licenceExpiry", "direction", "desc").andExpect(jsonPath("$.items[0].fullName").value("Zed")); // ties: by id
	}

	@Test
	void invalidListParametersAre400WithAFieldMessageAndNoInternals() throws Exception {
		String[][] bad = { { "sort", "licenceNumber" }, { "sort", "id,desc" }, { "direction", "up" }, { "size", "101" },
				{ "page", "-1" }, { "status", "RETIRED" }, { "licence", "SOON" }, { "q", "x".repeat(31) } };
		for (String[] param : bad) {
			list(param[0], param[1]).andExpect(status().isBadRequest())
					.andExpect(jsonPath("$.errors." + param[0]).exists())
					.andExpect(content().string(not(containsString("java."))));
		}
	}

	@Test
	void invalidBodyReturnsFieldErrors() throws Exception {
		send(post("/api/drivers"), """
				{"fullName": "R", "phone": "abc", "licenceNumber": "x", "status": "ACTIVE"}""")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.fullName").exists())
				.andExpect(jsonPath("$.errors.phone").exists())
				.andExpect(jsonPath("$.errors.licenceNumber").exists())
				.andExpect(jsonPath("$.errors.licenceExpiry").value("Licence expiry date is required"));
		send(post("/api/drivers"), json("Rahim Uddin", "DK-9999", "9999-12-31", "ACTIVE", 0)) // a date the database cannot hold
				.andExpect(status().isBadRequest()).andExpect(jsonPath("$.errors.licenceExpiry").exists());
	}
}

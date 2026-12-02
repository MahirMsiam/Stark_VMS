package com.starkgroup.vms.controller;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** The company list is the one source of truth for the register form and for vehicle validation. */
@SpringBootTest
@ActiveProfiles("h2")
@WithMockUser(roles = "VIEWER") // any signed-in user may read it; the 401 case is in AuthSecurityTests
class CompanyControllerTests {

	@Autowired
	WebApplicationContext context;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	@Test
	void listsTheSeededCompaniesSortedByName() throws Exception {
		mvc.perform(get("/api/companies"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$[0]").value("Stark Construction"))
				.andExpect(jsonPath("$[1]").value("Stark Energy"))
				.andExpect(jsonPath("$[2]").value("Stark Logistics"))
				.andExpect(jsonPath("$[3]").value("Stark Motors"))
				.andExpect(jsonPath("$.length()").value(4));
	}
}

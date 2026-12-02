package com.starkgroup.vms.controller;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

/** GET /api/vehicles (search, filters, sorting, paging) and GET /api/vehicles/summary, on the real schema (H2). */
@SpringBootTest
@ActiveProfiles("h2")
@Transactional
@WithMockUser(roles = "ADMIN")
class VehicleSearchTests {

	@Autowired
	WebApplicationContext context;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	private void vehicle(String number, String company, String type, String brand, String model, String state)
			throws Exception {
		mvc.perform(post("/api/vehicles").contentType(MediaType.APPLICATION_JSON).content("""
				{"vehicleNumber": "%s", "company": "%s", "type": "%s", "brand": "%s", "model": "%s", "status": "%s"}"""
				.formatted(number, company, type, brand, model, state))).andExpect(status().isCreated());
	}

	private void vehicle(String number) throws Exception {
		vehicle(number, "Stark Logistics", "TRUCK", "Tata", "LPT 1613", "ACTIVE");
	}

	private ResultActions list(String... paramNamesAndValues) throws Exception {
		var request = get("/api/vehicles");
		for (int i = 0; i < paramNamesAndValues.length; i += 2) {
			request = request.param(paramNamesAndValues[i], paramNamesAndValues[i + 1]);
		}
		return mvc.perform(request);
	}

	@Test
	void listIsPagedOldestFirstByDefault() throws Exception {
		vehicle("AA-0001");
		vehicle("AA-0002");
		vehicle("AA-0003");

		list("size", "2").andExpect(status().isOk())
				.andExpect(jsonPath("$.items.length()").value(2))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("AA-0001"))
				.andExpect(jsonPath("$.page").value(0))
				.andExpect(jsonPath("$.size").value(2))
				.andExpect(jsonPath("$.totalItems").value(3))
				.andExpect(jsonPath("$.totalPages").value(2));
		list("size", "2", "page", "1")
				.andExpect(jsonPath("$.items.length()").value(1))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("AA-0003"));
		list().andExpect(jsonPath("$.size").value(20)); // default page size
	}

	@Test
	void searchMatchesNumberCompanyBrandAndModelIgnoringCaseAndSpacing() throws Exception {
		vehicle("DHAKA METRO-GA-11-2345", "Stark Motors", "CAR", "Toyota", "Premio", "ACTIVE");
		vehicle("KA-0002", "Stark Energy", "VAN", "Nissan", "Urvan", "ACTIVE");

		list("q", "premio").andExpect(jsonPath("$.totalItems").value(1))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("DHAKA METRO-GA-11-2345"));
		list("q", "  dhaka   metro ").andExpect(jsonPath("$.totalItems").value(1)); // typed like a plate is stored
		list("q", "ga-11").andExpect(jsonPath("$.totalItems").value(1));
		list("q", "STARK ENERGY").andExpect(jsonPath("$.items[0].vehicleNumber").value("KA-0002"));
		list("q", "nissan").andExpect(jsonPath("$.totalItems").value(1));
		list("q", "zzz").andExpect(status().isOk()).andExpect(jsonPath("$.totalItems").value(0))
				.andExpect(jsonPath("$.items.length()").value(0));
		list("q", "   ").andExpect(jsonPath("$.totalItems").value(2)); // blank = no search
	}

	@Test
	void searchTreatsWildcardCharactersLiterally() throws Exception {
		vehicle("WC-0001", "Stark Motors", "CAR", "A_B", "X", "ACTIVE");
		vehicle("WC-0002", "Stark Motors", "CAR", "AXB", "X", "ACTIVE");
		vehicle("WC-0003", "Stark Motors", "CAR", "Fifty%", "X", "ACTIVE");

		list("q", "a_b").andExpect(jsonPath("$.totalItems").value(1))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("WC-0001"));
		list("q", "%").andExpect(jsonPath("$.totalItems").value(1))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("WC-0003"));
		list("q", "_").andExpect(jsonPath("$.totalItems").value(1));
	}

	@Test
	void filtersCombineWithEachOtherAndWithSearch() throws Exception {
		vehicle("FL-0001", "Stark Motors", "VAN", "Nissan", "Urvan", "MAINTENANCE");
		vehicle("FL-0002", "Stark Motors", "VAN", "Nissan", "Urvan", "ACTIVE");
		vehicle("FL-0003", "Stark Energy", "VAN", "Nissan", "Urvan", "MAINTENANCE");
		vehicle("FL-0004", "Stark Motors", "CAR", "Toyota", "Premio", "MAINTENANCE");

		list("status", "MAINTENANCE").andExpect(jsonPath("$.totalItems").value(3));
		list("status", "MAINTENANCE", "type", "VAN").andExpect(jsonPath("$.totalItems").value(2));
		list("status", "MAINTENANCE", "type", "VAN", "company", "Stark Motors")
				.andExpect(jsonPath("$.totalItems").value(1))
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("FL-0001"));
		list("company", "Stark Motors", "q", "toyota").andExpect(jsonPath("$.totalItems").value(1));
	}

	@Test
	void sortsByTheRequestedFieldThenByIdSoPagesAreStable() throws Exception {
		vehicle("SO-0001", "Stark Motors", "CAR", "Zeta", "X", "ACTIVE");
		vehicle("SO-0002", "Stark Motors", "CAR", "Alpha", "X", "ACTIVE");
		vehicle("SO-0003", "Stark Motors", "CAR", "Alpha", "X", "ACTIVE");

		list("sort", "brand").andExpect(jsonPath("$.items[0].vehicleNumber").value("SO-0002"))
				.andExpect(jsonPath("$.items[1].vehicleNumber").value("SO-0003")) // same brand: by id
				.andExpect(jsonPath("$.items[2].vehicleNumber").value("SO-0001"));
		list("sort", "brand", "direction", "desc").andExpect(jsonPath("$.items[0].vehicleNumber").value("SO-0001"));
		list("sort", "vehicleNumber", "direction", "desc")
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("SO-0003"));
	}

	@Test
	void aPageBeyondTheEndIsEmptyNotAnError() throws Exception {
		vehicle("PG-0001");

		list("page", "5").andExpect(status().isOk())
				.andExpect(jsonPath("$.items.length()").value(0))
				.andExpect(jsonPath("$.totalItems").value(1))
				.andExpect(jsonPath("$.page").value(5));
	}

	@Test
	void invalidListParametersAre400WithAFieldMessageAndNoInternals() throws Exception {
		String[][] bad = {
				{ "sort", "passwordHash" }, { "sort", "id,desc" }, { "direction", "sideways" },
				{ "size", "101" }, { "size", "0" }, { "size", "abc" }, { "page", "-1" },
				{ "status", "FLYING" }, { "type", "PLANE" }, { "q", "x".repeat(31) },
				{ "company", "c".repeat(101) } };
		for (String[] param : bad) {
			list(param[0], param[1])
					.andExpect(status().isBadRequest())
					.andExpect(jsonPath("$.errors." + param[0]).exists())
					.andExpect(content().string(not(containsString("java."))))
					.andExpect(content().string(not(containsString("Failed to convert"))));
		}
		list("status", "FLYING").andExpect(jsonPath("$.errors.status").value("Invalid value"));
	}

	@Test
	void summaryCountsEveryStatusIncludingZeros() throws Exception {
		vehicle("SU-0001", "Stark Motors", "CAR", "Toyota", "Premio", "ACTIVE");
		vehicle("SU-0002", "Stark Motors", "CAR", "Toyota", "Premio", "ACTIVE");
		vehicle("SU-0003", "Stark Motors", "CAR", "Toyota", "Premio", "MAINTENANCE");

		mvc.perform(get("/api/vehicles/summary")).andExpect(status().isOk())
				.andExpect(jsonPath("$.total").value(3))
				.andExpect(jsonPath("$.byStatus.ACTIVE").value(2))
				.andExpect(jsonPath("$.byStatus.MAINTENANCE").value(1))
				.andExpect(jsonPath("$.byStatus.INACTIVE").value(0));
	}

	@Test
	void summaryOfAnEmptyFleetIsAllZeros() throws Exception {
		mvc.perform(get("/api/vehicles/summary")).andExpect(jsonPath("$.total").value(0))
				.andExpect(jsonPath("$.byStatus.ACTIVE").value(0));
	}
}

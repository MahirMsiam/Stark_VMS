package com.starkgroup.vms.controller;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Arrays;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.test.context.support.WithMockUser;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

/** The storage and rate limits, set low here. Each test signs in as its own user, so throttle counts do not mix. */
@SpringBootTest(properties = { "spring.datasource.url=jdbc:h2:mem:document_limits;DB_CLOSE_DELAY=-1;MODE=MySQL",
		"app.documents.max-per-vehicle=3", "app.documents.max-total=100B", "app.upload.max-attempts=6" })
@ActiveProfiles("h2")
@Transactional
class DocumentLimitTests {

	@Autowired
	WebApplicationContext context;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).build();
	}

	private String createVehicle(String number) throws Exception {
		return mvc.perform(post("/api/vehicles").contentType(MediaType.APPLICATION_JSON).content("""
				{"vehicleNumber": "%s", "company": "Stark Logistics", "type": "TRUCK", "brand": "Tata",
				 "model": "LPT 1613", "status": "ACTIVE"}""".formatted(number)))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
	}

	/** A valid PDF of the given size. */
	private ResultActions upload(String vehicle, int size) throws Exception {
		byte[] content = Arrays.copyOf("%PDF-1.7".getBytes(), size);
		return mvc.perform(multipart(vehicle + "/documents")
				.file(new MockMultipartFile("file", "a.pdf", "application/pdf", content)).param("type", "OTHER"));
	}

	@Test
	@WithMockUser(username = "cap@test.local", roles = "ADMIN")
	void perVehicleCapGives409() throws Exception {
		String v = createVehicle("LIM-0001");
		for (int i = 0; i < 3; i++) {
			upload(v, 10).andExpect(status().isCreated());
		}
		upload(v, 10).andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("TOO_MANY_DOCUMENTS"));
		upload(createVehicle("LIM-0002"), 10).andExpect(status().isCreated());
	}

	@Test
	@WithMockUser(username = "total@test.local", roles = "ADMIN")
	void totalStorageCapGives409() throws Exception {
		String v = createVehicle("LIM-0003");
		upload(v, 40).andExpect(status().isCreated());
		upload(v, 60).andExpect(status().isCreated()); // exactly at the limit
		upload(createVehicle("LIM-0004"), 10).andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("STORAGE_FULL"));
	}

	@Test
	@WithMockUser(username = "free@test.local", roles = "ADMIN")
	void deletingFreesSpace() throws Exception {
		String v = createVehicle("LIM-0005");
		String first = upload(v, 60).andReturn().getResponse().getHeader("Location");
		upload(v, 60).andExpect(status().isConflict());
		mvc.perform(delete(first)).andExpect(status().isNoContent());
		upload(v, 60).andExpect(status().isCreated());
	}

	@Test
	@WithMockUser(username = "busy@test.local", roles = "ADMIN")
	void uploadsAreThrottledPerUser() throws Exception {
		String v = createVehicle("LIM-0006");
		MockMultipartFile text = new MockMultipartFile("file", "a.pdf", "application/pdf", "not a pdf".getBytes());
		for (int i = 0; i < 4; i++) { // refused files count too
			mvc.perform(multipart(v + "/documents").file(text).param("type", "OTHER"))
					.andExpect(status().isBadRequest());
		}
		upload(v, 10).andExpect(status().isCreated());
		upload(v, 10).andExpect(status().isCreated());
		upload(v, 10).andExpect(status().isTooManyRequests()).andExpect(header().exists("Retry-After"))
				.andExpect(jsonPath("$.code").value("TOO_MANY_UPLOADS"));
	}
}

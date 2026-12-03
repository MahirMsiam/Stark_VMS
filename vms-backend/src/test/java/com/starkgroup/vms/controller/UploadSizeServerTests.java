package com.starkgroup.vms.controller;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpRequest.BodyPublishers;
import java.net.http.HttpResponse;
import java.net.http.HttpResponse.BodyHandlers;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.test.context.ActiveProfiles;

/** Over real HTTP: MockMvc does not parse multipart bodies or apply the server's upload limits. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = {
		"spring.datasource.url=jdbc:h2:mem:upload_http;DB_CLOSE_DELAY=-1;MODE=MySQL",
		"app.admin.email=admin@test.local", "app.admin.password=correct-horse-battery-staple" })
@ActiveProfiles("h2")
class UploadSizeServerTests {

	@LocalServerPort
	int port;

	private final HttpClient http = HttpClient.newHttpClient();

	private HttpRequest.Builder request(String path) {
		return HttpRequest.newBuilder(URI.create("http://localhost:" + port + path));
	}

	private String token() throws Exception {
		HttpResponse<String> login = http.send(request("/api/auth/login").header("Content-Type", "application/json")
				.POST(BodyPublishers.ofString(
						"{\"email\":\"admin@test.local\",\"password\":\"correct-horse-battery-staple\"}"))
				.build(), BodyHandlers.ofString());
		return login.body().replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");
	}

	@Test
	void aBrokenMultipartBodyIsABadRequest() throws Exception {
		HttpResponse<String> response = http.send(request("/api/vehicles/1/documents")
				.header("Authorization", "Bearer " + token())
				.header("Content-Type", "multipart/form-data; boundary=xyz")
				.POST(BodyPublishers.ofString("--xyz\r\nnot a part")).build(), BodyHandlers.ofString());
		assertThat(response.statusCode()).isEqualTo(400);
		assertThat(response.body()).doesNotContain("Exception");
	}
}

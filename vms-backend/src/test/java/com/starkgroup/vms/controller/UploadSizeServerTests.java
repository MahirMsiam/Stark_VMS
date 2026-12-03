package com.starkgroup.vms.controller;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpRequest.BodyPublishers;
import java.net.http.HttpResponse;
import java.net.http.HttpResponse.BodyHandlers;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;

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

	private String createVehicle(String auth) throws Exception {
		return http.send(request("/api/vehicles").header("Authorization", auth).header("Content-Type", "application/json")
				.POST(BodyPublishers.ofString("""
						{"vehicleNumber":"SIZE-0001","company":"Stark Motors","type":"CAR","brand":"Toyota","model":"Premio","status":"ACTIVE"}"""))
				.build(), BodyHandlers.ofString()).headers().firstValue("Location").orElseThrow();
	}

	private HttpResponse<String> upload(String auth, String vehicle, int size) throws Exception {
		ByteArrayOutputStream body = new ByteArrayOutputStream();
		body.writeBytes("""
				--xyz\r
				Content-Disposition: form-data; name="type"\r
				\r
				OTHER\r
				--xyz\r
				Content-Disposition: form-data; name="file"; filename="big.pdf"\r
				Content-Type: application/pdf\r
				\r
				""".getBytes(StandardCharsets.US_ASCII));
		body.writeBytes(Arrays.copyOf("%PDF-1.7".getBytes(), size));
		body.writeBytes("\r\n--xyz--\r\n".getBytes(StandardCharsets.US_ASCII));
		return http.send(request(vehicle + "/documents").header("Authorization", auth)
				.header("Content-Type", "multipart/form-data; boundary=xyz")
				.POST(BodyPublishers.ofByteArray(body.toByteArray())).build(), BodyHandlers.ofString());
	}

	@Test
	void oversizedUploadGets413WithACode() throws Exception {
		String auth = "Bearer " + token();
		String vehicle = createVehicle(auth);
		HttpResponse<String> tooBig = upload(auth, vehicle, 7 * 1024 * 1024);
		assertThat(tooBig.statusCode()).isEqualTo(413);
		assertThat(tooBig.body()).contains("\"code\":\"FILE_TOO_LARGE\"");
		assertThat(upload(auth, vehicle, 5 * 1024 * 1024).statusCode()).isEqualTo(201);
	}
}

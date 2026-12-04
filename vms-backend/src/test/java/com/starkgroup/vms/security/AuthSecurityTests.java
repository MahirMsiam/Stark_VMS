package com.starkgroup.vms.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Duration;
import java.time.Instant;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.context.WebApplicationContext;

import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import com.starkgroup.vms.dto.LoginRequest;
import com.starkgroup.vms.entity.AppUser;
import com.starkgroup.vms.entity.Role;
import com.starkgroup.vms.repository.AppUserRepository;
import com.starkgroup.vms.service.TokenService;

/** The real security filter chain: login, protected vehicle endpoints, token checks. */
@SpringBootTest(properties = {
		"app.admin.email=Admin@Test.local", // stored lower case
		"app.admin.password=correct-horse-battery-staple" })
@ActiveProfiles("h2")
@Transactional
class AuthSecurityTests {

	private static final String PASSWORD = "correct-horse-battery-staple";

	@Autowired
	WebApplicationContext context;

	@Autowired
	AppUserRepository users;

	@Autowired
	JwtEncoder jwtEncoder;

	@Autowired
	PasswordEncoder passwordEncoder;

	MockMvc mvc;

	@BeforeEach
	void setUp() {
		mvc = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
	}

	private ResultActions login(String email, String password) throws Exception {
		return mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
				.content("{\"email\":\"%s\",\"password\":\"%s\"}".formatted(email, password)));
	}

	private String token() throws Exception {
		String body = login("admin@test.local", PASSWORD).andReturn().getResponse().getContentAsString();
		return body.replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");
	}

	@Test
	void validLoginReturnsBearerToken() throws Exception {
		login("  ADMIN@test.local ", PASSWORD)
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.accessToken").isNotEmpty())
				.andExpect(jsonPath("$.tokenType").value("Bearer"))
				.andExpect(jsonPath("$.email").value("admin@test.local"))
				.andExpect(jsonPath("$.expiresAt").isString());
	}

	@Test
	void wrongPasswordAndUnknownEmailGetTheSame401() throws Exception {
		login("admin@test.local", "wrong-password")
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.detail").value("Invalid email or password"));
		login("nobody@test.local", PASSWORD)
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.detail").value("Invalid email or password"));
	}

	@Test
	void loginValidatesFields() throws Exception {
		login("not-an-email", "")
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors.email").value("Enter a valid email address"))
				.andExpect(jsonPath("$.errors.password").value("Password is required"));
	}

	@Test
	void vehicleOperationsRequireAToken() throws Exception {
		mvc.perform(get("/api/vehicles"))
				.andExpect(status().isUnauthorized())
				.andExpect(header().string(HttpHeaders.WWW_AUTHENTICATE, "Bearer"))
				.andExpect(jsonPath("$.detail").value("Please sign in to continue"));
		mvc.perform(post("/api/vehicles").contentType(MediaType.APPLICATION_JSON).content("{}"))
				.andExpect(status().isUnauthorized());
	}

	@Test
	void dashboardAndActivityRequireAToken() throws Exception {
		mvc.perform(get("/api/dashboard")).andExpect(status().isUnauthorized());
		mvc.perform(get("/api/vehicles/1/activity")).andExpect(status().isUnauthorized());
	}

	@Test
	void companyListAndSummaryRequireAToken() throws Exception {
		mvc.perform(get("/api/companies")).andExpect(status().isUnauthorized());
		mvc.perform(get("/api/vehicles/summary")).andExpect(status().isUnauthorized());
		mvc.perform(get("/api/vehicles?q=x&size=5")).andExpect(status().isUnauthorized());
	}

	@Test
	void vehicleOperationsWorkWithAValidToken() throws Exception {
		String auth = "Bearer " + token();
		mvc.perform(post("/api/vehicles").header(HttpHeaders.AUTHORIZATION, auth)
				.contentType(MediaType.APPLICATION_JSON)
				.content("""
						{"vehicleNumber":"AUTH-0001","company":"Stark Motors","type":"CAR",
						 "brand":"Toyota","model":"Premio","status":"ACTIVE"}"""))
				.andExpect(status().isCreated());
		mvc.perform(get("/api/vehicles").header(HttpHeaders.AUTHORIZATION, auth))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.items[0].vehicleNumber").value("AUTH-0001"));
	}

	@Test
	void forgedOrExpiredTokensAreRejected() throws Exception {
		mvc.perform(get("/api/vehicles").header(HttpHeaders.AUTHORIZATION, "Bearer not.a.token"))
				.andExpect(status().isUnauthorized());

		String tampered = token();
		tampered = tampered.substring(0, tampered.length() - 2) + (tampered.endsWith("AA") ? "BB" : "AA");
		mvc.perform(get("/api/vehicles").header(HttpHeaders.AUTHORIZATION, "Bearer " + tampered))
				.andExpect(status().isUnauthorized());

		Instant past = Instant.now().minus(Duration.ofMinutes(10));
		String expired = jwtEncoder.encode(JwtEncoderParameters.from(JwsHeader.with(MacAlgorithm.HS256).build(),
				JwtClaimsSet.builder().issuer(TokenService.ISSUER).subject("admin@test.local")
						.issuedAt(past).expiresAt(past.plus(Duration.ofMinutes(5))).build()))
				.getTokenValue();
		mvc.perform(get("/api/vehicles").header(HttpHeaders.AUTHORIZATION, "Bearer " + expired))
				.andExpect(status().isUnauthorized());
	}

	@Test
	void passwordIsStoredOnlyAsBcryptHash() {
		String hash = users.findByEmail("admin@test.local").orElseThrow().getPasswordHash();
		assertThat(hash).startsWith("{bcrypt}$2").doesNotContain(PASSWORD);
		assertThat(new LoginRequest("a@b.c", PASSWORD).toString()).doesNotContain(PASSWORD);
	}

	@Test
	void healthAndCorsPreflightArePublic() throws Exception {
		mvc.perform(get("/actuator/health")).andExpect(status().isOk());
		mvc.perform(options("/api/vehicles")
				.header("Origin", "http://localhost:8080")
				.header("Access-Control-Request-Method", "GET")
				.header("Access-Control-Request-Headers", "authorization"))
				.andExpect(status().isOk())
				.andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:8080"));
	}

	@Test
	void repeatedFailedLoginsAreThrottled() throws Exception {
		// Own client address, so other tests' failures don't count against this one.
		for (int i = 0; i < 5; i++) {
			mvc.perform(loginFrom("10.9.9.9", "admin@test.local", "wrong-password")).andExpect(status().isUnauthorized());
		}
		// Blocked now, even with the right password: guessing can't continue.
		mvc.perform(loginFrom("10.9.9.9", "admin@test.local", PASSWORD))
				.andExpect(status().isTooManyRequests())
				.andExpect(header().exists(HttpHeaders.RETRY_AFTER));
		// Another address is not affected, so an attacker cannot lock the real admin out.
		mvc.perform(loginFrom("10.8.8.8", "admin@test.local", PASSWORD)).andExpect(status().isOk());
	}

	private static MockHttpServletRequestBuilder loginFrom(String address, String email, String password) {
		return post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
				.content("{\"email\":\"%s\",\"password\":\"%s\"}".formatted(email, password))
				.with(request -> {
					request.setRemoteAddr(address);
					return request;
				});
	}

	@Test
	void viewerCanReadButNotChangeVehicles() throws Exception {
		users.save(AppUser.create("viewer@test.local", passwordEncoder.encode(PASSWORD), Role.VIEWER));
		String body = login("viewer@test.local", PASSWORD).andReturn().getResponse().getContentAsString();
		String auth = "Bearer " + body.replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");

		mvc.perform(get("/api/vehicles").header(HttpHeaders.AUTHORIZATION, auth)).andExpect(status().isOk());
		mvc.perform(get("/api/vehicles?q=premio&sort=brand").header(HttpHeaders.AUTHORIZATION, auth)).andExpect(status().isOk());
		mvc.perform(get("/api/vehicles/summary").header(HttpHeaders.AUTHORIZATION, auth)).andExpect(status().isOk());
		mvc.perform(get("/api/companies").header(HttpHeaders.AUTHORIZATION, auth)).andExpect(status().isOk());
		mvc.perform(post("/api/vehicles").header(HttpHeaders.AUTHORIZATION, auth)
				.contentType(MediaType.APPLICATION_JSON)
				.content("""
						{"vehicleNumber":"VIEW-0001","company":"Stark Motors","type":"CAR",
						 "brand":"Toyota","model":"Premio","status":"ACTIVE"}"""))
				.andExpect(status().isForbidden())
				.andExpect(jsonPath("$.detail").value("You do not have permission to do this"));
	}

	private static final String DRIVER_BODY = """
			{"fullName":"Rahim Uddin","phone":"+8801711123456","licenceNumber":"DK-0123456","licenceExpiry":"2028-05-01",
			 "status":"ACTIVE","address":"House 1, Road 2, Dhaka","version":0}""";

	@Test
	void driverEndpointsRequireAToken() throws Exception {
		mvc.perform(get("/api/drivers")).andExpect(status().isUnauthorized());
		mvc.perform(get("/api/drivers/1")).andExpect(status().isUnauthorized());
		mvc.perform(post("/api/drivers").contentType(MediaType.APPLICATION_JSON).content(DRIVER_BODY))
				.andExpect(status().isUnauthorized());
	}

	@Test
	void viewerSeesMaskedDriverDetailsAndCannotChangeDrivers() throws Exception {
		String admin = "Bearer " + token();
		String location = mvc.perform(post("/api/drivers").header(HttpHeaders.AUTHORIZATION, admin)
				.contentType(MediaType.APPLICATION_JSON).content(DRIVER_BODY))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		users.save(AppUser.create("viewer@test.local", passwordEncoder.encode(PASSWORD), Role.VIEWER));
		String body = login("viewer@test.local", PASSWORD).andReturn().getResponse().getContentAsString();
		String viewer = "Bearer " + body.replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");

		// The same driver: full details for an admin, masked for a viewer, on the list and on the single read.
		mvc.perform(get(location).header(HttpHeaders.AUTHORIZATION, admin))
				.andExpect(jsonPath("$.phone").value("+8801711123456")).andExpect(jsonPath("$.address").value("House 1, Road 2, Dhaka"));
		mvc.perform(get(location).header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isOk())
				.andExpect(jsonPath("$.fullName").value("Rahim Uddin"))
				.andExpect(jsonPath("$.phone").value("•••• 3456"))
				.andExpect(jsonPath("$.licenceNumber").value("•••• 3456"))
				.andExpect(jsonPath("$.address").doesNotExist())
				.andExpect(jsonPath("$.licenceStatus").value("VALID"));
		mvc.perform(get("/api/drivers").header(HttpHeaders.AUTHORIZATION, viewer))
				.andExpect(jsonPath("$.items[0].phone").value("•••• 3456"))
				.andExpect(jsonPath("$.items[0].address").doesNotExist());
		// Masking must not be undone by searching: a viewer's search covers names only, so hidden licence numbers
		// cannot be found by guessing. An admin's search does cover them.
		mvc.perform(get("/api/drivers?q=DK-0123456").header(HttpHeaders.AUTHORIZATION, viewer))
				.andExpect(jsonPath("$.totalItems").value(0));
		mvc.perform(get("/api/drivers?q=DK-0123456").header(HttpHeaders.AUTHORIZATION, admin))
				.andExpect(jsonPath("$.totalItems").value(1));
		mvc.perform(get("/api/drivers?q=rahim").header(HttpHeaders.AUTHORIZATION, viewer))
				.andExpect(jsonPath("$.totalItems").value(1));
		mvc.perform(post("/api/drivers").header(HttpHeaders.AUTHORIZATION, viewer).contentType(MediaType.APPLICATION_JSON)
				.content(DRIVER_BODY)).andExpect(status().isForbidden());
		mvc.perform(put(location).header(HttpHeaders.AUTHORIZATION, viewer).contentType(MediaType.APPLICATION_JSON)
				.content(DRIVER_BODY)).andExpect(status().isForbidden());
		mvc.perform(delete(location).header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isForbidden());
	}

	@Test
	void assignmentEndpointsRequireAToken() throws Exception {
		mvc.perform(put("/api/vehicles/1/driver").contentType(MediaType.APPLICATION_JSON).content("{\"driverId\":1,\"vehicleVersion\":0}"))
				.andExpect(status().isUnauthorized());
		mvc.perform(delete("/api/vehicles/1/driver").param("vehicleVersion", "0")).andExpect(status().isUnauthorized());
		mvc.perform(get("/api/vehicles/1/assignments")).andExpect(status().isUnauthorized());
		mvc.perform(get("/api/drivers/1/assignments")).andExpect(status().isUnauthorized());
	}

	@Test
	void viewerCanReadAssignmentHistoryButCannotAssignOrUnassign() throws Exception {
		String admin = "Bearer " + token();
		String vehicle = mvc.perform(post("/api/vehicles").header(HttpHeaders.AUTHORIZATION, admin).contentType(MediaType.APPLICATION_JSON)
				.content("""
						{"vehicleNumber":"VIEW-0002","company":"Stark Motors","type":"CAR","brand":"Toyota","model":"Premio","status":"ACTIVE"}"""))
				.andReturn().getResponse().getHeader("Location");
		String driver = mvc.perform(post("/api/drivers").header(HttpHeaders.AUTHORIZATION, admin)
				.contentType(MediaType.APPLICATION_JSON).content(DRIVER_BODY)).andReturn().getResponse().getHeader("Location");
		users.save(AppUser.create("viewer@test.local", passwordEncoder.encode(PASSWORD), Role.VIEWER));
		String body = login("viewer@test.local", PASSWORD).andReturn().getResponse().getContentAsString();
		String viewer = "Bearer " + body.replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");
		String driverId = driver.substring(driver.lastIndexOf('/') + 1);

		mvc.perform(put(vehicle + "/driver").header(HttpHeaders.AUTHORIZATION, viewer).contentType(MediaType.APPLICATION_JSON)
				.content("{\"driverId\":" + driverId + ",\"vehicleVersion\":0}")).andExpect(status().isForbidden());
		mvc.perform(delete(vehicle + "/driver").header(HttpHeaders.AUTHORIZATION, viewer).param("vehicleVersion", "0"))
				.andExpect(status().isForbidden());
		mvc.perform(get(vehicle + "/assignments").header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isOk());
		mvc.perform(get(driver + "/assignments").header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isOk());
		// Nothing a viewer tried changed anything.
		mvc.perform(get(vehicle).header(HttpHeaders.AUTHORIZATION, admin)).andExpect(jsonPath("$.driver").doesNotExist());
	}

	private static final String MAINTENANCE_BODY = """
			{"serviceDate":"2026-01-01","type":"REPAIR","cost":100,"vendor":"Dhaka Motors","version":0}""";

	@Test
	void maintenanceEndpointsRequireAToken() throws Exception {
		mvc.perform(get("/api/vehicles/1/maintenance")).andExpect(status().isUnauthorized());
		mvc.perform(post("/api/vehicles/1/maintenance").contentType(MediaType.APPLICATION_JSON).content(MAINTENANCE_BODY))
				.andExpect(status().isUnauthorized());
		mvc.perform(put("/api/vehicles/1/maintenance/1").contentType(MediaType.APPLICATION_JSON).content(MAINTENANCE_BODY))
				.andExpect(status().isUnauthorized());
		mvc.perform(delete("/api/vehicles/1/maintenance/1")).andExpect(status().isUnauthorized());
	}

	@Test
	void viewerCanReadMaintenanceButCannotChangeIt() throws Exception {
		String admin = "Bearer " + token();
		String vehicle = mvc.perform(post("/api/vehicles").header(HttpHeaders.AUTHORIZATION, admin).contentType(MediaType.APPLICATION_JSON)
				.content("""
						{"vehicleNumber":"VIEW-0003","company":"Stark Motors","type":"CAR","brand":"Toyota","model":"Premio","status":"ACTIVE"}"""))
				.andReturn().getResponse().getHeader("Location");
		String record = mvc.perform(post(vehicle + "/maintenance").header(HttpHeaders.AUTHORIZATION, admin)
				.contentType(MediaType.APPLICATION_JSON).content(MAINTENANCE_BODY))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		users.save(AppUser.create("viewer@test.local", passwordEncoder.encode(PASSWORD), Role.VIEWER));
		String body = login("viewer@test.local", PASSWORD).andReturn().getResponse().getContentAsString();
		String viewer = "Bearer " + body.replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");

		mvc.perform(post(vehicle + "/maintenance").header(HttpHeaders.AUTHORIZATION, viewer).contentType(MediaType.APPLICATION_JSON)
				.content(MAINTENANCE_BODY)).andExpect(status().isForbidden());
		mvc.perform(put(record).header(HttpHeaders.AUTHORIZATION, viewer).contentType(MediaType.APPLICATION_JSON)
				.content(MAINTENANCE_BODY)).andExpect(status().isForbidden());
		mvc.perform(delete(record).header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isForbidden());
		// Reading is allowed, and nothing the viewer tried changed anything.
		mvc.perform(get(vehicle + "/maintenance").header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isOk())
				.andExpect(jsonPath("$.records.totalItems").value(1))
				.andExpect(jsonPath("$.totalCost").value(100.0));
	}

	private static MockMultipartFile scan() {
		return new MockMultipartFile("file", "scan.pdf", "application/pdf", "%PDF-1.7".getBytes());
	}

	private String createVehicleAs(String admin, String number) throws Exception {
		return mvc.perform(post("/api/vehicles").header(HttpHeaders.AUTHORIZATION, admin).contentType(MediaType.APPLICATION_JSON)
				.content("""
						{"vehicleNumber":"%s","company":"Stark Motors","type":"CAR","brand":"Toyota","model":"Premio","status":"ACTIVE"}"""
						.formatted(number)))
				.andReturn().getResponse().getHeader("Location");
	}

	@Test
	void documentEndpointsRequireAToken() throws Exception {
		mvc.perform(get("/api/vehicles/1/documents")).andExpect(status().isUnauthorized());
		mvc.perform(multipart("/api/vehicles/1/documents").file(scan()).param("type", "OTHER"))
				.andExpect(status().isUnauthorized());
		mvc.perform(get("/api/vehicles/1/documents/1/file")).andExpect(status().isUnauthorized());
		mvc.perform(delete("/api/vehicles/1/documents/1")).andExpect(status().isUnauthorized());
	}

	@Test
	void viewerCanListAndDownloadDocumentsButNotChangeThem() throws Exception {
		String admin = "Bearer " + token();
		String vehicle = createVehicleAs(admin, "VIEW-0004");
		String document = mvc.perform(multipart(vehicle + "/documents").file(scan()).param("type", "OTHER")
				.header(HttpHeaders.AUTHORIZATION, admin))
				.andExpect(status().isCreated()).andReturn().getResponse().getHeader("Location");
		users.save(AppUser.create("viewer@test.local", passwordEncoder.encode(PASSWORD), Role.VIEWER));
		String body = login("viewer@test.local", PASSWORD).andReturn().getResponse().getContentAsString();
		String viewer = "Bearer " + body.replaceAll(".*\"accessToken\":\"([^\"]+)\".*", "$1");

		mvc.perform(multipart(vehicle + "/documents").file(scan()).param("type", "OTHER")
				.header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isForbidden());
		mvc.perform(delete(document).header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isForbidden());
		mvc.perform(get(vehicle + "/documents").header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isOk())
				.andExpect(jsonPath("$.length()").value(1));
		mvc.perform(get(document + "/file").header(HttpHeaders.AUTHORIZATION, viewer)).andExpect(status().isOk());
	}

	@Test
	void downloadCarriesNosniffAndNoStore() throws Exception {
		String admin = "Bearer " + token();
		String document = mvc.perform(multipart(createVehicleAs(admin, "AUTH-0002") + "/documents").file(scan())
				.param("type", "OTHER").header(HttpHeaders.AUTHORIZATION, admin))
				.andReturn().getResponse().getHeader("Location");
		mvc.perform(get(document + "/file").header(HttpHeaders.AUTHORIZATION, admin))
				.andExpect(status().isOk())
				.andExpect(header().string("X-Content-Type-Options", "nosniff"))
				.andExpect(header().string("Cache-Control", org.hamcrest.Matchers.containsString("no-store")))
				.andExpect(header().string("Content-Disposition", org.hamcrest.Matchers.startsWith("attachment")));
	}

	@Test
	void responsesCarrySecurityHeaders() throws Exception {
		mvc.perform(get("/api/vehicles").header(HttpHeaders.AUTHORIZATION, "Bearer " + token()).secure(true))
				.andExpect(status().isOk())
				.andExpect(header().string("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'"))
				.andExpect(header().exists("Strict-Transport-Security"))
				.andExpect(header().string("X-Content-Type-Options", "nosniff"))
				.andExpect(header().string("Referrer-Policy", "no-referrer"));
	}
}

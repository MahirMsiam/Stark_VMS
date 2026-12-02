package com.starkgroup.vms.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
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

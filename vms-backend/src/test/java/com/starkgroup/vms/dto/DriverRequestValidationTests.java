package com.starkgroup.vms.dto;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.LocalDate;
import java.util.Map;
import java.util.stream.Collectors;

import org.junit.jupiter.api.Test;

import com.starkgroup.vms.entity.DriverStatus;

import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;

class DriverRequestValidationTests {

	private final Validator validator = Validation.buildDefaultValidatorFactory().getValidator();

	private Map<String, String> errors(DriverRequest request) {
		return validator.validate(request).stream().collect(Collectors.toMap(
				v -> v.getPropertyPath().toString(), ConstraintViolation::getMessage, (a, b) -> a));
	}

	private static DriverRequest request(String name, String phone, String licence, LocalDate expiry) {
		return new DriverRequest(name, phone, licence, expiry, DriverStatus.ACTIVE, null, null);
	}

	@Test
	void aValidRequestHasNoErrors() {
		assertThat(errors(request("Rahim Uddin", "+8801711123456", "DK-0123456", LocalDate.parse("2028-05-01")))).isEmpty();
	}

	@Test
	void phoneAndLicenceAreNormalizedBeforeValidation() {
		DriverRequest r = request("  Rahim   Uddin ", " +880 1711-123456 ", " dk 0123/45 ", LocalDate.parse("2028-05-01"));
		assertThat(r.fullName()).isEqualTo("Rahim Uddin");
		assertThat(r.phone()).isEqualTo("+8801711123456");
		assertThat(r.licenceNumber()).isEqualTo("DK0123/45");
		assertThat(errors(r)).isEmpty();
	}

	@Test
	void everyBadFieldGetsAClearMessage() {
		Map<String, String> errors = errors(request("R", "12ab", "x", null));
		assertThat(errors).containsKeys("fullName", "phone", "licenceNumber", "licenceExpiry");
		assertThat(errors.get("licenceExpiry")).isEqualTo("Licence expiry date is required");
		assertThat(errors.get("phone")).isEqualTo("Phone must be 7-15 digits, optionally starting with +");
	}

	@Test
	void expiryYearMustBeReasonable() {
		// A year the database cannot store would otherwise surface as a server error.
		assertThat(errors(request("Rahim Uddin", "01711123456", "DK-0123456", LocalDate.parse("1999-12-31"))))
				.containsEntry("licenceExpiry", "Licence expiry year must be between 2000 and 2100");
		assertThat(errors(request("Rahim Uddin", "01711123456", "DK-0123456", LocalDate.parse("2101-01-01"))))
				.containsKey("licenceExpiry");
	}

	@Test
	void addressIsOptionalButLimited() {
		DriverRequest tooLong = new DriverRequest("Rahim Uddin", "01711123456", "DK-0123456", LocalDate.parse("2028-05-01"),
				DriverStatus.ACTIVE, "x".repeat(201), null);
		assertThat(errors(tooLong)).containsKey("address");
	}
}

package com.starkgroup.vms.dto;

import java.time.LocalDate;
import java.util.Locale;

import com.starkgroup.vms.entity.DriverStatus;
import com.starkgroup.vms.validation.YearBetween;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Body for creating or updating a driver. Limits match the database columns and the Flutter form. */
public record DriverRequest(
		@NotBlank(message = "Full name is required")
		@Size(min = 2, max = 100, message = "Full name must be 2-100 characters")
		String fullName,

		@NotBlank(message = "Phone is required")
		@Pattern(regexp = "^\\+?[0-9]{7,15}$", message = "Phone must be 7-15 digits, optionally starting with +")
		String phone,

		@NotBlank(message = "Licence number is required")
		@Pattern(regexp = "^[A-Z0-9/-]{5,30}$", message = "Licence number must be 5-30 letters, digits, / or -")
		String licenceNumber,

		@NotNull(message = "Licence expiry date is required")
		@YearBetween(min = 2000, max = 2100, message = "Licence expiry year must be between 2000 and 2100")
		LocalDate licenceExpiry,

		@NotNull(message = "Status is required")
		DriverStatus status,

		@Size(max = 200, message = "Address must be 200 characters or fewer")
		String address,

		/** The version the client last read. Required when updating (checked by DriverService), ignored when creating. */
		Long version) {

	/** Normalizes before validation, so the rules check exactly what is stored and the same person is not stored twice. */
	public DriverRequest {
		fullName = fullName == null ? null : fullName.trim().replaceAll("\\s+", " ");
		phone = phone == null ? null : phone.trim().replaceAll("[\\s-]", "");
		licenceNumber = licenceNumber == null ? null : licenceNumber.replaceAll("\\s+", "").toUpperCase(Locale.ROOT);
		address = address == null || address.isBlank() ? null : address.trim();
	}
}

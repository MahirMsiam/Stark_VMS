package com.starkgroup.vms.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

import com.starkgroup.vms.entity.MaintenanceType;
import com.starkgroup.vms.validation.YearBetween;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/**
 * Body for adding or editing a maintenance record. Limits match the database columns and the Flutter form. The rules
 * that need "today" or compare two dates are in MaintenanceService.
 */
public record MaintenanceRequest(
		@NotNull(message = "Service date is required")
		@YearBetween(min = 2000, max = 2100, message = "Service date year must be between 2000 and 2100")
		LocalDate serviceDate,

		@NotNull(message = "Maintenance type is required")
		MaintenanceType type,

		@NotNull(message = "Cost is required")
		@DecimalMin(value = "0", message = "Cost cannot be negative")
		@Digits(integer = 10, fraction = 2, message = "Cost can have at most 10 digits and 2 decimals")
		BigDecimal cost,

		@NotBlank(message = "Workshop or vendor is required")
		@Size(max = 100, message = "Workshop or vendor must be 100 characters or fewer")
		String vendor,

		@Size(max = 1000, message = "Notes must be 1000 characters or fewer")
		String notes,

		@YearBetween(min = 2000, max = 2100, message = "Next service year must be between 2000 and 2100")
		LocalDate nextServiceDue,

		/** The version the client last read. Required when editing (checked by MaintenanceService), ignored when adding. */
		Long version) {

	/** Normalizes before validation, so the rules check exactly what is stored. */
	public MaintenanceRequest {
		vendor = vendor == null ? null : vendor.trim();
		notes = notes == null || notes.isBlank() ? null : notes.trim();
	}
}

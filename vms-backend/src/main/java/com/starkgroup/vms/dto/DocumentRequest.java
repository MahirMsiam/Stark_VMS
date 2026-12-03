package com.starkgroup.vms.dto;

import java.time.LocalDate;

import org.springframework.format.annotation.DateTimeFormat;

import com.starkgroup.vms.entity.DocumentType;
import com.starkgroup.vms.validation.YearBetween;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/**
 * The form fields sent with an uploaded document (multipart). Every field but the type is optional. The rules that
 * need "today" or compare the two dates are in DocumentService.
 */
public record DocumentRequest(
		@NotNull(message = "Document type is required")
		DocumentType type,

		@Size(max = 50, message = "Document number must be 50 characters or fewer")
		String documentNumber,

		@DateTimeFormat(iso = DateTimeFormat.ISO.DATE)
		@YearBetween(min = 1980, max = 2100, message = "Issue date year must be between 1980 and 2100")
		LocalDate issueDate,

		@DateTimeFormat(iso = DateTimeFormat.ISO.DATE)
		@YearBetween(min = 2000, max = 2100, message = "Expiry date year must be between 2000 and 2100")
		LocalDate expiryDate) {

	/** Normalizes before validation, so the rules check exactly what is stored. */
	public DocumentRequest {
		documentNumber = documentNumber == null || documentNumber.isBlank() ? null : documentNumber.trim();
	}
}

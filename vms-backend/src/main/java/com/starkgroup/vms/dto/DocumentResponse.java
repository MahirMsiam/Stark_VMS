package com.starkgroup.vms.dto;

import java.time.Instant;
import java.time.LocalDate;

import com.starkgroup.vms.entity.DocumentType;
import com.starkgroup.vms.entity.VehicleDocument;
import com.starkgroup.vms.service.ExpiryStatus;

/**
 * One document in a vehicle's list. Never carries the file itself. status is null when there is no expiry date or the
 * document was replaced by a renewal (replaced = true).
 */
public record DocumentResponse(
		Long id,
		DocumentType type,
		String documentNumber,
		LocalDate issueDate,
		LocalDate expiryDate,
		ExpiryStatus status,
		boolean replaced,
		String fileName,
		int sizeBytes,
		Instant uploadedAt) {

	public static DocumentResponse from(VehicleDocument d, ExpiryStatus status, boolean replaced) {
		return new DocumentResponse(d.getId(), d.getType(), d.getDocumentNumber(), d.getIssueDate(), d.getExpiryDate(),
				status, replaced, d.getFileName(), d.getSizeBytes(), d.getUploadedAt());
	}
}

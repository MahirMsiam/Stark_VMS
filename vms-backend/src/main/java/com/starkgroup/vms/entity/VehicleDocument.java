package com.starkgroup.vms.entity;

import java.time.Instant;
import java.time.LocalDate;
import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/**
 * What is known about one document of a vehicle (table "vehicle_documents", see V11). Never edited: a wrong one is
 * deleted and uploaded again. The file's bytes are in {@link DocumentFile}.
 */
@Entity
@Table(name = "vehicle_documents")
public class VehicleDocument {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "vehicle_id", nullable = false, updatable = false)
	private Vehicle vehicle;

	@Enumerated(EnumType.STRING)
	@JdbcTypeCode(SqlTypes.VARCHAR)
	@Column(nullable = false, length = 20)
	private DocumentType type;

	@Column(name = "document_number", length = 50)
	private String documentNumber;

	@Column(name = "issue_date")
	private LocalDate issueDate;

	@Column(name = "expiry_date")
	private LocalDate expiryDate;

	@Column(name = "file_name", nullable = false, length = 100)
	private String fileName;

	@Column(name = "content_type", nullable = false, length = 20)
	private String contentType;

	@Column(name = "size_bytes", nullable = false)
	private int sizeBytes;

	@Column(name = "uploaded_at", nullable = false)
	private Instant uploadedAt;

	/** For JPA only. */
	protected VehicleDocument() {
	}

	public static VehicleDocument create(Vehicle vehicle, DocumentType type, String documentNumber, LocalDate issueDate,
			LocalDate expiryDate, String fileName, String contentType, int sizeBytes, Instant uploadedAt) {
		VehicleDocument document = new VehicleDocument();
		document.vehicle = Objects.requireNonNull(vehicle, "vehicle");
		document.type = Objects.requireNonNull(type, "type");
		document.documentNumber = documentNumber;
		document.issueDate = issueDate;
		document.expiryDate = expiryDate;
		document.fileName = Objects.requireNonNull(fileName, "fileName");
		document.contentType = Objects.requireNonNull(contentType, "contentType");
		document.sizeBytes = sizeBytes;
		document.uploadedAt = Objects.requireNonNull(uploadedAt, "uploadedAt");
		return document;
	}

	public Long getId() { return id; }
	public Vehicle getVehicle() { return vehicle; }
	public DocumentType getType() { return type; }
	public String getDocumentNumber() { return documentNumber; }
	public LocalDate getIssueDate() { return issueDate; }
	public LocalDate getExpiryDate() { return expiryDate; }
	public String getFileName() { return fileName; }
	public String getContentType() { return contentType; }
	public int getSizeBytes() { return sizeBytes; }
	public Instant getUploadedAt() { return uploadedAt; }
}

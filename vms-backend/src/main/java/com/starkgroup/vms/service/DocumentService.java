package com.starkgroup.vms.service;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.time.Clock;
import java.time.Instant;
import java.util.Comparator;
import java.util.List;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.util.unit.DataSize;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import com.starkgroup.vms.config.CurrentUser;
import com.starkgroup.vms.dto.DocumentRequest;
import com.starkgroup.vms.dto.DocumentResponse;
import com.starkgroup.vms.entity.DocumentFile;
import com.starkgroup.vms.entity.DocumentType;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleDocument;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.exception.InvalidFieldException;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.repository.DocumentFileRepository;
import com.starkgroup.vms.repository.DocumentRepository;
import com.starkgroup.vms.repository.VehicleRepository;
import com.starkgroup.vms.validation.UploadedFile;

/** Documents of a vehicle: metadata in one table, the file in another, always written and removed together. */
@Service
@Transactional
public class DocumentService {

	/** By type, then the latest expiry first (undated last), then the latest upload first. */
	private static final Comparator<VehicleDocument> ORDER = Comparator.comparing(VehicleDocument::getType)
			.thenComparing(VehicleDocument::getExpiryDate, Comparator.nullsLast(Comparator.reverseOrder()))
			.thenComparing(VehicleDocument::getId, Comparator.reverseOrder());

	private final DocumentRepository documents;
	private final DocumentFileRepository files;
	private final VehicleRepository vehicles;
	private final ExpiryRules expiry;
	private final Clock clock;
	private final AuditLog audit;
	private final UploadThrottle throttle;
	private final int maxPerVehicle;
	private final long maxTotalBytes;

	public DocumentService(DocumentRepository documents, DocumentFileRepository files, VehicleRepository vehicles,
			ExpiryRules expiry, Clock clock, AuditLog audit, UploadThrottle throttle,
			@Value("${app.documents.max-per-vehicle}") int maxPerVehicle,
			@Value("${app.documents.max-total}") DataSize maxTotal) {
		this.throttle = throttle;
		this.maxPerVehicle = maxPerVehicle;
		this.maxTotalBytes = maxTotal.toBytes();
		this.documents = documents;
		this.files = files;
		this.vehicles = vehicles;
		this.expiry = expiry;
		this.clock = clock;
		this.audit = audit;
	}

	@Transactional(readOnly = true)
	public List<DocumentResponse> list(Long vehicleId) {
		getVehicle(vehicleId);
		List<VehicleDocument> all = documents.findByVehicleId(vehicleId);
		return all.stream().sorted(ORDER).map(d -> {
			boolean replaced = all.stream().anyMatch(other -> replaces(other, d));
			return DocumentResponse.from(d, replaced || d.getExpiryDate() == null ? null : expiry.statusOf(d.getExpiryDate()),
					replaced);
		}).toList();
	}

	public DocumentResponse add(Long vehicleId, DocumentRequest request, MultipartFile file) {
		throttle.check(CurrentUser.name());
		Vehicle vehicle = getVehicle(vehicleId);
		if (file == null || file.isEmpty()) {
			throw new InvalidFieldException("file", "Choose a file to upload");
		}
		UploadedFile checked = UploadedFile.checked(file.getOriginalFilename(), file.getContentType(), bytesOf(file));
		checkDates(request);
		checkLimits(vehicleId, checked.content().length);
		VehicleDocument saved = documents.saveAndFlush(VehicleDocument.create(vehicle, request.type(),
				request.documentNumber(), request.issueDate(), request.expiryDate(), checked.fileName(),
				checked.contentType(), checked.content().length, Instant.now(clock)));
		files.save(new DocumentFile(saved.getId(), checked.content()));
		audit.record("CREATE", "document", saved.getId(), vehicleId);
		return DocumentResponse.from(saved,
				saved.getExpiryDate() == null ? null : expiry.statusOf(saved.getExpiryDate()), false);
	}

	// Not read-only: the DOWNLOAD audit event is inserted in this transaction (a read-only one rejects or drops it).
	public UploadedFile download(Long vehicleId, Long documentId) {
		VehicleDocument document = getDocument(vehicleId, documentId);
		DocumentFile file = files.findById(documentId).orElseThrow(() -> notFound(documentId));
		audit.record("DOWNLOAD", "document", documentId, vehicleId);
		return new UploadedFile(document.getFileName(), document.getContentType(), file.getContent());
	}

	public void delete(Long vehicleId, Long documentId) {
		VehicleDocument document = getDocument(vehicleId, documentId);
		files.deleteFile(documentId);
		documents.delete(document);
		audit.record("DELETE", "document", documentId, vehicleId);
	}

	// ---------- helpers ----------

	/**
	 * A renewal: a later document of the same type (not Other) with a later expiry, or the same expiry uploaded later.
	 * Documents without an expiry date neither replace nor are replaced.
	 */
	private static boolean replaces(VehicleDocument newer, VehicleDocument older) {
		if (newer == older || older.getType() == DocumentType.OTHER || newer.getType() != older.getType()
				|| newer.getExpiryDate() == null || older.getExpiryDate() == null) {
			return false;
		}
		int byDate = newer.getExpiryDate().compareTo(older.getExpiryDate());
		return byDate > 0 || (byDate == 0 && newer.getId() > older.getId());
	}

	/**
	 * Checked before writing. shortcut: two uploads at the same moment can each pass and overshoot a limit by one file;
	 * lock or re-check after insert if the limits ever need to be exact.
	 */
	private void checkLimits(Long vehicleId, int size) {
		if (documents.countByVehicleId(vehicleId) >= maxPerVehicle) {
			throw new ConflictException("TOO_MANY_DOCUMENTS",
					"This vehicle already has " + maxPerVehicle + " documents. Delete old ones to add more.");
		}
		if (documents.totalSizeBytes() + size > maxTotalBytes) {
			throw new ConflictException("STORAGE_FULL",
					"Document storage is full. Delete documents that are no longer needed, then try again.");
		}
	}

	private void checkDates(DocumentRequest request) {
		if (request.issueDate() != null && request.issueDate().isAfter(expiry.today())) {
			throw new InvalidFieldException("issueDate", "Issue date cannot be in the future");
		}
		if (request.issueDate() != null && request.expiryDate() != null
				&& !request.expiryDate().isAfter(request.issueDate())) {
			throw new InvalidFieldException("expiryDate", "Expiry date must be after the issue date");
		}
	}

	private static byte[] bytesOf(MultipartFile file) {
		try {
			return file.getBytes();
		} catch (IOException ex) {
			throw new UncheckedIOException(ex);
		}
	}

	private Vehicle getVehicle(Long id) {
		return vehicles.findById(id).orElseThrow(() -> new ResourceNotFoundException("Vehicle " + id + " not found"));
	}

	private VehicleDocument getDocument(Long vehicleId, Long documentId) {
		return documents.findByIdAndVehicleId(documentId, vehicleId).orElseThrow(() -> notFound(documentId));
	}

	private static ResourceNotFoundException notFound(Long documentId) {
		return new ResourceNotFoundException("Document " + documentId + " not found");
	}
}

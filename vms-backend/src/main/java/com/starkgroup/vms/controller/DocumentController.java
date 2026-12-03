package com.starkgroup.vms.controller;

import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.List;

import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import com.starkgroup.vms.dto.DocumentRequest;
import com.starkgroup.vms.dto.DocumentResponse;
import com.starkgroup.vms.service.DocumentService;
import com.starkgroup.vms.validation.UploadedFile;

import jakarta.validation.Valid;

/** Documents of one vehicle. Listing and downloading: any signed-in user; uploading and deleting: ADMIN. See API.md. */
@RestController
@RequestMapping("/api/vehicles/{vehicleId}/documents")
public class DocumentController {

	private final DocumentService service;

	public DocumentController(DocumentService service) {
		this.service = service;
	}

	@GetMapping
	public List<DocumentResponse> list(@PathVariable Long vehicleId) {
		return service.list(vehicleId);
	}

	@PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	@PreAuthorize("hasRole('ADMIN')")
	public ResponseEntity<DocumentResponse> add(@PathVariable Long vehicleId, @Valid DocumentRequest request,
			@RequestPart(name = "file", required = false) MultipartFile file) {
		DocumentResponse created = service.add(vehicleId, request, file);
		return ResponseEntity.created(URI.create("/api/vehicles/" + vehicleId + "/documents/" + created.id()))
				.body(created);
	}

	/** Always a download, never shown inline: the browser must not render a stored file as a page. */
	@GetMapping("/{documentId}/file")
	public ResponseEntity<byte[]> download(@PathVariable Long vehicleId, @PathVariable Long documentId) {
		UploadedFile file = service.download(vehicleId, documentId);
		return ResponseEntity.ok()
				.contentType(MediaType.parseMediaType(file.contentType()))
				.header("Content-Disposition",
						ContentDisposition.attachment().filename(file.fileName(), StandardCharsets.UTF_8).build().toString())
				.cacheControl(CacheControl.noStore())
				.body(file.content());
	}

	@DeleteMapping("/{documentId}")
	@PreAuthorize("hasRole('ADMIN')")
	public ResponseEntity<Void> delete(@PathVariable Long vehicleId, @PathVariable Long documentId) {
		service.delete(vehicleId, documentId);
		return ResponseEntity.noContent().build();
	}
}

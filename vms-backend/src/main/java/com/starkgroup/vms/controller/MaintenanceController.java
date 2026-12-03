package com.starkgroup.vms.controller;

import java.net.URI;

import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.starkgroup.vms.dto.MaintenanceHistoryResponse;
import com.starkgroup.vms.dto.MaintenanceRequest;
import com.starkgroup.vms.dto.MaintenanceResponse;
import com.starkgroup.vms.dto.PageParams;
import com.starkgroup.vms.service.MaintenanceService;

import jakarta.validation.Valid;

/** Maintenance of one vehicle. Reading: any signed-in user; changing: ADMIN only. See API.md. */
@RestController
@RequestMapping("/api/vehicles/{vehicleId}/maintenance")
public class MaintenanceController {

	private final MaintenanceService service;

	public MaintenanceController(MaintenanceService service) {
		this.service = service;
	}

	@GetMapping
	public MaintenanceHistoryResponse history(@PathVariable Long vehicleId, @Valid PageParams params) {
		return service.history(vehicleId, params);
	}

	@PostMapping
	@PreAuthorize("hasRole('ADMIN')")
	public ResponseEntity<MaintenanceResponse> add(@PathVariable Long vehicleId,
			@Valid @RequestBody MaintenanceRequest request) {
		MaintenanceResponse created = service.add(vehicleId, request);
		return ResponseEntity.created(URI.create("/api/vehicles/" + vehicleId + "/maintenance/" + created.id()))
				.body(created);
	}

	@PutMapping("/{recordId}")
	@PreAuthorize("hasRole('ADMIN')")
	public MaintenanceResponse update(@PathVariable Long vehicleId, @PathVariable Long recordId,
			@Valid @RequestBody MaintenanceRequest request) {
		return service.update(vehicleId, recordId, request);
	}

	@DeleteMapping("/{recordId}")
	@PreAuthorize("hasRole('ADMIN')")
	public ResponseEntity<Void> delete(@PathVariable Long vehicleId, @PathVariable Long recordId) {
		service.delete(vehicleId, recordId);
		return ResponseEntity.noContent().build();
	}
}

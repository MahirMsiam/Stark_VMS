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

import com.starkgroup.vms.config.CurrentUser;
import com.starkgroup.vms.dto.DriverRequest;
import com.starkgroup.vms.dto.DriverResponse;
import com.starkgroup.vms.dto.DriverSearch;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.service.DriverService;

import jakarta.validation.Valid;

/**
 * Driver REST API. Reading: any signed-in user, but only an admin gets phone, licence number and address in full.
 * Changing: ADMIN only. HTTP only: validation via @Valid, rules live in DriverService. See API.md.
 */
@RestController
@RequestMapping("/api/drivers")
public class DriverController {

	private final DriverService service;

	public DriverController(DriverService service) {
		this.service = service;
	}

	@GetMapping
	public PageResponse<DriverResponse> list(@Valid DriverSearch search) {
		return service.search(search, CurrentUser.isAdmin());
	}

	@GetMapping("/{id}")
	public DriverResponse get(@PathVariable Long id) {
		return service.findById(id, CurrentUser.isAdmin());
	}

	@PostMapping
	@PreAuthorize("hasRole('ADMIN')")
	public ResponseEntity<DriverResponse> create(@Valid @RequestBody DriverRequest request) {
		DriverResponse created = service.create(request);
		return ResponseEntity.created(URI.create("/api/drivers/" + created.id())).body(created);
	}

	@PutMapping("/{id}")
	@PreAuthorize("hasRole('ADMIN')")
	public DriverResponse update(@PathVariable Long id, @Valid @RequestBody DriverRequest request) {
		return service.update(id, request);
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasRole('ADMIN')")
	public ResponseEntity<Void> delete(@PathVariable Long id) {
		service.delete(id);
		return ResponseEntity.noContent().build();
	}
}

package com.starkgroup.vms.controller;

import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import com.starkgroup.vms.dto.AssignDriverRequest;
import com.starkgroup.vms.dto.AssignmentResponse;
import com.starkgroup.vms.dto.PageParams;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.dto.VehicleResponse;
import com.starkgroup.vms.service.AssignmentService;

import jakarta.validation.Valid;

/** Driver-to-vehicle assignment. Reading the history: any signed-in user; assigning and unassigning: ADMIN only. See API.md. */
@RestController
public class AssignmentController {

	private final AssignmentService service;

	public AssignmentController(AssignmentService service) {
		this.service = service;
	}

	@PutMapping("/api/vehicles/{id}/driver")
	@PreAuthorize("hasRole('ADMIN')")
	public VehicleResponse assign(@PathVariable Long id, @Valid @RequestBody AssignDriverRequest request) {
		return service.assign(id, request);
	}

	@DeleteMapping("/api/vehicles/{id}/driver")
	@PreAuthorize("hasRole('ADMIN')")
	public VehicleResponse unassign(@PathVariable Long id, @RequestParam(required = false) Long vehicleVersion) {
		return service.unassign(id, vehicleVersion);
	}

	@GetMapping("/api/vehicles/{id}/assignments")
	public PageResponse<AssignmentResponse> vehicleHistory(@PathVariable Long id, @Valid PageParams params) {
		return service.historyOfVehicle(id, params);
	}

	@GetMapping("/api/drivers/{id}/assignments")
	public PageResponse<AssignmentResponse> driverHistory(@PathVariable Long id, @Valid PageParams params) {
		return service.historyOfDriver(id, params);
	}
}

package com.starkgroup.vms.controller;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

import com.starkgroup.vms.dto.ActivityEvent;
import com.starkgroup.vms.dto.PageParams;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.service.ActivityService;

import jakarta.validation.Valid;

/** A vehicle's stored activity, newest first. Any signed-in user; read only (events are never changed). See API.md. */
@RestController
public class ActivityController {

	private final ActivityService service;

	public ActivityController(ActivityService service) {
		this.service = service;
	}

	@GetMapping("/api/vehicles/{id}/activity")
	public PageResponse<ActivityEvent> vehicleActivity(@PathVariable Long id, @Valid PageParams params) {
		return service.forVehicle(id, params);
	}
}

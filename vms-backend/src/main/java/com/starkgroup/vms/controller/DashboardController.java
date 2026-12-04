package com.starkgroup.vms.controller;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import com.starkgroup.vms.dto.DashboardResponse;
import com.starkgroup.vms.service.DashboardService;

/** The fleet at a glance. Any signed-in user; admins also see who made each recent change. See API.md. */
@RestController
public class DashboardController {

	private final DashboardService service;

	public DashboardController(DashboardService service) {
		this.service = service;
	}

	@GetMapping("/api/dashboard")
	public DashboardResponse dashboard() {
		return service.load();
	}
}

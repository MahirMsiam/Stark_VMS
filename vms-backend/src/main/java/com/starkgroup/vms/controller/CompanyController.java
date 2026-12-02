package com.starkgroup.vms.controller;

import java.util.List;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.starkgroup.vms.service.CompanyService;

/** The companies a vehicle can belong to. Any signed-in user may read them. See API.md. */
@RestController
@RequestMapping("/api/companies")
public class CompanyController {

	private final CompanyService service;

	public CompanyController(CompanyService service) {
		this.service = service;
	}

	@GetMapping
	public List<String> list() {
		return service.findAllNames();
	}
}

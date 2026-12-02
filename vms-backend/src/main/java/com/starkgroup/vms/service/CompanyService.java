package com.starkgroup.vms.service;

import java.util.List;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.repository.CompanyRepository;

/** Read access to the company list. Vehicle validation against it lives in VehicleService. */
@Service
@Transactional(readOnly = true)
public class CompanyService {

	private final CompanyRepository repository;

	public CompanyService(CompanyRepository repository) {
		this.repository = repository;
	}

	public List<String> findAllNames() {
		return repository.findAllNames();
	}
}

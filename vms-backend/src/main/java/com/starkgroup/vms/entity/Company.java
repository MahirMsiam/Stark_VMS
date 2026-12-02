package com.starkgroup.vms.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** A group company a vehicle can belong to (table "companies", see V6__create_companies.sql). Read-only for the app. */
@Entity
@Table(name = "companies")
public class Company {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, unique = true, length = 100)
	private String name;

	/** For JPA only: companies are added by migrations, never by the application. */
	protected Company() {
	}

	public Long getId() { return id; }
	public String getName() { return name; }
}

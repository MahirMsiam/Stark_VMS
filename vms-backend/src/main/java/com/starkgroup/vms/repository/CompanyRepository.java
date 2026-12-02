package com.starkgroup.vms.repository;

import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import com.starkgroup.vms.entity.Company;

public interface CompanyRepository extends JpaRepository<Company, Long> {

	@Query("select c.name from Company c order by c.name")
	List<String> findAllNames();

	/** The name exactly as the list spells it (MySQL matches case-insensitively), or empty if it is not in the list. */
	@Query("select c.name from Company c where c.name = ?1")
	Optional<String> findCanonicalName(String name);
}

package com.starkgroup.vms.repository;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

import com.starkgroup.vms.entity.Driver;

public interface DriverRepository extends JpaRepository<Driver, Long>, JpaSpecificationExecutor<Driver> {

	boolean existsByLicenceNumber(String licenceNumber);

	/** For updates: is the licence used by a driver other than this one? */
	boolean existsByLicenceNumberAndIdNot(String licenceNumber, Long id);
}

package com.starkgroup.vms.repository;

import java.time.LocalDate;
import java.util.List;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.starkgroup.vms.entity.Driver;

public interface DriverRepository extends JpaRepository<Driver, Long>, JpaSpecificationExecutor<Driver> {

	boolean existsByLicenceNumber(String licenceNumber);

	/** For updates: is the licence used by a driver other than this one? */
	boolean existsByLicenceNumberAndIdNot(String licenceNumber, Long id);

	/** Active drivers whose licence expires on or before :soonLimit. */
	String DUE = " where d.licenceExpiry <= :soonLimit and d.status = com.starkgroup.vms.entity.DriverStatus.ACTIVE";

	/** Most urgent first. */
	@Query("select d from Driver d" + DUE + " order by d.licenceExpiry, d.id")
	List<Driver> dueLicences(@Param("soonLimit") LocalDate soonLimit, Pageable limit);

	@Query("""
			select new com.starkgroup.vms.repository.DueCounts(
			         coalesce(sum(case when d.licenceExpiry < :today then 1 else 0 end), 0),
			         coalesce(sum(case when d.licenceExpiry >= :today then 1 else 0 end), 0))
			from Driver d""" + DUE)
	DueCounts countDueLicences(@Param("today") LocalDate today, @Param("soonLimit") LocalDate soonLimit);
}

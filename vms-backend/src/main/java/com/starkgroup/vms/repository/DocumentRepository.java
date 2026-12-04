package com.starkgroup.vms.repository;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.starkgroup.vms.entity.VehicleDocument;

public interface DocumentRepository extends JpaRepository<VehicleDocument, Long> {

	/**
	 * Document d has been renewed: the same vehicle has a document of the same type (not Other) with a later expiry date,
	 * or the same expiry uploaded later. Documents without an expiry date neither replace nor are replaced. The one
	 * definition of "replaced", used by the vehicle's list and by the dashboard.
	 */
	String REPLACED = """
			exists (select 1 from VehicleDocument newer
			        where newer.vehicle = d.vehicle and newer.type = d.type
			          and d.type <> com.starkgroup.vms.entity.DocumentType.OTHER
			          and newer.expiryDate is not null and d.expiryDate is not null
			          and (newer.expiryDate > d.expiryDate or (newer.expiryDate = d.expiryDate and newer.id > d.id)))""";

	/** Current (not replaced) documents of vehicles in use that expire on or before :soonLimit (alias v = vehicle). */
	String DUE = " where d.expiryDate <= :soonLimit and v.status <> com.starkgroup.vms.entity.VehicleStatus.INACTIVE"
			+ " and not " + REPLACED;

	@Query("select d.id from VehicleDocument d where d.vehicle.id = :vehicleId and " + REPLACED)
	List<Long> replacedIds(@Param("vehicleId") Long vehicleId);

	/** Most urgent first. */
	@Query("select d from VehicleDocument d join fetch d.vehicle v" + DUE + " order by d.expiryDate, d.id")
	List<VehicleDocument> dueDocuments(@Param("soonLimit") LocalDate soonLimit, Pageable limit);

	@Query("""
			select new com.starkgroup.vms.repository.DueCounts(
			         coalesce(sum(case when d.expiryDate < :today then 1 else 0 end), 0),
			         coalesce(sum(case when d.expiryDate >= :today then 1 else 0 end), 0))
			from VehicleDocument d join d.vehicle v""" + DUE)
	DueCounts countDueDocuments(@Param("today") LocalDate today, @Param("soonLimit") LocalDate soonLimit);

	List<VehicleDocument> findByVehicleId(Long vehicleId);

	/** Always by both ids, so a document cannot be reached through another vehicle's address. */
	Optional<VehicleDocument> findByIdAndVehicleId(Long id, Long vehicleId);

	boolean existsByVehicleId(Long vehicleId);

	long countByVehicleId(Long vehicleId);

	/** Bytes of all files together, from the metadata (never reads a file). */
	@Query("select coalesce(sum(d.sizeBytes), 0) from VehicleDocument d")
	long totalSizeBytes();
}

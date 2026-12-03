package com.starkgroup.vms.repository;

import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import com.starkgroup.vms.entity.VehicleDocument;

public interface DocumentRepository extends JpaRepository<VehicleDocument, Long> {

	List<VehicleDocument> findByVehicleId(Long vehicleId);

	/** Always by both ids, so a document cannot be reached through another vehicle's address. */
	Optional<VehicleDocument> findByIdAndVehicleId(Long id, Long vehicleId);

	boolean existsByVehicleId(Long vehicleId);

	long countByVehicleId(Long vehicleId);

	/** Bytes of all files together, from the metadata (never reads a file). */
	@Query("select coalesce(sum(d.sizeBytes), 0) from VehicleDocument d")
	long totalSizeBytes();
}

package com.starkgroup.vms.repository;

import java.util.Optional;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

import com.starkgroup.vms.entity.VehicleAssignment;

public interface VehicleAssignmentRepository extends JpaRepository<VehicleAssignment, Long> {

	/** The current (not yet ended) assignment of a vehicle. */
	Optional<VehicleAssignment> findByVehicleIdAndEndedAtIsNull(Long vehicleId);

	boolean existsByVehicleId(Long vehicleId);

	boolean existsByDriverId(Long driverId);

	/** A page of history with vehicle and driver loaded in the same query (no query per row). */
	@EntityGraph(attributePaths = { "vehicle", "driver" })
	Page<VehicleAssignment> findByVehicleId(Long vehicleId, Pageable pageable);

	@EntityGraph(attributePaths = { "vehicle", "driver" })
	Page<VehicleAssignment> findByDriverId(Long driverId, Pageable pageable);
}

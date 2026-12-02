package com.starkgroup.vms.repository;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;

import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleStatus;

public interface VehicleRepository extends JpaRepository<Vehicle, Long>, JpaSpecificationExecutor<Vehicle> {

	boolean existsByVehicleNumber(String vehicleNumber);

	/** For updates: is the number used by a vehicle other than this one? */
	boolean existsByVehicleNumberAndIdNot(String vehicleNumber, Long id);

	/** A page of vehicles with their drivers loaded in the same query (no query per row). */
	@Override
	@EntityGraph(attributePaths = "driver")
	Page<Vehicle> findAll(Specification<Vehicle> spec, Pageable pageable);

	/** The vehicle this driver drives now, if any. */
	Optional<Vehicle> findByDriverId(Long driverId);

	List<Vehicle> findByDriverIdIn(Collection<Long> driverIds);

	/** One row per status that has vehicles; statuses with none are absent. */
	@Query("select v.status as status, count(v) as count from Vehicle v group by v.status")
	List<StatusCount> countByStatus();

	interface StatusCount {
		VehicleStatus getStatus();

		long getCount();
	}
}

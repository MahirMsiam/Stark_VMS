package com.starkgroup.vms.repository;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;

import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleStatus;

public interface VehicleRepository extends JpaRepository<Vehicle, Long>, JpaSpecificationExecutor<Vehicle> {

	boolean existsByVehicleNumber(String vehicleNumber);

	/** For updates: is the number used by a vehicle other than this one? */
	boolean existsByVehicleNumberAndIdNot(String vehicleNumber, Long id);

	/** One row per status that has vehicles; statuses with none are absent. */
	@Query("select v.status as status, count(v) as count from Vehicle v group by v.status")
	List<StatusCount> countByStatus();

	interface StatusCount {
		VehicleStatus getStatus();

		long getCount();
	}
}

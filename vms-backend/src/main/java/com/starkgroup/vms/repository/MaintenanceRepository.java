package com.starkgroup.vms.repository;

import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.starkgroup.vms.entity.MaintenanceRecord;

public interface MaintenanceRepository extends JpaRepository<MaintenanceRecord, Long> {

	Page<MaintenanceRecord> findByVehicleId(Long vehicleId, Pageable pageable);

	/** Always by both ids, so a record cannot be reached through another vehicle's address. */
	Optional<MaintenanceRecord> findByIdAndVehicleId(Long id, Long vehicleId);

	boolean existsByVehicleId(Long vehicleId);

	/** Over every record of the vehicle, not just one page. */
	@Query("select coalesce(sum(m.cost), 0) from MaintenanceRecord m where m.vehicle.id = :vehicleId")
	BigDecimal totalCost(@Param("vehicleId") Long vehicleId);

	/**
	 * The reminders still open: for each type of work only the newest record counts (it replaces earlier ones of that
	 * type), and it is open if it names a next due date. Earliest due first; at most one per type.
	 */
	@Query("""
			select m from MaintenanceRecord m
			where m.vehicle.id = :vehicleId and m.nextServiceDue is not null
			  and not exists (select 1 from MaintenanceRecord later
			                  where later.vehicle = m.vehicle and later.type = m.type
			                    and (later.serviceDate > m.serviceDate
			                         or (later.serviceDate = m.serviceDate and later.id > m.id)))
			order by m.nextServiceDue, m.id""")
	List<MaintenanceRecord> openReminders(@Param("vehicleId") Long vehicleId);
}

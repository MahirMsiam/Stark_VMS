package com.starkgroup.vms.repository;

import java.math.BigDecimal;
import java.time.LocalDate;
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
	 * Record m is the newest of its type for its vehicle (it replaces earlier ones of that type). The one definition of
	 * a still-open service reminder, used by the vehicle's history and by the dashboard.
	 */
	String LATEST_OF_TYPE = """
			not exists (select 1 from MaintenanceRecord later
			            where later.vehicle = m.vehicle and later.type = m.type
			              and (later.serviceDate > m.serviceDate
			                   or (later.serviceDate = m.serviceDate and later.id > m.id)))""";

	/** Open reminders of vehicles in use due on or before :soonLimit (alias v = vehicle). */
	String DUE = " where m.nextServiceDue <= :soonLimit and v.status <> com.starkgroup.vms.entity.VehicleStatus.INACTIVE"
			+ " and " + LATEST_OF_TYPE;

	/**
	 * The reminders still open: for each type of work only the newest record counts, and it is open if it names a next
	 * due date. Earliest due first; at most one per type.
	 */
	@Query("select m from MaintenanceRecord m where m.vehicle.id = :vehicleId and m.nextServiceDue is not null and "
			+ LATEST_OF_TYPE + " order by m.nextServiceDue, m.id")
	List<MaintenanceRecord> openReminders(@Param("vehicleId") Long vehicleId);

	/** Most urgent first, across the fleet. */
	@Query("select m from MaintenanceRecord m join fetch m.vehicle v" + DUE + " order by m.nextServiceDue, m.id")
	List<MaintenanceRecord> dueServices(@Param("soonLimit") LocalDate soonLimit, Pageable limit);

	@Query("""
			select new com.starkgroup.vms.repository.DueCounts(
			         coalesce(sum(case when m.nextServiceDue < :today then 1 else 0 end), 0),
			         coalesce(sum(case when m.nextServiceDue >= :today then 1 else 0 end), 0))
			from MaintenanceRecord m join m.vehicle v""" + DUE)
	DueCounts countDueServices(@Param("today") LocalDate today, @Param("soonLimit") LocalDate soonLimit);

	/** Spend per service date (grouped by date, which every database here supports alike), every vehicle. */
	@Query("""
			select new com.starkgroup.vms.repository.DayCost(m.serviceDate, sum(m.cost)) from MaintenanceRecord m
			where m.serviceDate between :from and :to group by m.serviceDate""")
	List<DayCost> costByDay(@Param("from") LocalDate from, @Param("to") LocalDate to);
}

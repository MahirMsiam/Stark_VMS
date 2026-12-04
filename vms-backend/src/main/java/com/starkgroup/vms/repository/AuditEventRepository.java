package com.starkgroup.vms.repository;

import java.util.List;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import com.starkgroup.vms.dto.ActivityEvent;
import com.starkgroup.vms.entity.AuditEvent;

/**
 * Append-only: a plain {@link Repository}, so no delete or update method exists. Newest first by time, then id (ids
 * alone are not in time order on TiDB).
 */
public interface AuditEventRepository extends Repository<AuditEvent, Long> {

	String AS_ACTIVITY = """
			select new com.starkgroup.vms.dto.ActivityEvent(e.id, e.occurredAt, e.actor, e.action, e.entity, e.entityId,
			                                                 e.vehicleId, v.vehicleNumber)
			from AuditEvent e left join Vehicle v on v.id = e.vehicleId""";

	AuditEvent save(AuditEvent event);

	@Query(value = AS_ACTIVITY + " where e.vehicleId = :vehicleId order by e.occurredAt desc, e.id desc",
			countQuery = "select count(e) from AuditEvent e where e.vehicleId = :vehicleId")
	Page<ActivityEvent> findActivityOfVehicle(@Param("vehicleId") Long vehicleId, Pageable pageable);

	@Query(AS_ACTIVITY + " order by e.occurredAt desc, e.id desc")
	List<ActivityEvent> findRecentActivity(Pageable limit);
}

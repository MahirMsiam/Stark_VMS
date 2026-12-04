package com.starkgroup.vms.dto;

import java.time.Instant;

/**
 * One stored audit event as the API shows it. {@code actor} (an admin's email) is null for viewers.
 * {@code vehicleNumber} is null when the event concerns no vehicle or the vehicle has since been deleted.
 */
public record ActivityEvent(long id, Instant occurredAt, String actor, String action, String entity, long entityId,
		Long vehicleId, String vehicleNumber) {

	public ActivityEvent withoutActor() {
		return new ActivityEvent(id, occurredAt, null, action, entity, entityId, vehicleId, vehicleNumber);
	}
}

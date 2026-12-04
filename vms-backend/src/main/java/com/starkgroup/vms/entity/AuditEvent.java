package com.starkgroup.vms.entity;

import java.time.Instant;
import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** One stored audit event (table "audit_events", see V12). Written once, never changed. */
@Entity
@Table(name = "audit_events")
public class AuditEvent {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(name = "occurred_at", nullable = false, updatable = false)
	private Instant occurredAt;

	@Column(nullable = false, updatable = false, length = 255)
	private String actor;

	@Column(nullable = false, updatable = false, length = 20)
	private String action;

	@Column(nullable = false, updatable = false, length = 20)
	private String entity;

	@Column(name = "entity_id", nullable = false, updatable = false)
	private long entityId;

	/** The vehicle the change concerns, if any (null for drivers). Not a foreign key: see V12. */
	@Column(name = "vehicle_id", updatable = false)
	private Long vehicleId;

	/** For JPA only. */
	protected AuditEvent() {
	}

	public static AuditEvent create(Instant occurredAt, String actor, String action, String entity, long entityId,
			Long vehicleId) {
		AuditEvent event = new AuditEvent();
		event.occurredAt = Objects.requireNonNull(occurredAt, "occurredAt");
		event.actor = Objects.requireNonNull(actor, "actor");
		event.action = Objects.requireNonNull(action, "action");
		event.entity = Objects.requireNonNull(entity, "entity");
		event.entityId = entityId;
		event.vehicleId = vehicleId;
		return event;
	}

	public Long getId() {
		return id;
	}

	public Instant getOccurredAt() {
		return occurredAt;
	}

	public String getActor() {
		return actor;
	}

	public String getAction() {
		return action;
	}

	public String getEntity() {
		return entity;
	}

	public long getEntityId() {
		return entityId;
	}

	public Long getVehicleId() {
		return vehicleId;
	}
}

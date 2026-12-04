package com.starkgroup.vms.service;

import java.time.Clock;
import java.time.Instant;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;

import com.starkgroup.vms.entity.AuditEvent;
import com.starkgroup.vms.repository.AuditEventRepository;

/**
 * One log line and one stored event per data change: who did what to which record (never the record's contents).
 * The event joins the caller's transaction, so a change that rolls back leaves no event, and an event that cannot be
 * written rolls the change back.
 */
@Component
public class AuditLog {

	private static final Logger log = LoggerFactory.getLogger("AUDIT");

	private final AuditEventRepository events;
	private final Clock clock;

	public AuditLog(AuditEventRepository events, Clock clock) {
		this.events = events;
		this.clock = clock;
	}

	/** @param vehicleId the vehicle the change concerns, or null (drivers) */
	public void record(String action, String entity, Long id, Long vehicleId) {
		var auth = SecurityContextHolder.getContext().getAuthentication();
		String user = auth == null ? "anonymous" : auth.getName();
		events.save(AuditEvent.create(Instant.now(clock), user, action, entity, id, vehicleId));
		log.info("user={} action={} entity={} id={} vehicle={}", user, action, entity, id, vehicleId);
	}
}

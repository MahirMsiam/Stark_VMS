package com.starkgroup.vms.repository;

import org.springframework.data.repository.Repository;

import com.starkgroup.vms.entity.AuditEvent;

/** Append-only: a plain {@link Repository}, so no delete or update method exists. */
public interface AuditEventRepository extends Repository<AuditEvent, Long> {

	AuditEvent save(AuditEvent event);
}

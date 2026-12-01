package com.starkgroup.vms.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;

/** One log line per data change: who did what to which record (never the record's contents). */
@Component
public class AuditLog {

	private static final Logger log = LoggerFactory.getLogger("AUDIT");

	public void record(String action, String entity, Object id) {
		var auth = SecurityContextHolder.getContext().getAuthentication();
		log.info("user={} action={} entity={} id={}", auth == null ? "anonymous" : auth.getName(), action, entity, id);
	}
}

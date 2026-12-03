package com.starkgroup.vms.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

import com.starkgroup.vms.entity.MaintenanceType;
import com.starkgroup.vms.service.ExpiryStatus;

/**
 * One page of a vehicle's maintenance history, newest first, with the two figures that cover all of it: the total
 * cost and the next service due (null when nothing is outstanding).
 */
public record MaintenanceHistoryResponse(
		PageResponse<MaintenanceResponse> records,
		BigDecimal totalCost,
		NextService nextService) {

	/** status: VALID = scheduled, EXPIRING_SOON = due soon, EXPIRED = overdue. */
	public record NextService(MaintenanceType type, LocalDate dueDate, ExpiryStatus status) {
	}
}

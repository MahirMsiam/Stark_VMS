package com.starkgroup.vms.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

import com.starkgroup.vms.entity.DocumentType;
import com.starkgroup.vms.entity.MaintenanceType;
import com.starkgroup.vms.service.ExpiryStatus;

/** Everything the dashboard shows, in one response. See API.md. */
public record DashboardResponse(VehicleSummary vehicles, DueList<DocumentDue> documents, DueList<LicenceDue> licences,
		DueList<ServiceDue> services, List<MonthCost> costByMonth, List<ActivityEvent> recentActivity) {

	/** Full counts, and the most urgent items (earliest date first, capped). */
	public record DueList<T>(long expired, long expiringSoon, List<T> items) {
	}

	public record DocumentDue(long vehicleId, String vehicleNumber, long documentId, DocumentType type,
			LocalDate expiryDate, ExpiryStatus status) {
	}

	/** Name and date only: never the licence number or phone (viewers see this too). */
	public record LicenceDue(long driverId, String fullName, LocalDate licenceExpiry, ExpiryStatus status) {
	}

	public record ServiceDue(long vehicleId, String vehicleNumber, long recordId, MaintenanceType type,
			LocalDate dueDate, ExpiryStatus status) {
	}

	/** month as "2026-07"; total in BDT. */
	public record MonthCost(String month, BigDecimal total) {
	}
}

package com.starkgroup.vms.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

import com.starkgroup.vms.entity.MaintenanceRecord;
import com.starkgroup.vms.entity.MaintenanceType;

public record MaintenanceResponse(
		Long id,
		LocalDate serviceDate,
		MaintenanceType type,
		BigDecimal cost,
		String vendor,
		String notes,
		LocalDate nextServiceDue,
		long version) {

	public static MaintenanceResponse from(MaintenanceRecord m) {
		return new MaintenanceResponse(m.getId(), m.getServiceDate(), m.getType(), m.getCost(), m.getVendor(), m.getNotes(),
				m.getNextServiceDue(), m.getVersion());
	}
}

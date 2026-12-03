package com.starkgroup.vms.dto;

import java.time.Instant;

import com.starkgroup.vms.entity.VehicleAssignment;

/** One line of the assignment history. endedAt and endedBy are null for the current assignment. */
public record AssignmentResponse(
		Long id,
		Long vehicleId,
		String vehicleNumber,
		Long driverId,
		String driverName,
		Instant assignedAt,
		Instant endedAt,
		String assignedBy,
		String endedBy) {

	public static AssignmentResponse from(VehicleAssignment a) {
		return new AssignmentResponse(a.getId(), a.getVehicle().getId(), a.getVehicle().getVehicleNumber(),
				a.getDriver().getId(), a.getDriver().getFullName(), a.getAssignedAt(), a.getEndedAt(),
				a.getAssignedBy(), a.getEndedBy());
	}
}

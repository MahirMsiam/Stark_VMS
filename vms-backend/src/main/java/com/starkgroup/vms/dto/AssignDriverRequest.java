package com.starkgroup.vms.dto;

import jakarta.validation.constraints.NotNull;

/** Body of PUT /api/vehicles/{id}/driver: assign a driver, or change it. */
public record AssignDriverRequest(
		@NotNull(message = "Driver is required")
		Long driverId,

		/** The vehicle version the client last read. Required (checked by AssignmentService): a stale one is a 409. */
		Long vehicleVersion) {
}

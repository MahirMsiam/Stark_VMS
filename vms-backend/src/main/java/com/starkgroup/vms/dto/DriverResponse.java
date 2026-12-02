package com.starkgroup.vms.dto;

import java.time.LocalDate;

import com.starkgroup.vms.entity.Driver;
import com.starkgroup.vms.entity.DriverStatus;
import com.starkgroup.vms.service.ExpiryStatus;

/**
 * What the API returns for a driver. Personal details (phone, licence number, address) are complete for an admin
 * and masked for everyone else: "•••• 3456", address absent. The decision is made here, once, by the caller's role.
 */
public record DriverResponse(
		Long id,
		String fullName,
		String phone,
		String licenceNumber,
		LocalDate licenceExpiry,
		ExpiryStatus licenceStatus,
		DriverStatus status,
		String address,
		long version,
		VehicleRef currentVehicle) {

	/** The vehicle a driver drives now. */
	public record VehicleRef(Long id, String vehicleNumber) {
	}

	public static DriverResponse from(Driver d, ExpiryStatus licenceStatus, VehicleRef currentVehicle, boolean personal) {
		return new DriverResponse(d.getId(), d.getFullName(),
				personal ? d.getPhone() : mask(d.getPhone()),
				personal ? d.getLicenceNumber() : mask(d.getLicenceNumber()),
				d.getLicenceExpiry(), licenceStatus, d.getStatus(),
				personal ? d.getAddress() : null,
				d.getVersion(), currentVehicle);
	}

	/** Only the last four characters remain; anything shorter is hidden completely. */
	static String mask(String value) {
		String dots = "••••";
		return value.length() <= 4 ? dots : dots + " " + value.substring(value.length() - 4);
	}
}

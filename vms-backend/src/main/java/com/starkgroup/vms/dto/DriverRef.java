package com.starkgroup.vms.dto;

import com.starkgroup.vms.entity.Driver;

/** A driver as shown inside other responses (a vehicle's current driver, an assignment). No personal details. */
public record DriverRef(Long id, String fullName) {

	/** null in, null out: a vehicle without a driver has no reference. */
	public static DriverRef of(Driver driver) {
		return driver == null ? null : new DriverRef(driver.getId(), driver.getFullName());
	}
}

package com.starkgroup.vms.exception;

/** The vehicle was changed by someone else after the caller read it (HTTP 409, code STALE_VERSION). */
public class StaleVehicleException extends RuntimeException {

	public StaleVehicleException(Long id) {
		super("Vehicle " + id + " was changed by someone else. Reload it and try again.");
	}
}

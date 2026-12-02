package com.starkgroup.vms.entity;

/**
 * Same values as the Flutter app's VehicleStatus. Stored by name, so never rename existing values.
 * V4 merged the old AVAILABLE and IN_USE into ACTIVE; whether a vehicle is "in use" will come from driver assignment.
 */
public enum VehicleStatus {
	ACTIVE, MAINTENANCE, INACTIVE
}

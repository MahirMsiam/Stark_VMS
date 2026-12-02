package com.starkgroup.vms.service;

/** How close an expiry date is. Computed, never stored (the answer changes every day). */
public enum ExpiryStatus {
	VALID, EXPIRING_SOON, EXPIRED
}

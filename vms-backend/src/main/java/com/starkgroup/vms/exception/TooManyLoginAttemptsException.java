package com.starkgroup.vms.exception;

import java.time.Duration;

/** Too many failed logins from one caller. Returned as HTTP 429 with a Retry-After header. */
public class TooManyLoginAttemptsException extends RuntimeException {

	private final Duration retryAfter;

	public TooManyLoginAttemptsException(Duration retryAfter) {
		super("Too many failed sign-in attempts. Please try again later.");
		this.retryAfter = retryAfter;
	}

	public Duration getRetryAfter() {
		return retryAfter;
	}
}

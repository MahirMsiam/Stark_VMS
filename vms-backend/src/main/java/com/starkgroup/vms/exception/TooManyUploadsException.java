package com.starkgroup.vms.exception;

import java.time.Duration;

/** Too many uploads from one user in the window. Returned as HTTP 429 with a Retry-After header. */
public class TooManyUploadsException extends RuntimeException {

	private final Duration retryAfter;

	public TooManyUploadsException(Duration retryAfter) {
		super("Too many uploads. Please wait a few minutes and try again.");
		this.retryAfter = retryAfter;
	}

	public Duration getRetryAfter() {
		return retryAfter;
	}
}

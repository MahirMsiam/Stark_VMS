package com.starkgroup.vms.exception;

/** A request that conflicts with the current state (HTTP 409). The code lets the app tell conflicts apart without parsing text. */
public class ConflictException extends RuntimeException {

	private final String code;

	public ConflictException(String code, String message) {
		super(message);
		this.code = code;
	}

	public String getCode() {
		return code;
	}
}

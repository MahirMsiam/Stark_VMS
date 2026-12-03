package com.starkgroup.vms.exception;

/** A rule bean validation cannot express failed for one field. Answered like any other validation failure. */
public class InvalidFieldException extends RuntimeException {

	private final String field;

	public InvalidFieldException(String field, String message) {
		super(message);
		this.field = field;
	}

	public String getField() {
		return field;
	}
}

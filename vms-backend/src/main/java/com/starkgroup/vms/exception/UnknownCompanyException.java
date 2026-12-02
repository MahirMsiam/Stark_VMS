package com.starkgroup.vms.exception;

/** The vehicle names a company that is not in the company list (HTTP 400 on the "company" field). */
public class UnknownCompanyException extends RuntimeException {

	public UnknownCompanyException() {
		super("Choose one of the listed companies");
	}
}

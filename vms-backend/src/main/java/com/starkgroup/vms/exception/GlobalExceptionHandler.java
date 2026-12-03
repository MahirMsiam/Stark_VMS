package com.starkgroup.vms.exception;

import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.stream.Collectors;

import org.slf4j.MDC;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ProblemDetail;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.AuthenticationException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.context.request.WebRequest;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.multipart.MultipartException;
import org.springframework.web.servlet.mvc.method.annotation.ResponseEntityExceptionHandler;

import com.starkgroup.vms.config.RequestIdFilter;

import tools.jackson.databind.exc.InvalidFormatException;

/**
 * Turns exceptions into one consistent JSON error format for every endpoint:
 * the standard ProblemDetail (RFC 9457) - {"status", "title", "detail", ...}.
 * Spring's own errors (bad JSON, wrong method, unknown URL...) are handled by the parent class.
 */
@RestControllerAdvice
public class GlobalExceptionHandler extends ResponseEntityExceptionHandler {

	@ExceptionHandler(ResourceNotFoundException.class)
	public ProblemDetail handleNotFound(ResourceNotFoundException ex) {
		return ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, ex.getMessage());
	}

	/**
	 * Anything unexpected: same JSON shape as every other error, full details only in the server log
	 * (never stack traces or SQL in the response).
	 */
	@ExceptionHandler(Exception.class)
	public ProblemDetail handleUnexpected(Exception ex) {
		logger.error("Unexpected error", ex);
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.INTERNAL_SERVER_ERROR,
				"Something went wrong on the server. Please try again later.");
		String requestId = MDC.get(RequestIdFilter.MDC_KEY);
		if (requestId != null) {
			problem.setProperty("requestId", requestId); // matches the server log line, for support
		}
		return problem;
	}

	/** Wrong email or wrong password: one message for both, so emails can't be probed. */
	@ExceptionHandler(AuthenticationException.class)
	public ProblemDetail handleLoginFailure(AuthenticationException ex) {
		return ProblemDetail.forStatusAndDetail(HttpStatus.UNAUTHORIZED, "Invalid email or password");
	}

	@ExceptionHandler(TooManyLoginAttemptsException.class)
	public ResponseEntity<ProblemDetail> handleThrottled(TooManyLoginAttemptsException ex) {
		return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
				.header(HttpHeaders.RETRY_AFTER, String.valueOf(ex.getRetryAfter().toSeconds()))
				.body(ProblemDetail.forStatusAndDetail(HttpStatus.TOO_MANY_REQUESTS, ex.getMessage()));
	}

	@ExceptionHandler(TooManyUploadsException.class)
	public ResponseEntity<ProblemDetail> handleUploadsThrottled(TooManyUploadsException ex) {
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.TOO_MANY_REQUESTS, ex.getMessage());
		problem.setProperty("code", "TOO_MANY_UPLOADS");
		return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
				.header(HttpHeaders.RETRY_AFTER, String.valueOf(Math.max(1, ex.getRetryAfter().toSeconds())))
				.body(problem);
	}

	/** Signed in, but the role is not allowed to do this. */
	@ExceptionHandler(AccessDeniedException.class)
	public ProblemDetail handleForbidden(AccessDeniedException ex) {
		return ProblemDetail.forStatusAndDetail(HttpStatus.FORBIDDEN, "You do not have permission to do this");
	}

	/** Same shape as a bean-validation failure, so the form shows it under the company field. */
	@ExceptionHandler(UnknownCompanyException.class)
	public ProblemDetail handleUnknownCompany(UnknownCompanyException ex) {
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST, "Validation failed");
		problem.setProperty("errors", Map.of("company", ex.getMessage()));
		return problem;
	}

	@ExceptionHandler(InvalidFieldException.class)
	public ProblemDetail handleInvalidField(InvalidFieldException ex) {
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST, "Validation failed");
		problem.setProperty("errors", Map.of(ex.getField(), ex.getMessage()));
		return problem;
	}

	/** A multipart body the server could not read (cut off, bad boundary). Too-large uploads are handled separately. */
	@ExceptionHandler(MultipartException.class)
	public ProblemDetail handleUnreadableUpload(MultipartException ex) {
		return ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST, "The upload could not be read. Please try again.");
	}

	/** Conflicts raised with their own code (drivers, assignments, maintenance). */
	@ExceptionHandler(ConflictException.class)
	public ProblemDetail handleConflict(ConflictException ex) {
		return conflict(ex.getMessage(), ex.getCode());
	}

	/** Both 409s carry a "code" so a client can tell them apart without parsing the message. */
	@ExceptionHandler(DuplicateVehicleNumberException.class)
	public ProblemDetail handleDuplicate(DuplicateVehicleNumberException ex) {
		return conflict(ex.getMessage(), "DUPLICATE_VEHICLE_NUMBER");
	}

	@ExceptionHandler(StaleVehicleException.class)
	public ProblemDetail handleStale(StaleVehicleException ex) {
		return conflict(ex.getMessage(), "STALE_VERSION");
	}

	private static ProblemDetail conflict(String detail, String code) {
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.CONFLICT, detail);
		problem.setProperty("code", code);
		return problem;
	}

	/** Over the server's upload limit (5 MB file, 6 MB request): stopped before it reaches any code of ours. */
	@Override
	protected ResponseEntity<Object> handleMaxUploadSizeExceededException(MaxUploadSizeExceededException ex,
			HttpHeaders headers, HttpStatusCode status, WebRequest request) {
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.CONTENT_TOO_LARGE,
				"The file must be 5 MB or smaller");
		problem.setProperty("code", "FILE_TOO_LARGE");
		return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).headers(headers).body(problem);
	}

	/**
	 * Unreadable body. For an unknown enum value (e.g. "type": "PLANE") say which field and what is allowed,
	 * in the same "errors" shape as validation failures; otherwise a generic message (no parser internals).
	 */
	@Override
	protected ResponseEntity<Object> handleHttpMessageNotReadable(HttpMessageNotReadableException ex,
			HttpHeaders headers, HttpStatusCode status, WebRequest request) {
		ProblemDetail problem = ProblemDetail.forStatusAndDetail(status, "Request body is not valid JSON");
		if (ex.getMostSpecificCause() instanceof InvalidFormatException invalid
				&& invalid.getTargetType().isEnum() && !invalid.getPath().isEmpty()) {
			String field = invalid.getPath().getLast().getPropertyName();
			String allowed = Arrays.stream(invalid.getTargetType().getEnumConstants())
					.map(Object::toString).collect(Collectors.joining(", "));
			problem.setDetail("Validation failed");
			problem.setProperty("errors", Map.of(field, "Must be one of: " + allowed));
		}
		return ResponseEntity.status(status).headers(headers).body(problem);
	}

	/** Adds field-level messages, e.g. {"errors": {"vehicleNumber": "must not be blank"}}, so the UI can show them. */
	@Override
	protected ResponseEntity<Object> handleMethodArgumentNotValid(MethodArgumentNotValidException ex,
			HttpHeaders headers, HttpStatusCode status, WebRequest request) {
		Map<String, String> errors = new LinkedHashMap<>();
		// A value that could not even be converted (e.g. status=FLYING) gets a fixed message, never the converter's.
		ex.getBindingResult().getFieldErrors().forEach(error -> errors.putIfAbsent(error.getField(),
				error.isBindingFailure() ? "Invalid value" : error.getDefaultMessage()));

		ProblemDetail problem = ProblemDetail.forStatusAndDetail(status, "Validation failed");
		problem.setProperty("errors", errors);
		return ResponseEntity.status(status).headers(headers).body(problem);
	}
}

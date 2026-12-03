package com.starkgroup.vms.service;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import com.starkgroup.vms.exception.TooManyUploadsException;

/**
 * Limits uploads per signed-in user: every attempt that reaches the document service counts, refused files too. Keeps
 * one account (or a stolen token) from filling the database or the server's memory with uploads.
 * shortcut: counters live in this process's memory (reset on restart, not shared between instances), as in
 * LoginThrottle; move them to a shared store if the API ever runs on more than one instance.
 */
@Component
public class UploadThrottle {

	private record Window(Instant start, int attempts) {
	}

	private final Map<String, Window> windows = new ConcurrentHashMap<>();
	private final Clock clock;
	private final int maxAttempts;
	private final Duration window;

	public UploadThrottle(Clock clock, @Value("${app.upload.max-attempts}") int maxAttempts,
			@Value("${app.upload.window}") Duration window) {
		this.clock = clock;
		this.maxAttempts = maxAttempts;
		this.window = window;
	}

	/** Counts this attempt; throws {@link TooManyUploadsException} once the user is over the limit. */
	public void check(String user) {
		Instant now = clock.instant();
		if (windows.size() > 1000) {
			windows.values().removeIf(w -> expired(w, now));
		}
		Window current = windows.merge(user, new Window(now, 1),
				(old, fresh) -> expired(old, now) ? fresh : new Window(old.start(), old.attempts() + 1));
		if (current.attempts() > maxAttempts) {
			throw new TooManyUploadsException(Duration.between(now, current.start().plus(window)));
		}
	}

	private boolean expired(Window w, Instant now) {
		return !w.start().plus(window).isAfter(now);
	}
}

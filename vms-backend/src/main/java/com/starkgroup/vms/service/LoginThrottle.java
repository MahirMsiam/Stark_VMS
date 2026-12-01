package com.starkgroup.vms.service;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import com.starkgroup.vms.exception.TooManyLoginAttemptsException;

/**
 * Blocks password guessing: after too many failed logins from one address (or against one email
 * from one address) further attempts get 429 until the window passes. Keyed on the address too, so a
 * stranger cannot lock the real admin out by typing the admin's email.
 * shortcut: counters live in this process's memory (reset on restart, not shared between instances);
 * move them to a shared store (Redis/DB) if the API ever runs on more than one instance.
 */
@Component
public class LoginThrottle {

	private record Window(Instant start, int failures) {
	}

	private final Map<String, Window> windows = new ConcurrentHashMap<>();
	private final int maxPerEmail;
	private final int maxPerAddress;
	private final Duration window;

	public LoginThrottle(@Value("${app.login.max-failures-per-email:5}") int maxPerEmail,
			@Value("${app.login.max-failures-per-address:20}") int maxPerAddress,
			@Value("${app.login.window:15m}") Duration window) {
		this.maxPerEmail = maxPerEmail;
		this.maxPerAddress = maxPerAddress;
		this.window = window;
	}

	/** Throws {@link TooManyLoginAttemptsException} if this caller is currently blocked. */
	public void check(String address, String email) {
		evictExpired();
		if (failures("a|" + address) >= maxPerAddress || failures("e|" + address + "|" + email) >= maxPerEmail) {
			throw new TooManyLoginAttemptsException(window);
		}
	}

	public void recordFailure(String address, String email) {
		count("a|" + address);
		count("e|" + address + "|" + email);
	}

	public void recordSuccess(String address, String email) {
		windows.remove("e|" + address + "|" + email);
	}

	private int failures(String key) {
		Window w = windows.get(key);
		return w == null || expired(w) ? 0 : w.failures();
	}

	private void count(String key) {
		windows.merge(key, new Window(Instant.now(), 1),
				(old, fresh) -> expired(old) ? fresh : new Window(old.start(), old.failures() + 1));
	}

	private boolean expired(Window w) {
		return w.start().plus(window).isBefore(Instant.now());
	}

	/** Keeps memory bounded: old windows are dropped, so spraying random emails cannot grow the map forever. */
	private void evictExpired() {
		if (windows.size() > 1000) {
			windows.values().removeIf(this::expired);
		}
	}
}

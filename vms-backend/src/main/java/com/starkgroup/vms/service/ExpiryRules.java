package com.starkgroup.vms.service;

import java.time.Clock;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * The one place that decides whether a date has expired. "Today" comes from an injected clock set to the business
 * time zone (Asia/Dhaka): the servers run in UTC, which would flip a licence to "expired" six hours too early or late.
 * Valid through the expiry date itself; expired from the day after.
 */
@Component
public class ExpiryRules {

	private final Clock clock;
	private final int soonDays;

	public ExpiryRules(Clock clock, @Value("${app.expiry.soon-days}") int soonDays) {
		this.clock = clock;
		this.soonDays = soonDays;
	}

	public LocalDate today() {
		return LocalDate.now(clock);
	}

	public int soonDays() {
		return soonDays;
	}

	public ExpiryStatus statusOf(LocalDate expiry) {
		long daysLeft = ChronoUnit.DAYS.between(today(), expiry);
		if (daysLeft < 0) {
			return ExpiryStatus.EXPIRED;
		}
		return daysLeft <= soonDays ? ExpiryStatus.EXPIRING_SOON : ExpiryStatus.VALID;
	}
}

package com.starkgroup.vms.service;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;

import org.junit.jupiter.api.Test;

/** Licence and document expiry, judged by the calendar in Bangladesh (the servers run in UTC). */
class ExpiryRulesTests {

	private static ExpiryRules rulesAt(String instant) {
		return new ExpiryRules(Clock.fixed(Instant.parse(instant), ZoneId.of("Asia/Dhaka")), 30);
	}

	private final ExpiryRules rules = rulesAt("2026-12-03T06:00:00Z"); // 12:00 on 3 Dec in Dhaka

	@Test
	void expiredFromTheDayAfterTheExpiryDate() {
		assertThat(rules.statusOf(LocalDate.parse("2026-12-02"))).isEqualTo(ExpiryStatus.EXPIRED);
		assertThat(rules.statusOf(LocalDate.parse("2026-12-03"))).isEqualTo(ExpiryStatus.EXPIRING_SOON); // still valid today
	}

	@Test
	void expiringSoonUpToThirtyDaysAhead() {
		assertThat(rules.statusOf(LocalDate.parse("2027-01-02"))).isEqualTo(ExpiryStatus.EXPIRING_SOON); // day 30
		assertThat(rules.statusOf(LocalDate.parse("2027-01-03"))).isEqualTo(ExpiryStatus.VALID); // day 31
	}

	@Test
	void expiryIsJudgedInDhakaNotUtc() {
		// 23:30 UTC on 2 Dec is already 05:30 on 3 Dec in Dhaka: a licence that ended on 2 Dec is expired.
		ExpiryRules lateEvening = rulesAt("2026-12-02T23:30:00Z");
		assertThat(lateEvening.today()).isEqualTo(LocalDate.parse("2026-12-03"));
		assertThat(lateEvening.statusOf(LocalDate.parse("2026-12-02"))).isEqualTo(ExpiryStatus.EXPIRED);
	}
}

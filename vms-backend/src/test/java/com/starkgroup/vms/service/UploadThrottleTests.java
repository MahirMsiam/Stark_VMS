package com.starkgroup.vms.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatNoException;
import static org.assertj.core.api.Assertions.catchThrowableOfType;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

import org.junit.jupiter.api.Test;

import com.starkgroup.vms.exception.TooManyUploadsException;

class UploadThrottleTests {

	/** A clock the test moves by hand. */
	static final class MovableClock extends Clock {
		Instant now = Instant.parse("2026-12-04T06:00:00Z");

		@Override
		public Instant instant() { return now; }
		@Override
		public ZoneId getZone() { return ZoneOffset.UTC; }
		@Override
		public Clock withZone(ZoneId zone) { return this; }
	}

	private final MovableClock clock = new MovableClock();
	private final UploadThrottle throttle = new UploadThrottle(clock, 20, Duration.ofMinutes(10));

	@Test
	void allowsTwentyThenRefusesUntilTheWindowPasses() {
		for (int i = 0; i < 20; i++) {
			throttle.check("admin@test.local");
		}
		clock.now = clock.now.plus(Duration.ofMinutes(4));
		TooManyUploadsException refusal = catchThrowableOfType(TooManyUploadsException.class,
				() -> throttle.check("admin@test.local"));
		assertThat(refusal).isNotNull();
		assertThat(refusal.getRetryAfter()).isEqualTo(Duration.ofMinutes(6));

		clock.now = clock.now.plus(Duration.ofMinutes(6)).plusSeconds(1);
		assertThatNoException().isThrownBy(() -> throttle.check("admin@test.local"));
	}

	@Test
	void oneUserDoesNotBlockAnother() {
		for (int i = 0; i < 20; i++) {
			throttle.check("busy@test.local");
		}
		assertThatNoException().isThrownBy(() -> throttle.check("calm@test.local"));
	}
}

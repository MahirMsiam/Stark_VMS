package com.starkgroup.vms.config;

import java.time.Clock;
import java.time.ZoneId;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** The clock every "what day is it" decision uses, so tests can fix it and the time zone is one setting. */
@Configuration
public class TimeConfig {

	@Bean
	Clock clock(@Value("${app.time-zone}") String zone) {
		return Clock.system(ZoneId.of(zone));
	}
}

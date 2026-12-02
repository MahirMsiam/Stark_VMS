package com.starkgroup.vms;

import static org.assertj.core.api.Assertions.assertThat;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.List;

import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;

/** V4 rewrites existing rows, so it is tested the way production meets it: migrate to V3, add data, migrate on. */
class StatusMigrationTests {

	private static final String URL = "jdbc:h2:mem:status_migration;DB_CLOSE_DELAY=-1";

	private static Flyway flyway(String target) {
		return Flyway.configure().dataSource(URL, "sa", "").locations("classpath:db/migration").target(target).load();
	}

	@Test
	void availableAndInUseBecomeActiveAndOtherStatusesAreKept() throws Exception {
		flyway("3").migrate();
		try (Connection c = DriverManager.getConnection(URL, "sa", ""); Statement s = c.createStatement()) {
			// Values are bound, not concatenated: even in a test this keeps SQL built from strings out of the codebase.
			try (PreparedStatement insert = c.prepareStatement("INSERT INTO vehicles "
					+ "(vehicle_number, company, type, brand, model, status) VALUES (?, 'Stark Motors', 'CAR', 'Toyota', 'Premio', ?)")) {
				int n = 0;
				for (String status : List.of("AVAILABLE", "IN_USE", "MAINTENANCE", "INACTIVE")) {
					insert.setString(1, "KA-0" + (++n));
					insert.setString(2, status);
					insert.executeUpdate();
				}
			}

			flyway("4").migrate();

			List<String> statuses = new ArrayList<>();
			try (ResultSet rs = s.executeQuery("SELECT status FROM vehicles ORDER BY id")) {
				while (rs.next()) {
					statuses.add(rs.getString(1));
				}
			}
			assertThat(statuses).containsExactly("ACTIVE", "ACTIVE", "MAINTENANCE", "INACTIVE");
		}
	}
}

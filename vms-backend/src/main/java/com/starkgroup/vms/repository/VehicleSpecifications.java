package com.starkgroup.vms.repository;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import org.springframework.data.jpa.domain.Specification;

import com.starkgroup.vms.dto.VehicleSearch;
import com.starkgroup.vms.entity.Vehicle;

import jakarta.persistence.criteria.Predicate;

/** Builds the WHERE clause of the vehicle list. Values are always bound as parameters, never concatenated into SQL. */
public final class VehicleSpecifications {

	/** LIKE escape character; not a backslash, because MySQL treats a backslash in a literal as an escape itself. */
	static final char ESCAPE = '!'; // shared with DriverSpecifications

	private VehicleSpecifications() {
	}

	public static Specification<Vehicle> matching(VehicleSearch search) {
		return (root, query, cb) -> {
			List<Predicate> all = new ArrayList<>();
			if (search.q() != null) {
				// Case-insensitive "contains" on every column a person might type from memory.
				String pattern = "%" + escapeLike(search.q().toLowerCase(Locale.ROOT)) + "%";
				all.add(cb.or(
						cb.like(cb.lower(root.get("vehicleNumber")), pattern, ESCAPE),
						cb.like(cb.lower(root.get("company")), pattern, ESCAPE),
						cb.like(cb.lower(root.get("brand")), pattern, ESCAPE),
						cb.like(cb.lower(root.get("model")), pattern, ESCAPE)));
			}
			if (search.status() != null) {
				all.add(cb.equal(root.get("status"), search.status()));
			}
			if (search.type() != null) {
				all.add(cb.equal(root.get("type"), search.type()));
			}
			if (search.company() != null) {
				all.add(cb.equal(root.get("company"), search.company()));
			}
			return cb.and(all.toArray(Predicate[]::new));
		};
	}

	/** So that "%" and "_" typed by a user match themselves instead of acting as wildcards. */
	static String escapeLike(String text) {
		return text.replace("" + ESCAPE, "" + ESCAPE + ESCAPE).replace("%", ESCAPE + "%").replace("_", ESCAPE + "_");
	}
}

package com.starkgroup.vms.repository;

import static com.starkgroup.vms.repository.VehicleSpecifications.ESCAPE;
import static com.starkgroup.vms.repository.VehicleSpecifications.escapeLike;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import org.springframework.data.jpa.domain.Specification;

import com.starkgroup.vms.dto.DriverSearch;
import com.starkgroup.vms.entity.Driver;

import jakarta.persistence.criteria.Predicate;

/** WHERE clause of the driver list. Values are bound as parameters, never concatenated into SQL. */
public final class DriverSpecifications {

	private DriverSpecifications() {
	}

	/**
	 * @param searchLicence whether the search text may also match licence numbers. Only admins may see licence numbers,
	 *                      so only their search covers them: otherwise a viewer could find a masked number by guessing.
	 */
	public static Specification<Driver> matching(DriverSearch search, LocalDate today, int soonDays, boolean searchLicence) {
		return (root, query, cb) -> {
			List<Predicate> all = new ArrayList<>();
			if (search.q() != null) {
				String pattern = "%" + escapeLike(search.q().toLowerCase(Locale.ROOT)) + "%";
				Predicate byName = cb.like(cb.lower(root.get("fullName")), pattern, ESCAPE);
				all.add(searchLicence ? cb.or(byName, cb.like(cb.lower(root.get("licenceNumber")), pattern, ESCAPE)) : byName);
			}
			if (search.status() != null) {
				all.add(cb.equal(root.get("status"), search.status()));
			}
			if (search.licence() != null) {
				LocalDate soonLimit = today.plusDays(soonDays);
				all.add(switch (search.licence()) {
					case EXPIRED -> cb.lessThan(root.<LocalDate>get("licenceExpiry"), today);
					case EXPIRING_SOON -> cb.between(root.<LocalDate>get("licenceExpiry"), today, soonLimit);
					case VALID -> cb.greaterThan(root.<LocalDate>get("licenceExpiry"), soonLimit);
				});
			}
			return cb.and(all.toArray(Predicate[]::new));
		};
	}
}

package com.starkgroup.vms.dto;

import com.starkgroup.vms.entity.DriverStatus;
import com.starkgroup.vms.service.ExpiryStatus;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Query parameters of GET /api/drivers. Same rules as VehicleSearch: allow-listed sort, capped page size, defaults here. */
public record DriverSearch(
		@Size(max = 30, message = "Search text must be 30 characters or fewer")
		String q,

		DriverStatus status,

		/** Only drivers whose licence is in this state today (computed, see ExpiryRules). */
		ExpiryStatus licence,

		@Pattern(regexp = "id|fullName|licenceExpiry|status", message = "Cannot sort by this field")
		String sort,

		@Pattern(regexp = "asc|desc", message = "Direction must be asc or desc")
		String direction,

		@Min(value = 0, message = "Page must be 0 or more")
		Integer page,

		@Min(value = 1, message = "Size must be at least 1")
		@Max(value = 100, message = "Size must be 100 or fewer")
		Integer size) {

	public DriverSearch {
		q = q == null ? null : q.trim().replaceAll("\\s+", " ");
		if (q != null && q.isEmpty()) {
			q = null;
		}
		sort = sort == null ? "id" : sort;
		direction = direction == null ? "asc" : direction;
		page = page == null ? 0 : page;
		size = size == null ? 20 : size;
	}
}

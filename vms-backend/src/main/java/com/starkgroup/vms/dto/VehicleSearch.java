package com.starkgroup.vms.dto;

import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.entity.VehicleType;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/**
 * Query parameters of GET /api/vehicles. Everything is optional; defaults are filled in here so the service never
 * sees a null. Sort fields are an allow-list (never a free property name) and the page size is capped.
 */
public record VehicleSearch(
		@Size(max = 30, message = "Search text must be 30 characters or fewer")
		String q,

		VehicleStatus status,

		VehicleType type,

		@Size(max = 100, message = "Company must be 100 characters or fewer")
		String company,

		@Pattern(regexp = "id|vehicleNumber|company|type|brand|model|status", message = "Cannot sort by this field")
		String sort,

		@Pattern(regexp = "asc|desc", message = "Direction must be asc or desc")
		String direction,

		@Min(value = 0, message = "Page must be 0 or more")
		Integer page,

		@Min(value = 1, message = "Size must be at least 1")
		@Max(value = 100, message = "Size must be 100 or fewer")
		Integer size) {

	/** Normalizes the search text like a stored plate (trimmed, single spaces); blank means "no search". */
	public VehicleSearch {
		q = q == null ? null : q.trim().replaceAll("\\s+", " ");
		if (q != null && q.isEmpty()) {
			q = null;
		}
		company = company == null || company.isBlank() ? null : company.trim();
		sort = sort == null ? "id" : sort;
		direction = direction == null ? "asc" : direction;
		page = page == null ? 0 : page;
		size = size == null ? 20 : size;
	}
}

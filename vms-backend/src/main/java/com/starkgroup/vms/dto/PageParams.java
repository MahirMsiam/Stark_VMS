package com.starkgroup.vms.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;

/** page and size for lists that have no search or sort of their own (the history tables). */
public record PageParams(
		@Min(value = 0, message = "Page must be 0 or more")
		Integer page,

		@Min(value = 1, message = "Size must be at least 1")
		@Max(value = 100, message = "Size must be 100 or fewer")
		Integer size) {

	public PageParams {
		page = page == null ? 0 : page;
		size = size == null ? 20 : size;
	}
}

package com.starkgroup.vms.dto;

import java.util.List;
import java.util.function.Function;

import org.springframework.data.domain.Page;

/** One page of a list, in our own JSON shape (Spring's Page is not a stable public contract). */
public record PageResponse<T>(List<T> items, int page, int size, long totalItems, int totalPages) {

	public static <E, T> PageResponse<T> from(Page<E> page, Function<E, T> toItem) {
		return new PageResponse<>(page.getContent().stream().map(toItem).toList(), page.getNumber(), page.getSize(),
				page.getTotalElements(), page.getTotalPages());
	}
}

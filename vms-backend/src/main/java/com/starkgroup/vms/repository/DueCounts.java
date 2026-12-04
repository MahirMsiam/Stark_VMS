package com.starkgroup.vms.repository;

/** How many dated items are already past (before today) and how many fall due from today to the "soon" limit. */
public record DueCounts(long expired, long expiringSoon) {
}

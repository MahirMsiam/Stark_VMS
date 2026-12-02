package com.starkgroup.vms.dto;

import java.util.Map;

import com.starkgroup.vms.entity.VehicleStatus;

/** Fleet totals for the list header. Every status is present, with 0 when there are none. */
public record VehicleSummary(long total, Map<VehicleStatus, Long> byStatus) {
}

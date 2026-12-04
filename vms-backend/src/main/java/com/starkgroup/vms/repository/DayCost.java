package com.starkgroup.vms.repository;

import java.math.BigDecimal;
import java.time.LocalDate;

/** Maintenance spend on one service date. */
public record DayCost(LocalDate day, BigDecimal total) {
}

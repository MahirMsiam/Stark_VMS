package com.starkgroup.vms.service;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.dto.DashboardResponse;
import com.starkgroup.vms.dto.DashboardResponse.DocumentDue;
import com.starkgroup.vms.dto.DashboardResponse.DueList;
import com.starkgroup.vms.dto.DashboardResponse.LicenceDue;
import com.starkgroup.vms.dto.DashboardResponse.MonthCost;
import com.starkgroup.vms.dto.DashboardResponse.ServiceDue;
import com.starkgroup.vms.repository.DayCost;
import com.starkgroup.vms.repository.DocumentRepository;
import com.starkgroup.vms.repository.DriverRepository;
import com.starkgroup.vms.repository.DueCounts;
import com.starkgroup.vms.repository.MaintenanceRepository;

/**
 * The fleet at a glance. Every count and list is computed by the database; "today", "soon" and the months come from
 * {@link ExpiryRules} (Asia/Dhaka). Inactive vehicles and drivers are left out of the due lists, not out of costs.
 */
@Service
@Transactional(readOnly = true)
public class DashboardService {

	static final int LIST_SIZE = 20;
	static final int MONTHS = 6;

	private final VehicleService vehicles;
	private final DocumentRepository documents;
	private final DriverRepository drivers;
	private final MaintenanceRepository maintenance;
	private final ActivityService activity;
	private final ExpiryRules expiry;

	public DashboardService(VehicleService vehicles, DocumentRepository documents, DriverRepository drivers,
			MaintenanceRepository maintenance, ActivityService activity, ExpiryRules expiry) {
		this.vehicles = vehicles;
		this.documents = documents;
		this.drivers = drivers;
		this.maintenance = maintenance;
		this.activity = activity;
		this.expiry = expiry;
	}

	public DashboardResponse load() {
		LocalDate today = expiry.today();
		LocalDate soonLimit = today.plusDays(expiry.soonDays());
		Pageable first = PageRequest.of(0, LIST_SIZE);

		var documentItems = documents.dueDocuments(soonLimit, first).stream()
				.map(d -> new DocumentDue(d.getVehicle().getId(), d.getVehicle().getVehicleNumber(), d.getId(), d.getType(),
						d.getExpiryDate(), expiry.statusOf(d.getExpiryDate())))
				.toList();
		var licenceItems = drivers.dueLicences(soonLimit, first).stream()
				.map(d -> new LicenceDue(d.getId(), d.getFullName(), d.getLicenceExpiry(), expiry.statusOf(d.getLicenceExpiry())))
				.toList();
		var serviceItems = maintenance.dueServices(soonLimit, first).stream()
				.map(m -> new ServiceDue(m.getVehicle().getId(), m.getVehicle().getVehicleNumber(), m.getId(), m.getType(),
						m.getNextServiceDue(), expiry.statusOf(m.getNextServiceDue())))
				.toList();

		return new DashboardResponse(vehicles.summary(),
				dueList(documents.countDueDocuments(today, soonLimit), documentItems),
				dueList(drivers.countDueLicences(today, soonLimit), licenceItems),
				dueList(maintenance.countDueServices(today, soonLimit), serviceItems),
				costByMonth(YearMonth.from(today)), activity.recent());
	}

	private static <T> DueList<T> dueList(DueCounts counts, List<T> items) {
		return new DueList<>(counts.expired(), counts.expiringSoon(), items);
	}

	/** The last {@value #MONTHS} calendar months up to and including this one, oldest first; empty months are 0. */
	private List<MonthCost> costByMonth(YearMonth current) {
		YearMonth oldest = current.minusMonths(MONTHS - 1);
		Map<YearMonth, BigDecimal> totals = new TreeMap<>();
		for (YearMonth month = oldest; !month.isAfter(current); month = month.plusMonths(1)) {
			totals.put(month, BigDecimal.ZERO);
		}
		for (DayCost day : maintenance.costByDay(oldest.atDay(1), current.atEndOfMonth())) {
			totals.merge(YearMonth.from(day.day()), day.total(), BigDecimal::add);
		}
		return totals.entrySet().stream()
				.map(e -> new MonthCost(e.getKey().toString(), e.getValue().setScale(2, RoundingMode.UNNECESSARY)))
				.toList();
	}
}

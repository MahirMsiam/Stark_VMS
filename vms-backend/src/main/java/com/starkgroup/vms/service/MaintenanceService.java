package com.starkgroup.vms.service;

import java.math.RoundingMode;

import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.orm.ObjectOptimisticLockingFailureException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.dto.MaintenanceHistoryResponse;
import com.starkgroup.vms.dto.MaintenanceRequest;
import com.starkgroup.vms.dto.MaintenanceResponse;
import com.starkgroup.vms.dto.PageParams;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.entity.MaintenanceRecord;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.exception.ConflictException;
import com.starkgroup.vms.exception.InvalidFieldException;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.repository.MaintenanceRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/**
 * Maintenance records of a vehicle. It never changes the vehicle itself: sending a vehicle to maintenance is an
 * ordinary vehicle update, so the status keeps one writer.
 */
@Service
@Transactional
public class MaintenanceService {

	private final MaintenanceRepository repository;
	private final VehicleRepository vehicles;
	private final ExpiryRules expiry;
	private final AuditLog audit;

	public MaintenanceService(MaintenanceRepository repository, VehicleRepository vehicles, ExpiryRules expiry,
			AuditLog audit) {
		this.repository = repository;
		this.vehicles = vehicles;
		this.expiry = expiry;
		this.audit = audit;
	}

	@Transactional(readOnly = true)
	public MaintenanceHistoryResponse history(Long vehicleId, PageParams params) {
		getVehicle(vehicleId);
		var newestFirst = Sort.by(Sort.Order.desc("serviceDate"), Sort.Order.desc("id"));
		var page = repository.findByVehicleId(vehicleId, PageRequest.of(params.page(), params.size(), newestFirst));
		var next = repository.openReminders(vehicleId).stream().findFirst()
				.map(m -> new MaintenanceHistoryResponse.NextService(m.getType(), m.getNextServiceDue(),
						expiry.statusOf(m.getNextServiceDue())))
				.orElse(null);
		return new MaintenanceHistoryResponse(PageResponse.from(page, MaintenanceResponse::from),
				repository.totalCost(vehicleId).setScale(2, RoundingMode.UNNECESSARY), next);
	}

	public MaintenanceResponse add(Long vehicleId, MaintenanceRequest request) {
		Vehicle vehicle = getVehicle(vehicleId);
		checkDates(request);
		MaintenanceRecord saved = repository.saveAndFlush(MaintenanceRecord.create(vehicle, request.serviceDate(),
				request.type(), request.cost(), request.vendor(), request.notes(), request.nextServiceDue()));
		audit.record("CREATE", "maintenance", saved.getId(), vehicleId);
		return MaintenanceResponse.from(saved);
	}

	public MaintenanceResponse update(Long vehicleId, Long recordId, MaintenanceRequest request) {
		MaintenanceRecord record = getRecord(vehicleId, recordId);
		// Checked first: a stale form must be told to reload, whatever else is wrong with it.
		if (request.version() == null || request.version() != record.getVersion()) {
			throw stale(recordId);
		}
		checkDates(request);
		record.update(request.serviceDate(), request.type(), request.cost(), request.vendor(), request.notes(),
				request.nextServiceDue());
		try {
			repository.saveAndFlush(record);
		} catch (ObjectOptimisticLockingFailureException ex) {
			throw stale(recordId);
		}
		audit.record("UPDATE", "maintenance", recordId, vehicleId);
		return MaintenanceResponse.from(record);
	}

	public void delete(Long vehicleId, Long recordId) {
		repository.delete(getRecord(vehicleId, recordId));
		audit.record("DELETE", "maintenance", recordId, vehicleId);
	}

	// ---------- helpers ----------

	private void checkDates(MaintenanceRequest request) {
		if (request.serviceDate().isAfter(expiry.today())) {
			throw new InvalidFieldException("serviceDate", "Service date cannot be in the future");
		}
		if (request.nextServiceDue() != null && !request.nextServiceDue().isAfter(request.serviceDate())) {
			throw new InvalidFieldException("nextServiceDue", "Next service must be after the service date");
		}
	}

	private Vehicle getVehicle(Long id) {
		return vehicles.findById(id).orElseThrow(() -> new ResourceNotFoundException("Vehicle " + id + " not found"));
	}

	private MaintenanceRecord getRecord(Long vehicleId, Long recordId) {
		return repository.findByIdAndVehicleId(recordId, vehicleId)
				.orElseThrow(() -> new ResourceNotFoundException("Maintenance record " + recordId + " not found"));
	}

	private static ConflictException stale(Long recordId) {
		return new ConflictException("STALE_VERSION",
				"Maintenance record " + recordId + " was changed by someone else. Reload it and try again.");
	}
}

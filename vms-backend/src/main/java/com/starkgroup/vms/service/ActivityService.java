package com.starkgroup.vms.service;

import java.util.List;

import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.starkgroup.vms.config.CurrentUser;
import com.starkgroup.vms.dto.ActivityEvent;
import com.starkgroup.vms.dto.PageParams;
import com.starkgroup.vms.dto.PageResponse;
import com.starkgroup.vms.exception.ResourceNotFoundException;
import com.starkgroup.vms.repository.AuditEventRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/** Reads the stored audit trail. Who made a change (an admin's email) is shown to admins only. */
@Service
@Transactional(readOnly = true)
public class ActivityService {

	static final int RECENT = 15;

	private final AuditEventRepository events;
	private final VehicleRepository vehicles;

	public ActivityService(AuditEventRepository events, VehicleRepository vehicles) {
		this.events = events;
		this.vehicles = vehicles;
	}

	public PageResponse<ActivityEvent> forVehicle(Long vehicleId, PageParams params) {
		if (!vehicles.existsById(vehicleId)) {
			throw new ResourceNotFoundException("Vehicle " + vehicleId + " not found");
		}
		return PageResponse.from(events.findActivityOfVehicle(vehicleId, PageRequest.of(params.page(), params.size())),
				visibleTo(CurrentUser.isAdmin()));
	}

	/** The newest events across the whole fleet, for the dashboard. */
	public List<ActivityEvent> recent() {
		return events.findRecentActivity(PageRequest.of(0, RECENT)).stream().map(visibleTo(CurrentUser.isAdmin()))
				.toList();
	}

	private static java.util.function.Function<ActivityEvent, ActivityEvent> visibleTo(boolean admin) {
		return admin ? e -> e : ActivityEvent::withoutActor;
	}
}

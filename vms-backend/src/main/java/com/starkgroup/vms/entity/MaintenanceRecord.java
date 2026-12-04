package com.starkgroup.vms.entity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.Version;

import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/** One piece of work done on a vehicle (table "maintenance_records", see V10). */
@Entity
@Table(name = "maintenance_records")
public class MaintenanceRecord {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "vehicle_id", nullable = false, updatable = false)
	private Vehicle vehicle;

	@Column(name = "service_date", nullable = false)
	private LocalDate serviceDate;

	@Enumerated(EnumType.STRING)
	@JdbcTypeCode(SqlTypes.VARCHAR)
	@Column(nullable = false, length = 20)
	private MaintenanceType type;

	@Column(nullable = false, precision = 12, scale = 2)
	private BigDecimal cost;

	@Column(nullable = false, length = 100)
	private String vendor;

	@Column(length = 1000)
	private String notes;

	@Column(name = "next_service_due")
	private LocalDate nextServiceDue;

	@Version
	private long version;

	/** For JPA only. */
	protected MaintenanceRecord() {
	}

	public static MaintenanceRecord create(Vehicle vehicle, LocalDate serviceDate, MaintenanceType type, BigDecimal cost,
			String vendor, String notes, LocalDate nextServiceDue) {
		MaintenanceRecord record = new MaintenanceRecord();
		record.vehicle = Objects.requireNonNull(vehicle, "vehicle");
		record.update(serviceDate, type, cost, vendor, notes, nextServiceDue);
		return record;
	}

	/** Replaces all details at once (PUT). The vehicle never changes: a record on the wrong vehicle is deleted. */
	public void update(LocalDate serviceDate, MaintenanceType type, BigDecimal cost, String vendor, String notes,
			LocalDate nextServiceDue) {
		this.serviceDate = Objects.requireNonNull(serviceDate, "serviceDate");
		this.type = Objects.requireNonNull(type, "type");
		this.cost = Objects.requireNonNull(cost, "cost").setScale(2);
		this.vendor = Objects.requireNonNull(vendor, "vendor");
		this.notes = notes;
		this.nextServiceDue = nextServiceDue;
	}

	public Long getId() { return id; }
	public Vehicle getVehicle() { return vehicle; }
	public LocalDate getServiceDate() { return serviceDate; }
	public MaintenanceType getType() { return type; }
	public BigDecimal getCost() { return cost; }
	public String getVendor() { return vendor; }
	public String getNotes() { return notes; }
	public LocalDate getNextServiceDue() { return nextServiceDue; }
	public long getVersion() { return version; }
}

package com.starkgroup.vms.entity;

import java.time.Instant;
import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/**
 * One line of the assignment history (table "vehicle_assignments", see V9). Append-only: a row is opened when a driver
 * is assigned and closed (never deleted) when they are changed or unassigned. A row with no end is the current one.
 */
@Entity
@Table(name = "vehicle_assignments")
public class VehicleAssignment {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "vehicle_id", nullable = false)
	private Vehicle vehicle;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "driver_id", nullable = false)
	private Driver driver;

	// TIMESTAMP (not Hibernate's default zoned type) so the column is a plain DATETIME(6) on MySQL, TiDB and H2;
	// hibernate.jdbc.time_zone=UTC makes the stored value UTC (see application.properties).
	@JdbcTypeCode(SqlTypes.TIMESTAMP)
	@Column(name = "assigned_at", nullable = false)
	private Instant assignedAt;

	@JdbcTypeCode(SqlTypes.TIMESTAMP)
	@Column(name = "ended_at")
	private Instant endedAt;

	@Column(name = "assigned_by", nullable = false, length = 254)
	private String assignedBy;

	@Column(name = "ended_by", length = 254)
	private String endedBy;

	/** For JPA only. */
	protected VehicleAssignment() {
	}

	public static VehicleAssignment open(Vehicle vehicle, Driver driver, Instant at, String by) {
		VehicleAssignment a = new VehicleAssignment();
		a.vehicle = Objects.requireNonNull(vehicle, "vehicle");
		a.driver = Objects.requireNonNull(driver, "driver");
		a.assignedAt = Objects.requireNonNull(at, "at");
		a.assignedBy = Objects.requireNonNull(by, "by");
		return a;
	}

	public void close(Instant at, String by) {
		this.endedAt = Objects.requireNonNull(at, "at");
		this.endedBy = Objects.requireNonNull(by, "by");
	}

	public Long getId() { return id; }
	public Vehicle getVehicle() { return vehicle; }
	public Driver getDriver() { return driver; }
	public Instant getAssignedAt() { return assignedAt; }
	public Instant getEndedAt() { return endedAt; }
	public String getAssignedBy() { return assignedBy; }
	public String getEndedBy() { return endedBy; }
}

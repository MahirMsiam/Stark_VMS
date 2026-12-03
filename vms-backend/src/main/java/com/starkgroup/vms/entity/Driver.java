package com.starkgroup.vms.entity;

import java.time.LocalDate;
import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;

import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/** A driver (table "drivers", see V8__create_drivers.sql). Holds personal data: never log or audit its fields. */
@Entity
@Table(name = "drivers")
public class Driver {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(name = "full_name", nullable = false, length = 100)
	private String fullName;

	@Column(nullable = false, length = 20)
	private String phone;

	@Column(name = "licence_number", nullable = false, unique = true, length = 30)
	private String licenceNumber;

	@Column(name = "licence_expiry", nullable = false)
	private LocalDate licenceExpiry;

	@Enumerated(EnumType.STRING)
	@JdbcTypeCode(SqlTypes.VARCHAR)
	@Column(nullable = false, length = 20)
	private DriverStatus status;

	@Column(length = 200)
	private String address;

	/** Optimistic lock, same idea as Vehicle.version. */
	@Version
	private long version;

	/** For JPA only. Application code uses {@link #create}. */
	protected Driver() {
	}

	public static Driver create(String fullName, String phone, String licenceNumber, LocalDate licenceExpiry,
			DriverStatus status, String address) {
		Driver driver = new Driver();
		driver.update(fullName, phone, licenceNumber, licenceExpiry, status, address);
		return driver;
	}

	/** Replaces all details at once (PUT semantics). */
	public void update(String fullName, String phone, String licenceNumber, LocalDate licenceExpiry,
			DriverStatus status, String address) {
		this.fullName = Objects.requireNonNull(fullName, "fullName");
		this.phone = Objects.requireNonNull(phone, "phone");
		this.licenceNumber = Objects.requireNonNull(licenceNumber, "licenceNumber");
		this.licenceExpiry = Objects.requireNonNull(licenceExpiry, "licenceExpiry");
		this.status = Objects.requireNonNull(status, "status");
		this.address = address;
	}

	public Long getId() { return id; }
	public String getFullName() { return fullName; }
	public String getPhone() { return phone; }
	public String getLicenceNumber() { return licenceNumber; }
	public LocalDate getLicenceExpiry() { return licenceExpiry; }
	public DriverStatus getStatus() { return status; }
	public String getAddress() { return address; }
	public long getVersion() { return version; }
}

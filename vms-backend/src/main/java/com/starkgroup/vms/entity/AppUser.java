package com.starkgroup.vms.entity;

import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

/** A user who can sign in (table "users", see V2__create_users.sql). Holds only a password hash. */
@Entity
@Table(name = "users")
public class AppUser {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, unique = true, length = 254)
	private String email;

	@Column(name = "password_hash", nullable = false, length = 100)
	private String passwordHash;

	@Enumerated(EnumType.STRING)
	@JdbcTypeCode(SqlTypes.VARCHAR)
	@Column(nullable = false, length = 20)
	private Role role;

	/** For JPA only. */
	protected AppUser() {
	}

	/** Factory method: callers must pass an already-hashed password. */
	public static AppUser create(String email, String passwordHash, Role role) {
		AppUser user = new AppUser();
		user.email = Objects.requireNonNull(email, "email");
		user.passwordHash = Objects.requireNonNull(passwordHash, "passwordHash");
		user.role = Objects.requireNonNull(role, "role");
		return user;
	}

	public Long getId() { return id; }
	public String getEmail() { return email; }
	public String getPasswordHash() { return passwordHash; }
	public Role getRole() { return role; }
}

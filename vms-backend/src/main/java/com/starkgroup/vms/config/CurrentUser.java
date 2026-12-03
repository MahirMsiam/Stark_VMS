package com.starkgroup.vms.config;

import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;

/** Who is calling, taken from the verified token only (never from a request parameter). */
public final class CurrentUser {

	private CurrentUser() {
	}

	/** The signed-in user's email (the token's subject), for audit trails. "anonymous" when there is none. */
	public static String name() {
		Authentication auth = SecurityContextHolder.getContext().getAuthentication();
		return auth == null ? "anonymous" : auth.getName();
	}

	/** Fails securely: with no authentication at all, the caller is not an admin. */
	public static boolean isAdmin() {
		Authentication auth = SecurityContextHolder.getContext().getAuthentication();
		return auth != null && auth.getAuthorities().stream().anyMatch(a -> "ROLE_ADMIN".equals(a.getAuthority()));
	}
}

package com.starkgroup.vms.service;

import java.util.List;
import java.util.Locale;

import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.stereotype.Service;

import com.starkgroup.vms.dto.LoginRequest;
import com.starkgroup.vms.dto.LoginResponse;

/**
 * Login use case: check the password (Spring Security, BCrypt) and issue a token.
 * Wrong email and wrong password fail the same way (AuthenticationException -> 401),
 * so callers can't find out which emails exist. Repeated failures get throttled (429).
 */
@Service
public class AuthService {

	private final AuthenticationManager authenticationManager;
	private final TokenService tokenService;
	private final LoginThrottle throttle;

	public AuthService(AuthenticationManager authenticationManager, TokenService tokenService,
			LoginThrottle throttle) {
		this.authenticationManager = authenticationManager;
		this.tokenService = tokenService;
		this.throttle = throttle;
	}

	/** @param clientAddress who is calling; used for throttling only, never stored */
	public LoginResponse login(LoginRequest request, String clientAddress) {
		String email = request.email().trim().toLowerCase(Locale.ROOT);
		throttle.check(clientAddress, email);
		Authentication authentication;
		try {
			authentication = authenticationManager.authenticate(
					UsernamePasswordAuthenticationToken.unauthenticated(email, request.password()));
		} catch (AuthenticationException ex) {
			throttle.recordFailure(clientAddress, email);
			throw ex;
		}
		throttle.recordSuccess(clientAddress, email);
		List<String> roles = authentication.getAuthorities().stream()
				.map(a -> a.getAuthority().replaceFirst("^ROLE_", "")).toList();
		TokenService.IssuedToken token = tokenService.issue(authentication.getName(), roles);
		return new LoginResponse(token.value(), "Bearer", token.expiresAt(), authentication.getName());
	}
}

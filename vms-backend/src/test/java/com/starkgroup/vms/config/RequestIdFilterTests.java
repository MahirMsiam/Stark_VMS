package com.starkgroup.vms.config;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.slf4j.MDC;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

class RequestIdFilterTests {

	private final RequestIdFilter filter = new RequestIdFilter();

	private String run(String suppliedId) throws Exception {
		MockHttpServletRequest request = new MockHttpServletRequest();
		if (suppliedId != null) {
			request.addHeader(RequestIdFilter.HEADER, suppliedId);
		}
		MockHttpServletResponse response = new MockHttpServletResponse();
		String[] seenInLogs = new String[1];
		filter.doFilter(request, response, new MockFilterChain() {
			@Override
			public void doFilter(jakarta.servlet.ServletRequest req, jakarta.servlet.ServletResponse res) {
				seenInLogs[0] = MDC.get(RequestIdFilter.MDC_KEY);
			}
		});
		assertThat(seenInLogs[0]).isEqualTo(response.getHeader(RequestIdFilter.HEADER));
		assertThat(MDC.get(RequestIdFilter.MDC_KEY)).isNull(); // never leaks into the next request on this thread
		return response.getHeader(RequestIdFilter.HEADER);
	}

	@Test
	void reusesAPlainCallerId() throws Exception {
		assertThat(run("abc-123")).isEqualTo("abc-123");
	}

	@Test
	void replacesMissingOrUnsafeIds() throws Exception {
		assertThat(run(null)).hasSize(36);
		assertThat(run("bad\nid=forged")).hasSize(36).doesNotContain("forged");
	}
}

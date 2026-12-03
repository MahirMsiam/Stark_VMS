package com.starkgroup.vms.validation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowableOfType;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;

import org.junit.jupiter.api.Test;

import com.starkgroup.vms.exception.InvalidFieldException;

/** The upload gate: extension, claimed type and first bytes must agree, and names are never paths. */
class UploadedFileTests {

	private static final byte[] PDF = "%PDF-1.7 test".getBytes(StandardCharsets.US_ASCII);
	private static final byte[] JPEG = { (byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0, 1, 2 };
	private static final byte[] PNG = { (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0 };
	private static final int LIMIT = 5 * 1024 * 1024;

	@Test
	void acceptsPdfJpegAndPng() {
		assertThat(UploadedFile.checked("SCAN.PDF", "application/pdf", PDF).contentType()).isEqualTo("application/pdf");
		assertThat(UploadedFile.checked("a.jpg", "image/jpeg", JPEG).contentType()).isEqualTo("image/jpeg");
		assertThat(UploadedFile.checked("a.jpeg", "IMAGE/JPEG", JPEG).contentType()).isEqualTo("image/jpeg");
		assertThat(UploadedFile.checked("a.png", "image/png", PNG).content()).isEqualTo(PNG);
	}

	@Test
	void refusesWhenExtensionTypeAndBytesDisagree() {
		refused("a.jpg", "image/jpeg", PNG);
		refused("a.pdf", "application/pdf", "just text".getBytes(StandardCharsets.US_ASCII));
		refused("a.pdf", "text/html", PDF);
		refused("a.pdf", null, PDF);
		refused("a.exe", "application/pdf", PDF);
		refused("scan", "application/pdf", PDF);
		refused(null, "application/pdf", PDF);
		refused("a.pdf", "application/pdf", new byte[0]);
		refused("a.pdf", "application/pdf", Arrays.copyOf(PDF, 3));
	}

	@Test
	void acceptsExactly5MiBAndRefusesOneByteMore() {
		assertThat(UploadedFile.checked("big.pdf", "application/pdf", Arrays.copyOf(PDF, LIMIT)).content())
				.hasSize(LIMIT);
		refused("big.pdf", "application/pdf", Arrays.copyOf(PDF, LIMIT + 1));
	}

	@Test
	void cleansFileNames() {
		assertThat(name("../../etc/passwd.pdf")).isEqualTo("passwd.pdf");
		assertThat(name("C:\\x\\a.pdf")).isEqualTo("a.pdf");
		assertThat(name("a\r\nb\u0000c\"d.pdf")).isEqualTo("a__b_c_d.pdf");
		assertThat(name("বীমা.pdf")).isEqualTo("বীমা.pdf");
		assertThat(name("x".repeat(300) + ".pdf")).hasSize(100).endsWith(".pdf");
		assertThat(name("x".repeat(95) + "\uD835\uDD38".repeat(5) + ".pdf").chars()
				.filter(c -> Character.isSurrogate((char) c)).count() % 2).isZero();
		assertThat(name(".pdf")).isEqualTo("document.pdf");
	}

	private static String name(String original) {
		return UploadedFile.checked(original, "application/pdf", PDF).fileName();
	}

	private static void refused(String name, String type, byte[] content) {
		InvalidFieldException refusal = catchThrowableOfType(InvalidFieldException.class,
				() -> UploadedFile.checked(name, type, content));
		assertThat(refusal).as("%s as %s", name, type).isNotNull();
		assertThat(refusal.getField()).isEqualTo("file");
	}
}

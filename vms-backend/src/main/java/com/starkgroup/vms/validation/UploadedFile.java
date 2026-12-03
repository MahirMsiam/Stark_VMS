package com.starkgroup.vms.validation;

import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;

import com.starkgroup.vms.exception.InvalidFieldException;

/**
 * A file that passed the upload gate. The extension, the type the browser claims and the file's first bytes must all
 * agree on one allowed type. The name is only ever a label (never a path on this server); it is cleaned so it is safe
 * to show and to put in a download header.
 */
public record UploadedFile(String fileName, String contentType, byte[] content) {

	/** 5 MiB: one row must stay under TiDB's 6 MiB default limit. */
	public static final int MAX_BYTES = 5 * 1024 * 1024;

	private static final int MAX_NAME = 100;
	private static final String ALLOWED = "Only PDF, JPEG and PNG files are allowed";
	private static final Pattern UNSAFE = Pattern.compile("[^\\p{L}\\p{M}\\p{N} ._()-]");

	private enum Kind {
		PDF("application/pdf", new byte[] { '%', 'P', 'D', 'F', '-' }, "pdf"),
		JPEG("image/jpeg", new byte[] { (byte) 0xFF, (byte) 0xD8, (byte) 0xFF }, "jpg", "jpeg"),
		PNG("image/png", new byte[] { (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A }, "png");

		private final String contentType;
		private final byte[] signature;
		private final List<String> extensions;

		Kind(String contentType, byte[] signature, String... extensions) {
			this.contentType = contentType;
			this.signature = signature;
			this.extensions = List.of(extensions);
		}

		private boolean startsLike(byte[] content) {
			return content.length >= signature.length
					&& Arrays.equals(content, 0, signature.length, signature, 0, signature.length);
		}
	}

	public static UploadedFile checked(String originalName, String claimedType, byte[] content) {
		if (content.length == 0) {
			throw refused("The file is empty");
		}
		if (content.length > MAX_BYTES) {
			throw refused("The file must be 5 MB or smaller");
		}
		String name = cleanName(originalName);
		String extension = name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
		for (Kind kind : Kind.values()) {
			if (name.contains(".") && kind.extensions.contains(extension)
					&& kind.contentType.equalsIgnoreCase(claimedType) && kind.startsLike(content)) {
				return new UploadedFile(name, kind.contentType, content);
			}
		}
		throw refused(ALLOWED);
	}

	/** The last path segment, unsafe characters replaced, at most 100 characters with the extension kept. */
	private static String cleanName(String original) {
		String name = original == null ? "" : original;
		name = name.substring(Math.max(name.lastIndexOf('/'), name.lastIndexOf('\\')) + 1);
		name = UNSAFE.matcher(name).replaceAll("_");
		int dot = name.lastIndexOf('.');
		if (dot < 0 || name.length() - dot > 10) {
			throw refused(ALLOWED);
		}
		String base = name.substring(0, dot).replaceAll("^[. ]+", "");
		String extension = name.substring(dot);
		int room = MAX_NAME - extension.length();
		if (base.length() > room) {
			// Never cut a character that takes two Java chars in half.
			base = base.substring(0, Character.isHighSurrogate(base.charAt(room - 1)) ? room - 1 : room);
		}
		return (base.isEmpty() ? "document" : base) + extension;
	}

	private static InvalidFieldException refused(String message) {
		return new InvalidFieldException("file", message);
	}
}

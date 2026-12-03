package com.starkgroup.vms.entity;

import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Lob;
import jakarta.persistence.PostLoad;
import jakarta.persistence.PostPersist;
import jakarta.persistence.Table;
import jakarta.persistence.Transient;

import org.springframework.data.domain.Persistable;

/**
 * The bytes of one document (table "document_files"). Deliberately no JPA relation to {@link VehicleDocument}, so
 * nothing loads a file by accident. The id is the document's id.
 */
@Entity
@Table(name = "document_files")
public class DocumentFile implements Persistable<Long> {

	@Id
	@Column(name = "document_id")
	private Long documentId;

	@Lob
	@Column(nullable = false, columnDefinition = "MEDIUMBLOB")
	private byte[] content;

	/** The id is assigned, not generated: without this, saving would first SELECT the row. */
	@Transient
	private boolean isNew = true;

	/** For JPA only. */
	protected DocumentFile() {
	}

	public DocumentFile(Long documentId, byte[] content) {
		this.documentId = Objects.requireNonNull(documentId, "documentId");
		this.content = Objects.requireNonNull(content, "content");
	}

	@PostLoad
	@PostPersist
	private void markStored() {
		isNew = false;
	}

	@Override
	public Long getId() { return documentId; }
	@Override
	public boolean isNew() { return isNew; }
	public byte[] getContent() { return content; }
}

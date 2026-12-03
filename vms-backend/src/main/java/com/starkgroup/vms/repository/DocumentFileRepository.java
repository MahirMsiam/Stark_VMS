package com.starkgroup.vms.repository;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.starkgroup.vms.entity.DocumentFile;

public interface DocumentFileRepository extends JpaRepository<DocumentFile, Long> {

	/** Deletes without loading the file first (deleteById would read up to 5 MiB just to remove it). */
	@Modifying
	@Query("delete from DocumentFile f where f.documentId = :documentId")
	void deleteFile(@Param("documentId") Long documentId);
}

-- Vehicle documents. The file bytes sit in their own table so that listing never reads them. No CHECK constraints
-- (see V10). A file is at most 5 MiB: TiDB limits one row to 6 MiB by default.
CREATE TABLE vehicle_documents (
    id              BIGINT       NOT NULL AUTO_INCREMENT,
    vehicle_id      BIGINT       NOT NULL,
    type            VARCHAR(20)  NOT NULL,
    document_number VARCHAR(50)  NULL,
    issue_date      DATE         NULL,
    expiry_date     DATE         NULL,
    file_name       VARCHAR(100) NOT NULL,
    content_type    VARCHAR(20)  NOT NULL,
    size_bytes      INT          NOT NULL,
    uploaded_at     DATETIME(6)  NOT NULL,
    CONSTRAINT pk_vehicle_documents PRIMARY KEY (id),
    CONSTRAINT fk_document_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
);
CREATE INDEX ix_documents_vehicle ON vehicle_documents (vehicle_id, type, expiry_date);

CREATE TABLE document_files (
    document_id BIGINT     NOT NULL,
    content     MEDIUMBLOB NOT NULL,
    CONSTRAINT pk_document_files PRIMARY KEY (document_id),
    CONSTRAINT fk_file_document FOREIGN KEY (document_id) REFERENCES vehicle_documents (id)
);

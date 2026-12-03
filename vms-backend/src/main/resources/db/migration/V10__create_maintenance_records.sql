-- Work done on a vehicle. Money is DECIMAL (never floating point). No CHECK constraints: TiDB can accept and silently
-- ignore them, so every rule is enforced by the application.
CREATE TABLE maintenance_records (
    id               BIGINT        NOT NULL AUTO_INCREMENT,
    vehicle_id       BIGINT        NOT NULL,
    service_date     DATE          NOT NULL,
    type             VARCHAR(20)   NOT NULL,
    cost             DECIMAL(12,2) NOT NULL,
    vendor           VARCHAR(100)  NOT NULL,
    notes            VARCHAR(1000) NULL,
    next_service_due DATE          NULL,
    version          BIGINT        NOT NULL DEFAULT 0,
    CONSTRAINT pk_maintenance_records PRIMARY KEY (id),
    CONSTRAINT fk_maintenance_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
);
CREATE INDEX ix_maintenance_vehicle ON maintenance_records (vehicle_id, service_date);

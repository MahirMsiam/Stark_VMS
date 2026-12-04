-- Who changed what, when: one row per data change and per document download, written in the same transaction as the
-- change. Ids only, never record contents. No foreign keys: a vehicle's own CREATE event must not stop it from being
-- deleted, and events outlive what they describe. Sort by occurred_at, not id: TiDB hands out ids in batches.
CREATE TABLE audit_events (
    id          BIGINT       NOT NULL AUTO_INCREMENT,
    occurred_at DATETIME(6)  NOT NULL,
    actor       VARCHAR(255) NOT NULL,
    action      VARCHAR(20)  NOT NULL,
    entity      VARCHAR(20)  NOT NULL,
    entity_id   BIGINT       NOT NULL,
    vehicle_id  BIGINT       NULL,
    CONSTRAINT pk_audit_events PRIMARY KEY (id)
);
CREATE INDEX ix_audit_vehicle ON audit_events (vehicle_id, occurred_at);
CREATE INDEX ix_audit_time ON audit_events (occurred_at);

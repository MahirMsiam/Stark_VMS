-- Who drives a vehicle now: vehicles.driver_id (the single source of truth). The UNIQUE key means the database itself
-- guarantees one driver per vehicle AND one vehicle per driver (several NULLs are allowed). Separate statements: TiDB
-- does not allow several of these schema changes in one ALTER.
ALTER TABLE vehicles ADD COLUMN driver_id BIGINT NULL;
ALTER TABLE vehicles ADD CONSTRAINT uk_vehicles_driver_id UNIQUE (driver_id);
ALTER TABLE vehicles ADD CONSTRAINT fk_vehicles_driver FOREIGN KEY (driver_id) REFERENCES drivers (id);

-- Who drove what, and when: an append-only log written only by AssignmentService, in the same transaction as the change
-- to vehicles.driver_id. Times are UTC. A row with ended_at NULL is the current assignment.
CREATE TABLE vehicle_assignments (
    id          BIGINT       NOT NULL AUTO_INCREMENT,
    vehicle_id  BIGINT       NOT NULL,
    driver_id   BIGINT       NOT NULL,
    assigned_at DATETIME(6)  NOT NULL,
    ended_at    DATETIME(6)  NULL,
    assigned_by VARCHAR(254) NOT NULL,
    ended_by    VARCHAR(254) NULL,
    CONSTRAINT pk_vehicle_assignments PRIMARY KEY (id),
    CONSTRAINT fk_assignments_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles (id),
    CONSTRAINT fk_assignments_driver FOREIGN KEY (driver_id) REFERENCES drivers (id)
);
CREATE INDEX ix_assignments_vehicle ON vehicle_assignments (vehicle_id, assigned_at);
CREATE INDEX ix_assignments_driver ON vehicle_assignments (driver_id, assigned_at);

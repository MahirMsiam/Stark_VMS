-- Drivers. National ID is deliberately not stored. Works on MySQL 8, TiDB and H2.
CREATE TABLE drivers (
    id             BIGINT       NOT NULL AUTO_INCREMENT,
    full_name      VARCHAR(100) NOT NULL,
    phone          VARCHAR(20)  NOT NULL, -- stored normalized: optional +, then digits only
    licence_number VARCHAR(30)  NOT NULL, -- stored normalized: upper case, no spaces
    licence_expiry DATE         NOT NULL,
    status         VARCHAR(20)  NOT NULL, -- DriverStatus enum name
    address        VARCHAR(200) NULL,
    version        BIGINT       NOT NULL DEFAULT 0,
    CONSTRAINT pk_drivers PRIMARY KEY (id),
    CONSTRAINT uk_drivers_licence_number UNIQUE (licence_number)
);
CREATE INDEX ix_drivers_status ON drivers (status);
CREATE INDEX ix_drivers_licence_expiry ON drivers (licence_expiry);

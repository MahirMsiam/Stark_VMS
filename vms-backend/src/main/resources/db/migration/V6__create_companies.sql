-- The companies a vehicle can belong to: one list for the register form and for validation.
CREATE TABLE companies (
    id   BIGINT       NOT NULL AUTO_INCREMENT,
    name VARCHAR(100) NOT NULL, -- same type and length as vehicles.company, which the foreign key below needs
    CONSTRAINT pk_companies PRIMARY KEY (id),
    CONSTRAINT uk_companies_name UNIQUE (name)
);

-- The group companies that were hard-coded in the Flutter app. Adding one later = a new migration.
INSERT INTO companies (name) VALUES ('Stark Construction'), ('Stark Energy'), ('Stark Logistics'), ('Stark Motors');

-- Keep every company name already used by a vehicle (data from before this list existed), or the key below would fail.
INSERT INTO companies (name) SELECT DISTINCT company FROM vehicles WHERE company NOT IN (SELECT name FROM companies);

ALTER TABLE vehicles ADD CONSTRAINT fk_vehicles_company FOREIGN KEY (company) REFERENCES companies (name);

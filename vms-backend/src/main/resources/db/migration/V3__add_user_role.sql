-- Every account that exists before roles were introduced was an admin; keep that.
ALTER TABLE users ADD COLUMN role VARCHAR(20) NOT NULL DEFAULT 'ADMIN'; -- Role enum name

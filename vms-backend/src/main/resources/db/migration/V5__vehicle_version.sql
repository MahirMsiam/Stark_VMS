-- Optimistic locking: every update bumps the version, and an update made from an older version is refused.
-- Existing rows start at 0.
ALTER TABLE vehicles ADD COLUMN version BIGINT NOT NULL DEFAULT 0;

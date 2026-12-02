-- AVAILABLE and IN_USE are merged into ACTIVE. This is lossy: the two cannot be split apart again,
-- so take a database backup before running it against real data. "In use" will come from driver assignment.
UPDATE vehicles SET status = 'ACTIVE' WHERE status IN ('AVAILABLE', 'IN_USE');

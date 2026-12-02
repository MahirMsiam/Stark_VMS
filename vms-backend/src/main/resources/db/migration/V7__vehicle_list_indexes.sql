-- The list filters on status and type and the summary counts per status. (company is indexed by its foreign key;
-- search is a "contains" match, which no ordinary index can serve, so it scans: fine for a few thousand vehicles.)
CREATE INDEX ix_vehicles_status ON vehicles (status);
CREATE INDEX ix_vehicles_type ON vehicles (type);

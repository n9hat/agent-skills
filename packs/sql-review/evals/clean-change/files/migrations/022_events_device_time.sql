-- no-transaction
CREATE INDEX CONCURRENTLY IF NOT EXISTS events_device_time_idx
    ON events (device_id, time DESC, id DESC);

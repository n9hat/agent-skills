CREATE TABLE events (
    id        bigserial PRIMARY KEY,
    device_id bigint      NOT NULL,
    time      timestamptz NOT NULL,
    kind      text        NOT NULL,
    detail    jsonb
);

CREATE TABLE devices (
    id        bigserial PRIMARY KEY,
    tenant_id integer     NOT NULL,
    name      text        NOT NULL,
    last_seen timestamptz
);
CREATE INDEX devices_tenant_name_idx ON devices (tenant_id, name);

-- Sales channel per order, longer notes, a date index for reporting, and the clearer column name.
ALTER TABLE orders
    ADD COLUMN channel VARCHAR(20) NOT NULL DEFAULT 'web',
    MODIFY COLUMN note TEXT NULL;

CREATE INDEX orders_created_at_idx ON orders (created_at);

ALTER TABLE orders RENAME COLUMN status TO state;

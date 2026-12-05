-- Reporting by date, a region per order, the clearer column name, and the missing FK.
CREATE INDEX orders_created_at_idx ON orders (created_at);

ALTER TABLE orders ADD COLUMN region text NOT NULL;

ALTER TABLE orders RENAME COLUMN status TO state;

ALTER TABLE orders
    ADD CONSTRAINT orders_customer_fk FOREIGN KEY (customer_id) REFERENCES customers (id);

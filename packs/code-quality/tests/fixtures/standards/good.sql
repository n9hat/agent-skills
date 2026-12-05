SELECT
    o.id AS order_id,
    c.email AS customer_email
FROM orders AS o
INNER JOIN customers AS c ON o.customer_id = c.id
WHERE o.total >= 0

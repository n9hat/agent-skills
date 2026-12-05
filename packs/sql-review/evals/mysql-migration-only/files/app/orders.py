"""Order queries (unchanged in this change)."""
from sqlalchemy import text


def open_orders(conn, customer_id: int):
    return conn.execute(
        text("SELECT id, status, total FROM orders WHERE customer_id = :c AND status = 'open'"),
        {"c": customer_id},
    ).all()

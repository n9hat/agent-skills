"""Order writes and reads (updated in this change for the new columns)."""
from sqlalchemy import text


def create_order(conn, customer_id: int, total: float, region: str):
    return conn.execute(
        text(
            "INSERT INTO orders (customer_id, state, total, region) "
            "VALUES (:c, 'new', :t, :r) RETURNING id"
        ),
        {"c": customer_id, "t": total, "r": region},
    ).scalar()


def orders_between(conn, start, end):
    return conn.execute(
        text(
            "SELECT id, customer_id, state, total, region FROM orders "
            "WHERE created_at >= :s AND created_at < :e ORDER BY created_at LIMIT 1000"
        ),
        {"s": start, "e": end},
    ).all()

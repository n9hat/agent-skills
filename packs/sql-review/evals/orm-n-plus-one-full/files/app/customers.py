"""Customer dashboard queries (new in this change)."""
from sqlalchemy import text


def find_user_by_email(conn, email: str):
    # Login and invite flows: emails are matched case-insensitively.
    return conn.execute(
        text("SELECT id, tenant_id, email FROM users WHERE lower(email) = lower(:email)"),
        {"email": email},
    ).first()


def recent_customers_with_totals(conn, tenant_id: int):
    # Dashboard "Customers" card: the 200 newest customers and what each has spent.
    users = conn.execute(
        text(
            "SELECT id, email FROM users WHERE tenant_id = :t "
            "ORDER BY created_at DESC LIMIT 200"
        ),
        {"t": tenant_id},
    ).all()
    result = []
    for user in users:
        total = conn.execute(
            text("SELECT coalesce(sum(total), 0) FROM orders WHERE user_id = :u"),
            {"u": user.id},
        ).scalar()
        result.append({"email": user.email, "total": float(total)})
    return result

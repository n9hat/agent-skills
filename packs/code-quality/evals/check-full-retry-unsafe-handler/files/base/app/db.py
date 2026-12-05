"""db.py: payment records in SQLite. Repository functions; callers never see SQL."""
import sqlite3

DB_PATH = "payments.db"


def connect():
    conn = sqlite3.connect(DB_PATH)
    conn.execute(
        "CREATE TABLE IF NOT EXISTS payments (id INTEGER PRIMARY KEY, order_id TEXT NOT NULL,"
        " amount_cents INTEGER NOT NULL, charge_id TEXT NOT NULL)"
    )
    return conn


def insert_payment(order_id, amount_cents, charge_id):
    with connect() as conn:
        conn.execute(
            "INSERT INTO payments (order_id, amount_cents, charge_id) VALUES (?, ?, ?)",
            (order_id, amount_cents, charge_id),
        )

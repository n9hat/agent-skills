# code-quality standards 1.0.0 · example
"""Index orders.paid_at without blocking writes.

Revision ID: 0003
Revises: 0002
"""

from alembic import op

revision = "0003"
down_revision = "0002"


def _lock_wait() -> None:
    """MySQL and MariaDB: wait at most 5 s for the online build's metadata lock."""
    if op.get_context().dialect.name in ("mysql", "mariadb"):
        op.execute("SET SESSION lock_wait_timeout = 5")  # for the rest of the run


def upgrade() -> None:
    """Build the index on its own, outside a transaction.

    Postgres builds an index CONCURRENTLY only outside a transaction, so this step is a
    migration of its own. A failed or cancelled build leaves an invalid index behind:
    dropping it first makes a re-run safe; check ``pg_index.indisvalid`` afterwards.
    MySQL (InnoDB) builds the index online without this.
    """
    with op.get_context().autocommit_block():
        _lock_wait()
        if op.get_context().dialect.name == "postgresql":
            op.execute("DROP INDEX CONCURRENTLY IF EXISTS ix_orders_paid_at")
        op.create_index(
            op.f("ix_orders_paid_at"),
            "orders",
            ["paid_at"],
            postgresql_concurrently=True,
        )


def downgrade() -> None:
    """Undo upgrade() without blocking writes."""
    with op.get_context().autocommit_block():
        _lock_wait()
        op.drop_index(
            op.f("ix_orders_paid_at"),
            table_name="orders",
            postgresql_concurrently=True,
        )

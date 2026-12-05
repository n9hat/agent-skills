# code-quality standards 1.0.0 · example
"""Add orders.paid_at.

Revision ID: 0002
Revises: 0001
"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import mysql

revision = "0002"
down_revision = "0001"


def _lock_timeout() -> None:
    """Wait at most 5 s for the table lock: fail fast, and retry later.

    While it waits, every query on the table queues behind it. ``op.get_context()`` also
    works for ``alembic upgrade --sql``, where there is no connection.
    """
    dialect = op.get_context().dialect.name
    if dialect == "postgresql":
        op.execute("SET LOCAL lock_timeout = '5s'")
    elif dialect in ("mysql", "mariadb"):
        op.execute("SET SESSION lock_wait_timeout = 5")  # for the rest of the run


def upgrade() -> None:
    """Expand step: a nullable column, so code already running keeps working."""
    _lock_timeout()
    # The model's type: DATETIME(6) on MySQL and MariaDB, so autogenerate agrees.
    paid_at_type = sa.DateTime(timezone=True).with_variant(
        mysql.DATETIME(fsp=6), "mysql", "mariadb"
    )
    paid_at = sa.Column("paid_at", paid_at_type, nullable=True)
    op.add_column("orders", paid_at)


def downgrade() -> None:
    """Undo upgrade() exactly."""
    _lock_timeout()
    op.drop_column("orders", "paid_at")

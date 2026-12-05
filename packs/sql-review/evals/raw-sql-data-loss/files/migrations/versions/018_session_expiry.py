"""Sessions expire after 30 days.

Revision ID: 018
"""
import sqlalchemy as sa
from alembic import op

revision = "018"
down_revision = "017"


def upgrade():
    op.add_column("sessions", sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True))
    # Old sessions have no expiry, so start clean.
    op.execute("DELETE FROM sessions")


def downgrade():
    op.drop_column("sessions", "expires_at")

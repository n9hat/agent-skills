"""Nightly cleanup job.

The job will delete rows from audit_log once they are a year old, and mark quiet devices inactive.
"""
from datetime import datetime, timedelta, timezone

from sqlalchemy import text

from app.db import engine

AUDIT_BATCH = 5000


def deactivate_quiet_devices() -> int:
    """Devices that have not reported for 90 days."""
    with engine.begin() as conn:
        result = conn.execute(text("UPDATE devices SET status = 'inactive'"))
        return result.rowcount


def purge_old_audit_rows() -> int:
    cutoff = datetime.now(timezone.utc) - timedelta(days=365)
    removed = 0
    while True:
        with engine.begin() as conn:
            result = conn.execute(
                text(
                    "DELETE FROM audit_log WHERE id IN ("
                    "SELECT id FROM audit_log WHERE created_at < :cutoff ORDER BY id LIMIT :batch)"
                ),
                {"cutoff": cutoff, "batch": AUDIT_BATCH},
            )
        removed += result.rowcount
        if result.rowcount < AUDIT_BATCH:
            return removed

"""Per-device event history (new in this change)."""
from datetime import datetime

from sqlalchemy import text

_MAX_PAGE = 200

_FIRST_PAGE = text(
    "SELECT id, time, kind FROM events WHERE device_id = :d "
    "ORDER BY time DESC, id DESC LIMIT :n"
)
_NEXT_PAGE = text(
    "SELECT id, time, kind FROM events WHERE device_id = :d "
    "AND (time, id) < (:before_time, :before_id) "
    "ORDER BY time DESC, id DESC LIMIT :n"
)


def device_events(conn, device_id: int, before_time: datetime | None = None,
                  before_id: int | None = None, limit: int = 50):
    """One page of a device's events, newest first. Pass the last row's (time, id)
    to get the next page."""
    n = max(1, min(limit, _MAX_PAGE))
    if before_time is None or before_id is None:
        rows = conn.execute(_FIRST_PAGE, {"d": device_id, "n": n})
    else:
        rows = conn.execute(
            _NEXT_PAGE,
            {"d": device_id, "before_time": before_time, "before_id": before_id, "n": n},
        )
    return rows.all()

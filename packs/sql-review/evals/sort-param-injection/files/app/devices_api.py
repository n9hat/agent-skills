"""Device list endpoint (new in this change)."""
from fastapi import APIRouter, Depends
from sqlalchemy import text

from app.deps import db_conn, current_tenant

router = APIRouter()


@router.get("/devices")
def list_devices(
    q: str = "",
    sort: str = "name",
    direction: str = "asc",
    limit: int = 50,
    tenant_id: int = Depends(current_tenant),
    conn=Depends(db_conn),
):
    sql = text(
        "SELECT id, name, last_seen FROM devices "
        "WHERE tenant_id = :t AND name ILIKE :q "
        f"ORDER BY {sort} {direction} LIMIT :limit"
    )
    rows = conn.execute(sql, {"t": tenant_id, "q": f"%{q}%", "limit": limit})
    return [dict(r) for r in rows.mappings()]

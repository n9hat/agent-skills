"""Database engine (unchanged in this change)."""
import os

from sqlalchemy import create_engine

engine = create_engine(
    os.environ["DATABASE_URL"],
    pool_size=10,
    max_overflow=5,
    pool_timeout=5,
    pool_pre_ping=True,
    connect_args={"options": "-c statement_timeout=30000 -c lock_timeout=5000"},
)

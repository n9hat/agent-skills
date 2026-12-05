"""Shared database setup."""
import os
from sqlalchemy import create_engine

engine = create_engine(
    os.environ["DATABASE_URL"],
    pool_size=10,
    pool_pre_ping=True,
    connect_args={"options": "-c statement_timeout=5000"},
)

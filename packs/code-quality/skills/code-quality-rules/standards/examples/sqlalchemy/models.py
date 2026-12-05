# code-quality standards 1.0.0 · example
"""Customers and orders: plural tables, singular classes, generated names."""

from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Identity,
    Numeric,
    String,
    text,
)
from sqlalchemy.dialects import mysql
from sqlalchemy.orm import Mapped, mapped_column, relationship

from base import Base

# timestamptz on Postgres; DATETIME(6) holding UTC on MySQL.
TIMESTAMP = DateTime(timezone=True).with_variant(
    mysql.DATETIME(fsp=6), "mysql", "mariadb"
)
# Microseconds on both engines (a bare now() on MySQL has whole seconds).
NOW = text("CURRENT_TIMESTAMP(6)")


class Customer(Base):
    """A customer who places orders."""

    __tablename__ = "customers"

    id: Mapped[int] = mapped_column(BigInteger, Identity(), primary_key=True)
    email: Mapped[str] = mapped_column(String(320), unique=True)
    is_active: Mapped[bool] = mapped_column(default=True)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=NOW)


class Order(Base):
    """An order; its check constraint is named ck_orders_total_not_negative."""

    __tablename__ = "orders"
    __table_args__ = (CheckConstraint("total >= 0", name="total_not_negative"),)

    id: Mapped[int] = mapped_column(BigInteger, Identity(), primary_key=True)
    customer_id: Mapped[int] = mapped_column(
        ForeignKey("customers.id", ondelete="RESTRICT"), index=True
    )
    total: Mapped[Decimal] = mapped_column(Numeric(19, 4))
    paid_at: Mapped[datetime | None] = mapped_column(TIMESTAMP, index=True)
    created_at: Mapped[datetime] = mapped_column(TIMESTAMP, server_default=NOW)
    updated_at: Mapped[datetime] = mapped_column(
        TIMESTAMP, server_default=NOW, onupdate=NOW
    )
    # lazy="raise": related rows are loaded explicitly, so no hidden N+1 queries
    customer: Mapped[Customer] = relationship(lazy="raise")

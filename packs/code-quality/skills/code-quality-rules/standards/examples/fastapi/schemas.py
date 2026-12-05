# code-quality standards 1.0.0 · example
"""HTTP shapes for orders: Pydantic models at the API boundary only."""

from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field


class ItemIn(BaseModel):
    """One line of a new order."""

    model_config = ConfigDict(extra="forbid")

    sku: str = Field(min_length=1, max_length=40, examples=["A-1"])
    quantity: int = Field(ge=1, le=1000)
    unit_price: Decimal = Field(gt=0, max_digits=19, decimal_places=4)


class OrderCreate(BaseModel):
    """Request body for creating an order."""

    model_config = ConfigDict(extra="forbid")

    customer_id: int = Field(ge=1)
    items: list[ItemIn] = Field(min_length=1, max_length=100)


class OrderOut(BaseModel):
    """An order as the API returns it."""

    id: int
    customer_id: int
    total: Decimal


class ErrorOut(BaseModel):
    """The body of every error response."""

    code: str = Field(examples=["order_not_found"])
    message: str

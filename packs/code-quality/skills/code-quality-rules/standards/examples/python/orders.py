# code-quality standards 1.0.0 · example
"""Order service: business rules for placing an order; the repository is passed in."""

import logging
from dataclasses import dataclass
from decimal import Decimal
from typing import Protocol

logger = logging.getLogger(__name__)
MAX_ITEMS_PER_ORDER = 100


class OrderError(Exception):
    """Base class for every order error."""


class InvalidOrderError(OrderError):
    """The order breaks a business rule."""


@dataclass(frozen=True, slots=True)
class Item:
    """One line of an order."""

    sku: str
    quantity: int
    unit_price: Decimal


@dataclass(frozen=True, slots=True)
class Order:
    """A placed order."""

    id: int
    customer_id: int
    total: Decimal


class OrderRepository(Protocol):
    """Where orders are stored."""

    def add(self, customer_id: int, total: Decimal) -> Order:
        """Save a new order and return it with its id."""
        ...


def place_order(
    repository: OrderRepository, *, customer_id: int, items: list[Item]
) -> Order:
    """Place an order for a customer and return it.

    Raises:
        InvalidOrderError: No items, or more than ``MAX_ITEMS_PER_ORDER``.
    """
    if not items or len(items) > MAX_ITEMS_PER_ORDER:
        raise InvalidOrderError(f"an order needs 1 to {MAX_ITEMS_PER_ORDER} items")
    total = sum((i.unit_price * i.quantity for i in items), start=Decimal(0))
    order = repository.add(customer_id, total)
    logger.info("order placed", extra={"order_id": order.id})
    return order

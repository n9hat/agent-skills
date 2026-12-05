# code-quality standards 1.0.0 · example
"""Tests for the order service: fake the repository, never the code under test."""

from decimal import Decimal

import pytest

from orders import InvalidOrderError, Item, Order, place_order


class FakeOrderRepository:
    """Keeps orders in memory."""

    def __init__(self) -> None:
        self.saved: list[Order] = []

    def add(self, customer_id: int, total: Decimal) -> Order:
        order = Order(id=len(self.saved) + 1, customer_id=customer_id, total=total)
        self.saved.append(order)
        return order


def test_place_order_saves_the_total() -> None:
    repository = FakeOrderRepository()
    items = [Item("A-1", 2, Decimal("9.50"))]

    order = place_order(repository, customer_id=7, items=items)

    assert order.total == Decimal("19.00")
    assert repository.saved == [order]


def test_place_order_rejects_an_empty_order() -> None:
    with pytest.raises(InvalidOrderError, match="1 to 100 items"):
        place_order(FakeOrderRepository(), customer_id=7, items=[])

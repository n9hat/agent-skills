# code-quality standards 1.0.0 · example
"""Orders HTTP API: maps HTTP to the order service; holds no business rules."""

from typing import Annotated, Any, Protocol

from fastapi import APIRouter, Depends, Request, status
from fastapi.responses import JSONResponse

from schemas import ErrorOut, OrderCreate, OrderOut


class OrderNotFoundError(Exception):
    """No order has the requested id."""


class OrderService(Protocol):
    """What the router needs from the order service."""

    def create(self, body: OrderCreate) -> OrderOut:
        """Create an order and return it with its id."""
        ...

    def get(self, order_id: int) -> OrderOut:
        """Return one order, or raise OrderNotFoundError."""
        ...


def get_order_service() -> OrderService:
    """Provide the order service; main.py overrides this dependency."""
    raise NotImplementedError


Service = Annotated[OrderService, Depends(get_order_service)]
NOT_FOUND: dict[int | str, dict[str, Any]] = {
    status.HTTP_404_NOT_FOUND: {"model": ErrorOut, "description": "No such order"},
}
router = APIRouter(prefix="/v1/orders", tags=["orders"])


@router.post("", status_code=status.HTTP_201_CREATED, summary="Create an order")
def create_order(body: OrderCreate, service: Service) -> OrderOut:
    """Create an order for a customer; the response carries its id."""
    return service.create(body)


@router.get("/{order_id}", responses=NOT_FOUND, summary="Get an order")
def get_order(order_id: int, service: Service) -> OrderOut:
    """Return one order by its id."""
    return service.get(order_id)


def order_not_found_handler(_request: Request, exc: Exception) -> JSONResponse:
    """Turn OrderNotFoundError into a 404 ErrorOut; main.py registers it."""
    body = ErrorOut(code="order_not_found", message=str(exc))
    return JSONResponse(
        status_code=status.HTTP_404_NOT_FOUND, content=body.model_dump()
    )

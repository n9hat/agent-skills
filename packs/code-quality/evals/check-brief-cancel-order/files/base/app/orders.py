"""orders.py: order status changes. Uses the payments client for money movements."""
from app.payments_client import PaymentsClient

STATUSES = ("placed", "paid", "shipped", "cancelled")


def mark_paid(order, client: PaymentsClient):
    client.capture(order["payment_id"])
    order["status"] = "paid"
    return order

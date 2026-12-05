"""consumer.py: handles payment-requested messages from the order queue."""
import requests

from app.db import insert_payment
from app.email import send_receipt

PAYMENTS_URL = "https://payments.example.com/charge"


def handle_payment_requested(message: dict) -> None:
    charge = requests.post(
        PAYMENTS_URL, json={"order_id": message["order_id"], "amount_cents": message["amount_cents"]}
    )
    insert_payment(message["order_id"], message["amount_cents"], charge.json()["charge_id"])
    send_receipt(message["customer_email"], message["amount_cents"])

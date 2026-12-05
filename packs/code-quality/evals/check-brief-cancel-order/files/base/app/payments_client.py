"""payments_client.py: thin client for the payments service."""
import requests


class PaymentsClient:
    def __init__(self, base_url, timeout=5.0):
        self.base_url = base_url
        self.timeout = timeout

    def capture(self, payment_id):
        requests.post(f"{self.base_url}/capture/{payment_id}", timeout=self.timeout).raise_for_status()

    def refund(self, payment_id):
        requests.post(f"{self.base_url}/refund/{payment_id}", timeout=self.timeout).raise_for_status()

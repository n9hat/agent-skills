import unittest

from shop.pricing import order_total_cents


class OrderTotalTest(unittest.TestCase):
    def test_adds_price_times_quantity(self):
        self.assertEqual(order_total_cents([{"price_cents": 250, "qty": 2}, {"price_cents": 100, "qty": 3}]), 800)

    def test_empty_order_is_zero(self):
        self.assertEqual(order_total_cents([]), 0)

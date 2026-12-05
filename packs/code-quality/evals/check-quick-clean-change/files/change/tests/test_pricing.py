import unittest

from shop.pricing import apply_discount_cents, order_total_cents


class OrderTotalTest(unittest.TestCase):
    def test_adds_price_times_quantity(self):
        self.assertEqual(order_total_cents([{"price_cents": 250, "qty": 2}, {"price_cents": 100, "qty": 3}]), 800)

    def test_empty_order_is_zero(self):
        self.assertEqual(order_total_cents([]), 0)


class ApplyDiscountTest(unittest.TestCase):
    def test_takes_the_percentage_off(self):
        self.assertEqual(apply_discount_cents(1000, 15), 850)

    def test_rounds_down_to_whole_cents(self):
        self.assertEqual(apply_discount_cents(999, 10), 899)

    def test_zero_and_full_discount(self):
        self.assertEqual(apply_discount_cents(1000, 0), 1000)
        self.assertEqual(apply_discount_cents(1000, 100), 0)

    def test_rejects_a_percent_outside_0_to_100(self):
        with self.assertRaises(ValueError):
            apply_discount_cents(1000, 101)

"""pricing.py: order totals in whole cents. Pure functions, no I/O."""


def order_total_cents(items):
    """Sum of price_cents * qty over the items."""
    return sum(item["price_cents"] * item["qty"] for item in items)

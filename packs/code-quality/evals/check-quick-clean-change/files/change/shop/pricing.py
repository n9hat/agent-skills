"""pricing.py: order totals in whole cents. Pure functions, no I/O."""


def order_total_cents(items):
    """Sum of price_cents * qty over the items."""
    return sum(item["price_cents"] * item["qty"] for item in items)


def apply_discount_cents(total_cents, percent):
    """Total after a percentage discount, rounded down to whole cents. percent must be 0-100."""
    if not 0 <= percent <= 100:
        raise ValueError(f"discount percent must be between 0 and 100, got {percent}")
    return total_cents * (100 - percent) // 100

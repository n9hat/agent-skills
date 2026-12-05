<!-- code-quality standards 1.0.0 · managed by /code-quality-rules: do not edit here; put team additions in team.md -->
# Python

Standard: [PEP 8](https://peps.python.org/pep-0008/) · [PEP 257](https://peps.python.org/pep-0257/) · [Google docstrings](https://google.github.io/styleguide/pyguide.html#38-comments-and-docstrings) · [PEP 484](https://peps.python.org/pep-0484/) type hints.

ruff (format and lint), pyright and the tests check layout, case, imports, unused code and the limits in `code-quality-rules.md`. Don't format by hand: the formatter runs after each edit. This guide covers what the tools cannot check.

## Names

- Use the domain's words: `invoice_total`, `overdue_orders`. Never `data`, `info`, `item2`, `tmp`, `obj`, `res`, `val`.
- Functions are verbs, with fixed meanings:
  - `get_order` returns the order or raises `OrderNotFoundError`;
  - `find_order` returns the order or `None`;
  - `list_orders` returns a list (possibly empty);
  - `create_`, `update_`, `delete_` change state; `load_`, `fetch_`, `save_` do I/O outside the process (file, HTTP, queue).
- Booleans read as yes/no: `is_paid`, `has_items`, `can_refund`.
- Collections are plural (`orders`), one item singular (`order`), maps name both sides (`order_by_id`).
- Put the unit in the name when the type does not carry it: `timeout_seconds`, `size_bytes`, `price_cents`.
- Classes are nouns for one job: `OrderService`, `OrderRepository`, `PaymentGateway`. No `Manager`, `Helper`, `Util` or `Common`.
- A leading `_` marks module-private names. No double-underscore name mangling.

## Layout

- One module, one concern. For a feature `orders/`:
  - `models.py` (database tables), `schemas.py` (Pydantic shapes at the boundary);
  - `repository.py` (database access), `service.py` (business rules);
  - `router.py` (HTTP), `errors.py` (the feature's exceptions).
- Business rules never import the web framework or open a database session: the service receives a repository.
- Absolute imports (`from app.orders.service import place_order`); no `import *`.
- Settings come from one `Settings` object (pydantic-settings) built at start-up. No `os.environ` scattered through the code.
- Dependencies: `uv add <package>` (runtime) or `uv add --dev <package>`; commit `uv.lock`.

## Types

- Every public function has full type hints, including `-> None`.
- Write `X | None`, `list[str]`, `dict[str, int]`; not `Optional`, `List`, `Dict`.
- Internal values are `@dataclass(frozen=True, slots=True)`. Pydantic models only at boundaries: HTTP, configuration, messages.
- No `Any` in a public signature. A `cast` carries a comment saying why it is safe.
- Fixed choices are an `enum.StrEnum`, not string literals compared in several places.

## Docstrings (Google style, public API only)

```python
def place_order(repository: OrderRepository, *, customer_id: int, items: list[Item]) -> Order:
    """Place an order for a customer and return it.

    Args:
        items: One to MAX_ITEMS_PER_ORDER lines.

    Raises:
        InvalidOrderError: No items, or too many.
    """
```

- The first line is one sentence ending in a period. List only the `Args` that need more than their name and type.
- Always list `Raises` for exceptions the caller should handle.
- Private helpers and tests get a docstring only when the reason is not obvious.
- Comments say why, never what the next line does. Keep lines within 88 characters: the formatter does not wrap text inside strings and comments.

## Errors

- Each feature has a small hierarchy: `class OrderError(Exception)`, then `OrderNotFoundError(OrderError)`, `InvalidOrderError(OrderError)`. Never raise a bare `Exception`.
- Catch the narrowest type, where you can act on it. Keep the cause: `raise PaymentError("charge failed") from exc`.
- One boundary handler (HTTP exception handler, job runner, CLI `main`) catches what is left, logs it once and returns a clean error. Nowhere else catches `Exception`.
- Validate input at the boundary (Pydantic); inside, trust the types.

## Logging

- `logger = logging.getLogger(__name__)` in each module; configured once at start-up, with JSON output.
- Log events with fields: `logger.info("order placed", extra={"order_id": order.id})`. No f-strings in log calls.
- `info` for state changes, `warning` for a handled problem, `logger.exception` inside `except` for a failure, `debug` for diagnostics.
- Never log secrets, tokens or personal data (names, emails, addresses).
- No `print` outside a CLI entry point.

## Functions

- Arguments after the first one or two are keyword-only: `def charge(order: Order, *, amount: Decimal, idempotency_key: str)`.
- More than `limits.params` parameters (in `code-quality-rules.md`): group them in a dataclass.
- Return early instead of nesting. Don't change an argument in place; return a new value.
- Money is `Decimal`, never `float`. Times are timezone-aware UTC: `datetime.now(UTC)`.
- Anything that can be retried (handlers, jobs, "create" calls) is safe to run twice: check first or use a unique key.

## Async

- `async def` only when the function awaits I/O. Never call blocking I/O (`requests`, `time.sleep`, a sync database driver) inside `async def`.
- Every outbound call has a timeout; retries are bounded, with backoff.

## Tests (pytest)

- `tests/<feature>/test_<module>.py`; test names say the behaviour: `test_place_order_rejects_an_empty_order`.
- Arrange, act, assert. One behaviour per test, and at least one failure path per feature.
- Fake what is below the code under test (repository, HTTP transport), never the function itself.
- `pytest.raises(ErrorType, match=...)`; `@pytest.mark.parametrize` instead of loops; shared fixtures in `conftest.py`.
- No network or real clock in unit tests.

## Do and don't

| Do | Don't |
|---|---|
| `for order in orders:` | `for i in range(len(orders)):` |
| `pathlib.Path("data") / name` | string-joined paths |
| `with open(path, encoding="utf-8") as f:` | `open(path)` without `with` or an encoding |
| a comprehension for a simple transform | a loop that only appends |
| `dict.get(key, default)` | `try: d[key] except KeyError` for a normal miss |

Examples: `examples/python/orders.py`, `examples/python/test_orders.py`.

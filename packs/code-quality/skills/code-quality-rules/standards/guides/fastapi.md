<!-- code-quality standards 1.0.0 · managed by /code-quality-rules: do not edit here; put team additions in team.md -->
# FastAPI

Standard: [FastAPI documentation](https://fastapi.tiangolo.com/) · [OpenAPI 3.1](https://spec.openapis.org/oas/v3.1.0) · [Pydantic v2](https://docs.pydantic.dev/). Read with `python.md`.

## Layout

- `app/main.py` builds the app: routers, exception handlers, middleware, lifespan. Nothing else.
- One package per feature: `app/orders/{router,schemas,service,repository,models,errors}.py`.
- `app/dependencies.py` holds shared dependencies (database session, current user, settings).
- The router translates HTTP to a service call and back. Business rules live in the service; SQL lives in the repository.

## Routes

- One `APIRouter(prefix="/v1/orders", tags=["orders"])` per feature. The version is in the path.
- Every route has a return type (FastAPI uses it as the response model), an explicit `status_code` when it is not 200, and a short `summary`.
  - `POST` that creates: `201`. `DELETE`: `204` with no body. Long-running work: `202` with a status URL.
- The docstring is the operation description: one sentence on what it does for the caller.
- Document each error the route can return with `responses={404: {"model": ErrorOut, ...}}`. Validation errors (422) are documented automatically.
- Path and query values carry bounds: `limit: Annotated[int, Query(ge=1, le=100)] = 20`.
- Lists are paginated (`limit` and `offset`, or a cursor). Never return an unbounded list.
- Operation ids are stable: generated from the route name, never edited by hand once published.

## Schemas (Pydantic)

- Names say the direction: `OrderCreate`, `OrderUpdate` (input), `OrderOut` (output), `ErrorOut`.
- Input models forbid unknown fields: `model_config = ConfigDict(extra="forbid")`.
- Every field has constraints where they exist (`min_length`, `ge`, `max_digits`) and an `examples` value where it helps the reader.
- Never return a database model directly; map it to an `...Out` schema.
- Money is `Decimal` with `max_digits` and `decimal_places`; times are timezone-aware `datetime`.

## Dependencies

- Inject with `Annotated[Type, Depends(provider)]`, declared once as an alias (`Service = Annotated[...]`).
- The database session is a dependency that opens and closes one session per request; the service never creates its own.
- Tests replace providers with `app.dependency_overrides`.

## Errors

- Services raise domain errors (`OrderNotFoundError`). `main.py` registers one exception handler per error family that maps it to a status and an `ErrorOut {code, message}`.
- `HTTPException` appears only in routers, never in services.
- A catch-all handler for `Exception` logs the error with the request id and returns `500` with a generic `ErrorOut`; no stack trace reaches the client.

## Async and I/O

- Use `async def` routes and handlers only when they await async I/O (an async database driver or HTTP client). Otherwise write plain `def`; FastAPI runs it in a thread pool.
- Outbound HTTP uses one shared client created in the lifespan, with a timeout.

## Settings and logging

- `class Settings(BaseSettings)` with typed fields; one cached instance provided as a dependency.
- A middleware adds a request id to every log line and to the response headers.

## OpenAPI file

- `FastAPI(title=..., version=..., description=..., contact=..., servers=..., openapi_tags=...)` sets the document's top-level fields; every tag a router uses is listed in `openapi_tags`.
- The generated spec is committed as `openapi.json`, so API changes show in review:
  `uv run --no-sync python -c "import json; from app.main import app; print(json.dumps(app.openapi(), indent=2))" > openapi.json`
- CI regenerates it and fails when it differs from the committed file. `spectral lint openapi.json` checks it.

## Tests

- `TestClient(app)` (or an async client over the ASGI app for async routes), with the service or repository overridden.
- Each route: one success test and one test per documented error status.

Examples: `examples/fastapi/schemas.py`, `examples/fastapi/orders_router.py`.

<!-- code-quality standards 1.0.0 · managed by /code-quality-rules: do not edit here; put team additions in team.md -->
# Node and Express

Standard: [Express 5 guide](https://expressjs.com/en/guide/routing.html) · [Node.js best practices for production](https://expressjs.com/en/advanced/best-practice-performance.html) · [zod](https://zod.dev/) with [zod-to-openapi](https://github.com/asteasolutions/zod-to-openapi). Read with `typescript.md`.

## Layout

- ES modules: `"type": "module"` in `package.json`, `NodeNext` in `tsconfig.json`, and `.js` endings in relative imports (`./orders.schemas.js`).
- One folder per feature: `src/orders/{orders.router,orders.schemas,orders.service,orders.repository}.ts` and `*.spec.ts` next to them.
- `src/app.ts` builds the app (middleware, routers, error handler) and exports it without listening; `src/server.ts` listens. Tests import `app.ts`.

## Routers

- A router function receives its service (`ordersRouter(service)`) and maps HTTP to service calls: no business rules, no database access.
- Version in the path: `/v1/orders`.
- Validate every input with a zod schema at the start of the handler: `CreateOrder.parse(req.body)`, `OrderId.parse(req.params.id)`. Input objects use `.strict()`, so unknown fields are refused.
- Express 5 passes rejected promises to the error handler, so handlers are plain `async` functions with no `try/catch` for flow.
- Status codes are explicit when not 200: `res.status(201).json(order)`; `204` with no body for deletes.
- Lists are paginated with a bounded `limit`.

## Schemas and OpenAPI

- One zod schema per shape, named for what it is (`CreateOrder`, `Order`, `ErrorBody`), with `.meta({ id })` so it becomes a named OpenAPI component.
- Types come from the schemas (`z.infer<typeof Order>`); never write the same shape twice.
- `openapi.ts` registers every route with `operationId`, `summary`, `description`, `tags` and each response, including at least one 4xx.
- A script writes `openApiDocument()` to the committed `openapi.json`; CI regenerates it and fails when it differs. `spectral lint openapi.json` checks it. Set `info.description`, `info.contact` and `servers` in the generator call.

## Errors

- One error middleware, registered after every router, maps errors to a status and an `{ code, message }` body: `ZodError` to 400, domain errors (`OrderNotFoundError`) to their status, anything else to 500 with a generic message.
- It keeps four parameters (`err, req, res, _next`); Express recognises an error handler by its arity.
- No stack trace reaches the client; the error is logged once, with the request id.

## Middleware and security

- `express.json({ limit: "100kb" })`, `helmet()`, and rate limiting on public routes.
- A request-id middleware adds an id to the logger (`pino-http`) and to the response headers.
- Authentication is a middleware that sets `res.locals.user`; authorisation is checked in the service against that user.

## Configuration and lifecycle

- Validate `process.env` once with a zod schema at start-up and pass the settings in; fail fast on a missing value.
- On `SIGTERM`, stop accepting connections (`server.close()`), finish in-flight requests, then close database pools.

## Tests (Jest)

- Build the app with fake services and call it with a test client (supertest, or `fetch` against `app.listen(0)`).
- Each route: one success test and one test per documented error status.

Examples: `examples/express/orders.schemas.ts`, `examples/express/orders.router.ts`, `examples/express/openapi.ts`.

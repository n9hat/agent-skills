<!-- code-quality standards 1.0.0 · managed by /code-quality-rules: do not edit here; put team additions in team.md -->
# TypeScript and JavaScript

Standard: [TypeScript handbook](https://www.typescriptlang.org/docs/handbook/) with `strict` · [typescript-eslint strict-type-checked](https://typescript-eslint.io/users/configs/#strict-type-checked) · [Prettier defaults](https://prettier.io/docs/options) · [TSDoc](https://tsdoc.org/). Applies to every `.ts`, `.tsx`, `.js` and `.mjs` file; framework guides add to it.

Prettier, ESLint and `tsc --strict` check formatting, case, unused code, unsafe `any` and the limits in `code-quality-rules.md`. Don't format by hand: Prettier runs after each edit. This guide covers what the tools cannot check.

## Names

- Use the domain's words: `invoiceTotal`, `overdueOrders`. Never `data`, `info`, `obj`, `res`, `tmp`, `val`, `item2`.
- Values and functions are `camelCase`; types, interfaces, classes, enums and React components are `PascalCase`; true constants are `UPPER_SNAKE_CASE`.
- Functions are verbs with fixed meanings:
  - `getOrder` returns the order or throws `OrderNotFoundError`;
  - `findOrder` returns the order or `undefined`;
  - `listOrders` returns an array (possibly empty);
  - `createOrder`, `updateOrder`, `deleteOrder` change state; `loadX`, `fetchX`, `saveX` do I/O.
- Booleans read as yes/no: `isPaid`, `hasItems`, `canRefund`.
- Put the unit in the name when the type does not carry it: `timeoutMs`, `priceCents`, `sizeBytes`.
- No `I` prefix on interfaces and no `T` prefix on types (`OrderRepository`, not `IOrderRepository`). Generic parameters may be `T`, `K`, `V`, or a word (`TOrder`).
- File names follow the framework: `kebab-case.ts` for modules (`order-total.ts`), `PascalCase.tsx` for React components. Tests sit next to the code: `order-total.spec.ts`.

## Types

- No `any`. Use `unknown` and narrow it (a type guard or a zod schema) at the boundary.
- Prefer `interface` for object shapes others implement; `type` for unions, mapped and utility types.
- Model states as a discriminated union (`{ status: "paid"; paidAt: Date } | { status: "pending" }`), not optional fields that must agree.
- Mark inputs `readonly` when the function does not change them; return new objects instead of mutating arguments.
- No non-null assertion (`value!`) on runtime values; check and handle the `undefined` case. Definite assignment (`field!: T`) only on decorated DTO and entity fields.
- Money in integer minor units (`priceCents`) or a decimal library; never floating-point arithmetic on money.
- Dates cross boundaries as ISO 8601 strings in UTC; inside, use `Date` or a date library consistently.

## Docs (TSDoc, exported API only)

```ts
/**
 * Totals the lines of an order.
 *
 * @param lines - One to {@link MAX_LINES_PER_ORDER} lines.
 * @returns The total in cents.
 * @throws {@link InvalidOrderError} When there are no lines or too many.
 */
export function orderTotalCents(lines: readonly OrderLine[]): number {
```

- First sentence says what it does for the caller. `@param name - text` (with the hyphen), `@returns`, `@throws {@link Error}`.
- Document exported functions, classes, interfaces, types and public methods. Overrides inherit their base's docs.
- Comments say why, never what the next line does. No commented-out code.

## Errors

- Throw `Error` subclasses with a `name`: `class OrderNotFoundError extends Error { override readonly name = "OrderNotFoundError"; }`. Never throw strings or plain objects.
- Catch where you can act; otherwise let it propagate to one boundary handler (HTTP error middleware, exception filter, job runner) that logs it once.
- Keep the cause: `throw new PaymentError("charge failed", { cause: err })`.
- Every promise is awaited, returned, or explicitly handled; no floating promises (ESLint reports them).

## Logging

- One structured logger (pino, or the framework's logger); no `console.*` outside scripts.
- Log events with fields: `logger.info({ orderId }, "order placed")`. Never log secrets, tokens or personal data.

## Functions and modules

- More than `limits.params` parameters (in `code-quality-rules.md`): pass one options object with a named type.
- Return early instead of nesting; prefer `const`; no `let` that is assigned once.
- Named exports only (no default exports), so names stay the same at every import site.
- Keep modules small and focused: one feature folder holds its routes, service, repository and tests.
- Configuration is read and validated once at start-up (a zod schema over `process.env`), then passed in.
- Every outbound call has a timeout (`AbortSignal.timeout(ms)`); retries are bounded, with backoff.

## Tests

- Jest for NestJS and Express services, Vitest for React and Vite projects; both use `describe` / `it` / `expect`.
- `it` reads as the behaviour: `it("rejects an order with no lines")`. Arrange, act, assert.
- At least one failure path per feature. Fake what sits below the code under test (repository, HTTP transport), never the function itself.
- No real network, clock or random values in unit tests; inject them.

## Do and don't

| Do | Don't |
|---|---|
| `for (const order of orders)` or `orders.map(...)` | index loops over arrays |
| `===` / `!==` | `==` / `!=` |
| `value ?? fallback` | `value \|\| fallback` for numbers and strings |
| `Number.parseInt(text, 10)` with a check | `+text` or `parseInt(text)` |
| `structuredClone(obj)` | `JSON.parse(JSON.stringify(obj))` |

Examples: `examples/typescript/order-total.ts`, `examples/typescript/order-total.spec.ts`.

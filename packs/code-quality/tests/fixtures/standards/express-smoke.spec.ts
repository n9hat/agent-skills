// Smoke test: the Express example in a real Express 5 app, and its OpenAPI document written to disk.
import { writeFileSync } from "node:fs";
import type { AddressInfo } from "node:net";

import express from "express";
import { afterAll, beforeAll, expect, it } from "vitest";

import { openApiDocument } from "./src/openapi.js";
import { errorHandler, OrderNotFoundError, ordersRouter } from "./src/orders.router.js";

const service = {
  create: (body: { customerId: number }) => Promise.resolve({ id: 1, customerId: body.customerId, totalCents: 950 }),
  get: (id: number) => Promise.reject(new OrderNotFoundError(`no order ${String(id)}`)),
};
const app = express().use(express.json()).use(ordersRouter(service)).use(errorHandler);
let base = "";
let server: ReturnType<typeof app.listen>;

beforeAll(async () => {
  server = app.listen(0);
  await new Promise((resolve) => server.once("listening", resolve));
  base = `http://127.0.0.1:${String((server.address() as AddressInfo).port)}`;
});
afterAll(() => { server.close(); });

it("creates, rejects bad input and maps a missing order to 404", async () => {
  const call = (path: string, init: RequestInit = {}) => fetch(`${base}${path}`, { ...init, signal: AbortSignal.timeout(5000) });
  const post = (body: unknown) => call("/v1/orders", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const made = await post({ customerId: 3, lines: [{ sku: "A", quantity: 1, unitPriceCents: 950 }] });
  expect(made.status).toBe(201);
  const bad = await post({ customerId: 3, lines: [], extra: true });
  expect(bad.status).toBe(400);
  expect(((await bad.json()) as { code: string }).code).toBe("invalid_request");
  const missing = await call("/v1/orders/9");
  expect(missing.status).toBe(404);
  expect(((await missing.json()) as { code: string }).code).toBe("order_not_found");
  const badId = await call("/v1/orders/abc");
  expect(badId.status).toBe(400);
});

it("writes the OpenAPI document", () => {
  writeFileSync(process.env.OPENAPI_OUT ?? "openapi.json", JSON.stringify(openApiDocument(), null, 2));
});

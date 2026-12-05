// code-quality standards 1.0.0 · example
/**
 * Orders HTTP API on Express 5: validates with zod, delegates to the service, one error handler.
 */
import { Router, type ErrorRequestHandler } from "express";
import { pino } from "pino";
import { z } from "zod";

import { CreateOrder, type Order, OrderId } from "./orders.schemas.js";

const logger = pino({ name: "orders" });

/** No order has the requested id. */
export class OrderNotFoundError extends Error {
  override readonly name = "OrderNotFoundError";
}

/** What the router needs from the order service. */
export interface OrderService {
  create(body: z.infer<typeof CreateOrder>): Promise<z.infer<typeof Order>>;
  get(id: number): Promise<z.infer<typeof Order>>;
}

/** Builds the /v1/orders routes; Express 5 passes rejected promises to the error handler. */
export function ordersRouter(service: OrderService): Router {
  const router = Router();
  router.post("/v1/orders", async (req, res) => {
    const order = await service.create(CreateOrder.parse(req.body));
    res.status(201).json(order);
  });
  router.get("/v1/orders/:id", async (req, res) => {
    res.json(await service.get(OrderId.parse(req.params.id)));
  });
  return router;
}

/** Maps errors to a status and an error body; registered last, after every router. */
export const errorHandler: ErrorRequestHandler = (err, req, res, _next) => {
  if (err instanceof z.ZodError) {
    res
      .status(400)
      .json({ code: "invalid_request", message: z.prettifyError(err) });
    return;
  }
  if (err instanceof OrderNotFoundError) {
    res.status(404).json({ code: "order_not_found", message: err.message });
    return;
  }
  logger.error({ err, path: req.path }, "request failed");
  res
    .status(500)
    .json({ code: "internal_error", message: "Something went wrong" });
};

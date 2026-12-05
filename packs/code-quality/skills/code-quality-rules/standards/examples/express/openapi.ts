// code-quality standards 1.0.0 · example
/**
 * OpenAPI document built from the zod schemas; a script writes it to the committed openapi.json.
 */
import {
  OpenApiGeneratorV31,
  OpenAPIRegistry,
} from "@asteasolutions/zod-to-openapi";
import { z } from "zod";

import { CreateOrder, ErrorBody, Order, OrderId } from "./orders.schemas.js";

const registry = new OpenAPIRegistry();
const json = (schema: z.ZodType, description: string) => ({
  description,
  content: { "application/json": { schema } },
});

registry.registerPath({
  method: "post",
  path: "/v1/orders",
  operationId: "createOrder",
  summary: "Create an order",
  description: "Creates an order for a customer; the response carries its id.",
  tags: ["orders"],
  request: {
    body: { content: { "application/json": { schema: CreateOrder } } },
  },
  responses: {
    201: json(Order, "The created order"),
    400: json(ErrorBody, "The body breaks a validation rule"),
  },
});
registry.registerPath({
  method: "get",
  path: "/v1/orders/{id}",
  operationId: "getOrder",
  summary: "Get an order",
  description: "Returns one order by its id.",
  tags: ["orders"],
  request: { params: z.object({ id: OrderId }) },
  responses: {
    200: json(Order, "The order"),
    404: json(ErrorBody, "No order has this id"),
  },
});

/** The OpenAPI 3.1 document for every registered route. */
export function openApiDocument() {
  return new OpenApiGeneratorV31(registry.definitions).generateDocument({
    openapi: "3.1.0",
    info: { title: "Orders API", version: "1.0.0" },
  });
}

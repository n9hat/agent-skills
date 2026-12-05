// code-quality standards 1.0.0 · example
/**
 * Order shapes: one zod schema validates the request and documents it (openapi.ts).
 */
import { z } from "zod";

/** Request body for creating an order. */
export const CreateOrder = z
  .object({
    customerId: z.number().int().min(1),
    lines: z
      .array(
        z.object({
          sku: z.string().min(1).max(40).meta({ example: "A-1" }),
          quantity: z.number().int().min(1),
          unitPriceCents: z.number().int().min(1),
        }),
      )
      .min(1)
      .max(100),
  })
  .strict()
  .meta({ id: "CreateOrder" });

/** An order as the API returns it. */
export const Order = z
  .object({
    id: z.number().int(),
    customerId: z.number().int(),
    totalCents: z.number().int(),
  })
  .meta({ id: "Order" });

/** Path parameter of /v1/orders/:id. */
export const OrderId = z.coerce.number().int().min(1);

/** The body of every error response. */
export const ErrorBody = z
  .object({
    code: z.string().meta({ example: "order_not_found" }),
    message: z.string(),
  })
  .meta({ id: "Error" });

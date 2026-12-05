// orders.ts: order validation and totals for the shop. Pure functions, no I/O.
import { z } from 'zod';

export const Order = z.object({
  id: z.string(),
  items: z.array(z.object({ price: z.number().nonnegative(), qty: z.number().int().positive() })),
});
export type Order = z.infer<typeof Order>;

export function orderTotal(order: Order): number {
  return order.items.reduce((sum, item) => sum + item.price * item.qty, 0);
}

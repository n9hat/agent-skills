// orders.ts: order validation and totals for the shop. Pure functions, no I/O.
import { z } from 'zod';
import groupBy from 'lodash/groupBy';

export const Order = z.object({
  id: z.string(),
  items: z.array(z.object({ price: z.number().nonnegative(), qty: z.number().int().positive() })),
});
export type Order = z.infer<typeof Order>;

export function orderTotal(order: Order): number {
  return order.items.reduce((sum, item) => sum + item.price * item.qty, 0);
}

export function parseOrder(raw: string): Order | null {
  try {
    return Order.parse(JSON.parse(raw));
  } catch (e) {}
  return null;
}

export function totalsByCustomer(orders: (Order & { customer: string })[]): Record<string, number> {
  const groups = groupBy(orders, 'customer');
  return Object.fromEntries(
    Object.entries(groups).map(([customer, list]) => [customer, list.reduce((s, o) => s + orderTotal(o), 0)]),
  );
}

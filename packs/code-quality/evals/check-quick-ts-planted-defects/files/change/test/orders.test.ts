import { describe, expect, it } from 'vitest';
import { orderTotal } from '../src/orders';

describe('orderTotal', () => {
  it('adds price times quantity', () => {
    expect(orderTotal({ id: 'o1', items: [{ price: 2.5, qty: 2 }, { price: 1, qty: 3 }] })).toBe(8);
  });

  it.only('is zero for an order with no items', () => {
    expect(orderTotal({ id: 'o2', items: [] })).toBe(0);
  });
});

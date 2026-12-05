// code-quality standards 1.0.0 · example
import { InvalidOrderError, orderTotalCents } from "./order-total";

describe("orderTotalCents", () => {
  it("adds quantity times unit price for every line", () => {
    const lines = [
      { sku: "A-1", quantity: 2, unitPriceCents: 950 },
      { sku: "B-2", quantity: 1, unitPriceCents: 100 },
    ];

    expect(orderTotalCents(lines)).toBe(2000);
  });

  it("rejects an order with no lines", () => {
    expect(() => orderTotalCents([])).toThrow(InvalidOrderError);
  });

  it("rejects a quantity below 1", () => {
    const lines = [{ sku: "A-1", quantity: 0, unitPriceCents: 950 }];

    expect(() => orderTotalCents(lines)).toThrow(/at least 1: A-1/);
  });
});

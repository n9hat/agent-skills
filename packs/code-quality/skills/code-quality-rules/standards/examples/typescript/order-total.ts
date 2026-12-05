// code-quality standards 1.0.0 · example
/**
 * Order totals: pure functions over order lines, in integer cents (no floating-point money).
 */

/** Most lines one order may hold. */
export const MAX_LINES_PER_ORDER = 100;

/** One line of an order. */
export interface OrderLine {
  readonly sku: string;
  readonly quantity: number;
  readonly unitPriceCents: number;
}

/** An order breaks a business rule. */
export class InvalidOrderError extends Error {
  override readonly name = "InvalidOrderError";
}

/**
 * Totals the lines of an order.
 *
 * @param lines - One to {@link MAX_LINES_PER_ORDER} lines.
 * @returns The total in cents.
 * @throws {@link InvalidOrderError} When there are no lines, too many, or a quantity below 1.
 */
export function orderTotalCents(lines: readonly OrderLine[]): number {
  if (lines.length === 0 || lines.length > MAX_LINES_PER_ORDER) {
    throw new InvalidOrderError(
      `an order needs 1 to ${String(MAX_LINES_PER_ORDER)} lines`,
    );
  }
  return lines.reduce((sum, line) => {
    if (!Number.isInteger(line.quantity) || line.quantity < 1) {
      throw new InvalidOrderError(
        `quantity must be a whole number of at least 1: ${line.sku}`,
      );
    }
    return sum + line.quantity * line.unitPriceCents;
  }, 0);
}

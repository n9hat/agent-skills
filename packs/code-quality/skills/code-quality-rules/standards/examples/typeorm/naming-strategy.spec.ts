// code-quality standards 1.0.0 · example
// Naming test (DB-NAME). In the project, also assert that the app's DataSource uses the strategy:
//   expect(dataSource.options.namingStrategy).toBeInstanceOf(SnakeNamingStrategy);
import { SnakeNamingStrategy } from "./snake-naming.strategy";

const naming = new SnakeNamingStrategy();

describe("SnakeNamingStrategy", () => {
  it("names keys and indexes from the table and columns", () => {
    expect(naming.primaryKeyName("orders")).toBe("pk_orders");
    expect(naming.foreignKeyName("orders", ["customer_id"], "customers")).toBe(
      "fk_orders_customer_id_customers",
    );
    expect(naming.uniqueConstraintName("customers", ["email"])).toBe(
      "uq_customers_email",
    );
    expect(naming.indexName("orders", ["paid_at"])).toBe("ix_orders_paid_at");
    expect(naming.checkConstraintName("orders", "total >= 0")).toMatch(
      /^ck_orders_[0-9a-f]{8}$/,
    );
  });

  it("turns property names into snake_case columns", () => {
    expect(naming.columnName("unitPriceCents", undefined, [])).toBe(
      "unit_price_cents",
    );
    expect(naming.joinColumnName("customer", "id")).toBe("customer_id");
  });

  it("refuses a name longer than 63 characters", () => {
    expect(() => naming.indexName("t".repeat(60), ["c"])).toThrow(
      /longer than 63/,
    );
  });
});

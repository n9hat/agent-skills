/** code-quality standards 1.0.0 · example
 * Naming strategy (DB-NAME): snake_case columns, generated pk_/fk_/uq_/ix_/ck_ names.
 * Set it on every DataSource: `namingStrategy: new SnakeNamingStrategy()`.
 */
import { createHash } from "node:crypto";

import { DefaultNamingStrategy, type Table } from "typeorm";

const MAX_NAME = 63; // Postgres silently truncates longer names; MySQL allows 64
const snake = (name: string) =>
  name.replace(/([a-z0-9])([A-Z])/g, "$1_$2").toLowerCase();
const hash = (text: string) =>
  createHash("sha1").update(text).digest("hex").slice(0, 8);

/** snake_case columns; constraint and index names built from table and columns. */
export class SnakeNamingStrategy extends DefaultNamingStrategy {
  override columnName(
    prop: string,
    custom: string | undefined,
    prefixes: string[],
  ) {
    return custom ?? snake([...prefixes, prop].join("_"));
  }

  override joinColumnName(relation: string, column: string) {
    return snake(`${relation}_${column}`);
  }

  override primaryKeyName(table: Table | string) {
    return this.named("pk", table, []);
  }

  override foreignKeyName(table: Table | string, cols: string[], ref?: string) {
    return this.named("fk", table, [...cols, ref?.split(".").pop() ?? "ref"]);
  }

  override uniqueConstraintName(table: Table | string, cols: string[]) {
    return this.named("uq", table, cols);
  }

  override relationConstraintName(table: Table | string, cols: string[]) {
    return this.named("uq", table, cols);
  }

  override indexName(table: Table | string, cols: string[], where?: string) {
    return this.named("ix", table, where ? [...cols, hash(where)] : cols);
  }

  override checkConstraintName(table: Table | string, expression: string) {
    return this.named("ck", table, [hash(expression)]);
  }

  private named(prefix: string, table: Table | string, parts: string[]) {
    const name = [prefix, this.getTableName(table), ...parts].join("_");
    if (name.length > MAX_NAME) {
      throw new Error(`${name} is longer than ${String(MAX_NAME)} characters`);
    }
    return name;
  }
}

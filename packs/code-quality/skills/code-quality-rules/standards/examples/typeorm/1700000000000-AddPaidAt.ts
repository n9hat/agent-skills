// code-quality standards 1.0.0 · example
/**
 * Adds orders.paid_at: an expand step (nullable), so code already running keeps working.
 * The index comes in its own migration (1700000000001-IndexPaidAt.ts).
 */
import {
  type MigrationInterface,
  type QueryRunner,
  TableColumn,
} from "typeorm";

const isPostgres = (queryRunner: QueryRunner): boolean =>
  queryRunner.dataSource.options.type === "postgres";

/** Waits at most 5 s for the table lock, so the step fails fast instead of queueing queries. */
async function lockTimeout(queryRunner: QueryRunner): Promise<void> {
  const { type } = queryRunner.dataSource.options;
  if (isPostgres(queryRunner)) {
    await queryRunner.query("SET LOCAL lock_timeout = '5s'");
  } else if (type === "mysql" || type === "mariadb") {
    // Lasts for the rest of this connection's run, not only this step.
    await queryRunner.query("SET SESSION lock_wait_timeout = 5");
  }
}

/** Generated with `typeorm migration:generate`, then read and corrected before commit. */
export class AddPaidAt1700000000000 implements MigrationInterface {
  name = "AddPaidAt1700000000000";

  /** Adds the column. */
  public async up(queryRunner: QueryRunner): Promise<void> {
    await lockTimeout(queryRunner);
    // timestamptz exists only on Postgres; MySQL and MariaDB have datetime. (6) keeps microseconds.
    const paidAt = new TableColumn({
      name: "paid_at",
      type: isPostgres(queryRunner) ? "timestamptz" : "datetime",
      precision: 6,
      isNullable: true,
    });
    await queryRunner.addColumn("orders", paidAt);
  }

  /** Undoes up() exactly. */
  public async down(queryRunner: QueryRunner): Promise<void> {
    await lockTimeout(queryRunner);
    await queryRunner.dropColumn("orders", "paid_at");
  }
}

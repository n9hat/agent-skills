// code-quality standards 1.0.0 · example
/**
 * Indexes orders.paid_at without blocking writes. Postgres builds an index CONCURRENTLY only
 * outside a transaction, so this migration sets `transaction = false`, which needs the
 * DataSource option `migrationsTransactionMode: "each"`. MySQL (InnoDB) builds it online anyway.
 */
import { type MigrationInterface, type QueryRunner, TableIndex } from "typeorm";

const isPostgres = (queryRunner: QueryRunner): boolean =>
  queryRunner.dataSource.options.type === "postgres";

/** MySQL and MariaDB: wait at most 5 s for the metadata lock the online build takes. */
async function lockWait(queryRunner: QueryRunner): Promise<void> {
  const { type } = queryRunner.dataSource.options;
  if (type === "mysql" || type === "mariadb") {
    // Lasts for the rest of this connection's run, not only this step.
    await queryRunner.query("SET SESSION lock_wait_timeout = 5");
  }
}

/** Written by hand: `migration:generate` does not build indexes concurrently. */
export class IndexPaidAt1700000000001 implements MigrationInterface {
  name = "IndexPaidAt1700000000001";
  transaction = false;

  /** A failed Postgres build leaves an invalid index: drop it first, so a re-run works. */
  public async up(queryRunner: QueryRunner): Promise<void> {
    await lockWait(queryRunner);
    if (isPostgres(queryRunner)) {
      await queryRunner.dropIndex(
        "orders",
        this.index(queryRunner, true),
        true,
      );
    }
    await queryRunner.createIndex("orders", this.index(queryRunner, true));
  }

  /** `migration:revert` runs down() in a transaction, where CONCURRENTLY is refused. */
  public async down(queryRunner: QueryRunner): Promise<void> {
    const isConcurrent = !queryRunner.isTransactionActive;
    await lockWait(queryRunner);
    if (!isConcurrent && isPostgres(queryRunner)) {
      await queryRunner.query("SET LOCAL lock_timeout = '5s'");
    }
    await queryRunner.dropIndex(
      "orders",
      this.index(queryRunner, isConcurrent),
    );
  }

  private index(queryRunner: QueryRunner, isConcurrent: boolean): TableIndex {
    const name = queryRunner.dataSource.namingStrategy.indexName("orders", [
      "paid_at",
    ]);
    return new TableIndex({ name, columnNames: ["paid_at"], isConcurrent });
  }
}

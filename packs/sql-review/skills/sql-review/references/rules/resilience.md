# Rules: Resilience

Applies to: migrations and how the deploy runs them, statements that remove or overwrite data (in a migration or in application code), timeouts and connection handling, retried or redelivered writes, replicas, retention and erasure.

Each rule starts with its ID; use it in findings and on the 🟢 PASS line.

- **RES-TIMEOUT · Timeouts everywhere.** Set a statement timeout, a lock wait timeout and a pool checkout timeout. A stuck query should fail clearly, not hang a worker.
- **RES-FALLBACK · Fallbacks are visible.** When code quietly falls back to a slower path (a cache miss, a rollup not ready, a replica down), a log line or metric must say how often, or nobody will know the fast path is off.
- **RES-RECONNECT · Reconnects.** Stale pooled connections, after a failover, restart or idle timeout, are detected (a ping on checkout, or a recycle age), not handed to a request.
- **RES-REPLICA · Replicas.** Reading from a replica right after a write may return the old value. The paths that need read-your-writes must use the primary.
- **RES-IDEMPOTENT · Writes are safe to repeat.** Handlers that can be retried or redelivered use a natural or idempotency key with a unique constraint, or an upsert.
- **RES-DATA-LOSS · Nothing removes or overwrites data it was not meant to.** Read every statement that can, in migrations and in application code, ORM calls and SQL written inside a string included (`op.execute("...")`, `queryRunner.query(...)`, `text("...")`): a `DROP` of a table, column, schema or view; a `TRUNCATE`; a column retyped to something that cuts or cannot hold the old values; a `DELETE` or `UPDATE` with no `WHERE`, or with a `WHERE` that is always true or goes away when an input is empty. Each is 🔴 and "evident", unless the change says the data is no longer needed and how it could be brought back; then ask the author to confirm. A drop in a migration's own downgrade step is expected. A sentence in a comment or a message is not a statement.
- **RES-ROLLOUT · Migrations survive a rolling deploy.**
  - Old and new code run side by side for a while, so add before you use, and remove only after nothing uses it.
  - Ship the schema change before the code that depends on it.
  - Don't rename or drop a column in place.
  - Big backfills run in batches, not one statement over the whole table.
  - The downgrade works.
- **RES-RUNNER-EXIT · A failed migration fails the deploy.** Check that the migration runner stops and exits non-zero when a statement fails. Some don't by default (for example `psql` without `ON_ERROR_STOP`), so a failed migration looks like success and new code rolls out against the old schema.
- **RES-LOCK-STACK · Locks don't pile up inside one transaction.** When a migration file runs as one transaction, every strong lock it takes is held until the end. A later slow step (a constraint validation, a backfill) then blocks reads and writes for the whole file. Split such steps into separate files or transactions, and set a lock wait timeout so a migration that can't get its lock gives up instead of stalling traffic.
- **RES-RERUN-SAFE · A failed migration can be re-run.** On engines where each DDL statement commits on its own (MySQL and MariaDB, Oracle, some SQL Server cases), a migration file with several DDL statements can stop halfway: the earlier statements stay applied, and a re-run fails on them. Put one DDL statement per file, or make each statement safe to re-run (`IF NOT EXISTS`, or check the catalog first), and say how to recover a half-applied run. On Postgres, the same applies to steps that can't run inside a transaction, such as `CREATE INDEX CONCURRENTLY`.
- **RES-GROWTH · Growth is bounded.** New tables, rollups, logs and caches have a retention rule, or a stated reason for keeping everything.
- **RES-ERASE · Deletion reaches every copy.** When data must be erased (account or device removal, privacy requests), check the delete also covers derived copies: summary tables, rollups, caches, search indexes and exports.

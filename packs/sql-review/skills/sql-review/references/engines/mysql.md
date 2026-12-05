# MySQL and MariaDB

## Reading plans

- MySQL 8.0.18+: `EXPLAIN ANALYZE <query>` runs it and shows the actual rows and time per step. `EXPLAIN FORMAT=TREE` shows the plan without running it.
- MariaDB: `ANALYZE FORMAT=JSON <query>` runs it and shows the actual rows next to the estimates.
- Warning signs in classic `EXPLAIN`:
  - `type: ALL` (full scan);
  - `key: NULL`;
  - `Using filesort` or `Using temporary` on large row counts;
  - `rows` far above the rows actually returned.
- Seed with a recursive CTE (`WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM seq WHERE n < 100000) ...`); raise `cte_max_recursion_depth` for more rows. MariaDB also has the sequence engine (`SELECT seq FROM seq_1_to_100000`). Then run `ANALYZE TABLE t;`.
- For a real workload, the slow query log and `performance_schema` digest tables rank queries. `sys.schema_unused_indexes` lists unused indexes. Ask for the output rather than connecting.

## Indexes

- **InnoDB stores rows in primary-key order, and every secondary index carries the primary key.** A wide or random primary key (e.g. a random UUID stored as text) makes every index bigger and scatters inserts. Prefer a compact, increasing key.
- Composite indexes are used from the leftmost column. A filter on the second column alone can't seek.
- **Silent index killers in joins and filters:**
  - a different character set or collation on the two sides of a join;
  - a string column compared with a number;
  - a function on the column.
- Long `VARCHAR`/`TEXT` columns need prefix indexes, which can't cover `ORDER BY` fully.

## DDL locks

- Specify `ALGORITHM=INSTANT` or `ALGORITHM=INPLACE, LOCK=NONE` in migrations. The statement then fails if the change can't be done online, instead of quietly copying the whole table under lock.
- Every DDL needs a metadata lock. It waits behind any open transaction that touched the table, and new queries on that table queue behind the waiting DDL. A forgotten long transaction can stall a table this way. Keep `lock_wait_timeout` short for migrations.
- For very large tables, teams usually use an online schema-change tool that copies in the background. Check the project's convention.
- Each DDL statement commits on its own and can't be rolled back, so a migration file with several of them can stop halfway and then fail on re-run (rule `RES-RERUN-SAFE`).

## Load and resilience

- **Gap and next-key locks.** The default isolation level, `REPEATABLE READ`, locks gaps and next keys on range updates and deletes. Two such statements on nearby ranges can deadlock. Keep the lock order the same, and keep transactions short.
- `innodb_lock_wait_timeout` (default 50 s) is long for a request path.
- **Timeouts.** MySQL has `max_execution_time`, which applies to `SELECT` only; MariaDB has `max_statement_time`.
- `wait_timeout` closes idle connections on the server. Pools need a ping on checkout or a shorter recycle time.
- Long transactions grow the undo history and slow every reader.

## Injection

- Look for client-side "emulated" prepared statements, and for drivers that allow multiple statements per call. Both widen what an injection can do.
- In stored procedures, `PREPARE ... FROM CONCAT(...)` with user input is the risk. Pass values with `EXECUTE ... USING`.
- Identifiers have to be allowlisted; backtick quoting alone is not enough when input can contain backticks.

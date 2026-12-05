# Oracle

> **Not yet tested live.** `scratch-db.sh` support for Oracle hasn't been run against the real image yet. If `full` mode fails to start or query it, report "live check not run: Oracle scratch database not working" and keep the `quick` findings. `quick` mode is unaffected.

## Reading plans

- **Estimated plan:** `EXPLAIN PLAN FOR <query>;` then `SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);`.
- **Actual plan:** add the hint `/*+ GATHER_PLAN_STATISTICS */` to the query, run it, then `SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));`. Compare `E-Rows` (estimated) with `A-Rows` (actual).
- **Warning signs:**
  - `TABLE ACCESS FULL` on a large table;
  - an `INDEX FULL SCAN` where a range scan was expected;
  - `INTERNAL_FUNCTION` or a `TO_NUMBER`/`TO_CHAR` on the column side of a predicate (an implicit conversion);
  - large gaps between `E-Rows` and `A-Rows`.
- **Seeding.** Use `INSERT INTO t SELECT ... FROM dual CONNECT BY LEVEL <= 100000;`, then `EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'T');`. Stale statistics are the most common reason for a bad plan.
- **Scratch database limits.** The container runs Oracle Database Free, which has CPU, memory and data-size caps. Treat its timings as relative (before vs after), not absolute.

## Indexes

- **NULLs.** A single-column B-tree index doesn't store rows where that column is NULL, so `WHERE col IS NULL` can't use it. Add a constant as a second column, or use a function-based index.
- **Functions on the column.** A function on the column (`UPPER(name)`, `TRUNC(created)`) needs a function-based index with the same expression.
- **Unindexed foreign keys.** Updating or deleting a parent key locks the whole child table when the foreign key column has no index. This is a classic cause of sudden blocking.

## DDL

- **DDL commits.** Every DDL statement commits the open transaction, before and after it runs. A migration that mixes DDL and data changes can't be rolled back as one unit. Check that the migration tool and the downgrade account for it, and that a file stopped halfway can be re-run (rule `RES-RERUN-SAFE`).
- **Online builds.** `CREATE INDEX ... ONLINE` avoids blocking DML during the build. Online operations and online table redefinition depend on the edition, so check what production licenses.
- **Adding a column with a default** is a metadata-only change on recent versions. Check the target version before assuming it.

## Load and resilience

- **Bind variables, not literals.** Literals force a fresh parse for each distinct value, which strains the shared pool at peak and is also an injection risk. Bound values share one cursor. Bind peeking can still pick a plan from the first value seen; compare plans for typical and extreme values.
- **Readers never block writers** (row versions come from undo). Very long queries on busy tables can still fail with `ORA-01555` (snapshot too old).
- **Queues.** `SELECT ... FOR UPDATE SKIP LOCKED` for queue-style tables; `NOWAIT` to fail fast instead of waiting.
- **Paging.** Use `OFFSET ... FETCH` on 12c and later, `ROWNUM` before that. Keyset paging still beats both for deep pages.

## Injection

- **`EXECUTE IMMEDIATE`** with concatenation is the risk. Pass values with `USING`, and check identifiers with `DBMS_ASSERT` (e.g. `SIMPLE_SQL_NAME`) against an allowlist.
- **`OPEN ... FOR` with dynamic text** needs the same care.

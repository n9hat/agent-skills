# SQLite

## Reading plans

- `EXPLAIN QUERY PLAN <query>`.
  - `SCAN <table>` is a full scan.
  - `SEARCH <table> USING INDEX` is a seek.
  - `USE TEMP B-TREE FOR ORDER BY` / `GROUP BY` means a sort the index didn't cover.
- Seed with a recursive CTE: `WITH RECURSIVE n(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM n WHERE x < 100000) INSERT INTO t SELECT ... FROM n;`, then `ANALYZE;` (or `PRAGMA optimize;`) so the planner has statistics.
- The scratch database is a local file (`scratch-db.sh up sqlite`). `scratch-db.sh exec` runs `sqlite3` in safe mode (no shell commands, no `readfile`/`writefile`, no `ATTACH`) and refuses SQL that names `fsdir` or `zipfile`, the two built-in modules safe mode leaves open (exit 3: say so, and review that statement by reading it). A project's own migration tool is not covered by that: it runs as you. Use the same SQLite version as production where you can; planner behaviour changes between releases (`sqlite3 --version`).

## Indexes

- Type affinity matters. Comparing a `TEXT` column with an integer, or the other way round, can stop index use or change results.
- Composite indexes are used from the leftmost column. A covering index avoids the table lookup.
- Partial and expression indexes work, but the query must repeat the expression or predicate exactly.

## Locks and concurrency

- **One writer at a time.** Write transactions serialise on the whole database. A long write transaction blocks every other writer.
- **WAL mode.** `journal_mode=WAL` lets readers carry on while one writer writes; without it, a writer also blocks readers. It is set per database file and stays set.
- **Busy timeout.** Without a busy timeout (`PRAGMA busy_timeout`, or the driver's setting), a second writer fails at once with `SQLITE_BUSY` instead of waiting, and that shows up as errors under load.
- **Starting write transactions.** A transaction that reads first and writes later can fail when it tries to upgrade its lock. Start write transactions with `BEGIN IMMEDIATE`.

## DDL

- **Table rebuilds.** Many schema changes need a full table rebuild: create a new table, copy the rows, drop the old one, rename. Migration tools do this for you, but on a large table it is a full copy while holding the write lock.
- **Foreign keys** are enforced only when `PRAGMA foreign_keys = ON` is set on each connection.

## Injection

- Same rules as everywhere: bind values, allowlist identifiers.
- Make sure user input can never reach `ATTACH DATABASE` or extension loading.

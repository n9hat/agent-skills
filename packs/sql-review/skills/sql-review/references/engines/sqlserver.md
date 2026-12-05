# SQL Server

> **Not yet tested live.** `scratch-db.sh` support for SQL Server hasn't been run against the real image yet. If `full` mode fails to start or query it, report "live check not run: SQL Server scratch database not working" and keep the `quick` findings. `quick` mode is unaffected.

## Reading plans

- **Cost of one run:** `SET STATISTICS IO, TIME ON;` before the query, for logical reads and CPU time.
- **Actual plan:** `SET STATISTICS XML ON;` runs the query and returns the plan with actual rows.
- **Estimated plan:** `SET SHOWPLAN_XML ON;` returns the plan without running the query. Each `SET` must be the only statement in its batch, so put `GO` after it when using sqlcmd.
- **Warning signs:**
  - `Clustered Index Scan` or `Table Scan` on large tables;
  - a `Key Lookup` inside a loop (an index missing `INCLUDE` columns);
  - `CONVERT_IMPLICIT` in a predicate;
  - sort or hash spill warnings;
  - estimated vs actual rows far apart.
- **Parameter sniffing.** A plan compiled for an unusual parameter value can be reused for every value. Compare the plan for typical and extreme values.
- **Seeding.** Use `GENERATE_SERIES(1, 100000)` (SQL Server 2022+) or a cross join of a system view with `TOP (n)`, then `UPDATE STATISTICS t;`.
- **Real workload.** Query Store and `sys.dm_exec_query_stats` rank queries. `sys.dm_db_index_usage_stats` shows unused indexes. The missing-index views give hints, not decisions: check each against the plan and the write cost. Ask for the output rather than connecting.

## Indexes

- `INCLUDE` columns make a covering index without widening the key.
- Filtered indexes need the query's predicate to match; parameterised queries often can't use them.
- **Type mismatch kills seeks.** Many drivers send strings as `nvarchar` by default. Compared with a `varchar` column, that forces a conversion on the column side, and the index seek becomes a scan. Check the driver setting or the parameter type.

## Locks and DDL

- **Readers can block writers.** Under the default `READ COMMITTED` without `READ_COMMITTED_SNAPSHOT`, readers take shared locks, so readers and writers block each other. Check the database setting before reasoning about blocking.
- **Lock escalation.** After roughly 5,000 row locks in one statement, SQL Server escalates to a table lock. Big batch updates should run in chunks.
- **`NOLOCK` / `READ UNCOMMITTED`** can return rows twice, skip rows, or return uncommitted data. Flag it on any path where correctness matters.
- **Online index builds.** `CREATE INDEX ... WITH (ONLINE = ON)` avoids long blocking, but only in editions that have it. The Developer edition in the scratch container has every feature, so check what production runs before relying on online operations.
- **Schema-change locks.** Schema changes take a schema-modification lock that waits behind running queries and blocks new ones. Set `SET LOCK_TIMEOUT` in migrations.

## Load and resilience

- **Client timeouts.** The client's command timeout is the usual statement timeout; check it isn't left at "none".
- **Pooling.** Connection pooling is per connection string, so strings that differ slightly create separate pools.
- **Deadlocks.** The server picks a victim and returns error 1205. Code that retries must make the whole transaction safe to repeat.
- **tempdb.** Sorts and hashes that spill, temp tables, and row versions for snapshot isolation all land in tempdb, so heavy use slows everything.

## Injection

- `EXEC(@sql)` or `EXEC sp_executesql @sql` where `@sql` is built by concatenation is the risk. Use `sp_executesql` with a parameter list for values, and `QUOTENAME()` plus an allowlist for identifiers.

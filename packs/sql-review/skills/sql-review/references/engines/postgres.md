# Postgres (and TimescaleDB)

## Reading plans

- `EXPLAIN (ANALYZE, BUFFERS) <query>` runs the query and shows actual rows, loops and buffer reads. For writes, wrap it in `BEGIN; ... ROLLBACK;`.
- Warning signs:
  - `Seq Scan` on a large table;
  - estimated vs actual rows off by 10× or more (run `ANALYZE <table>` first, then look again);
  - `Sort Method: external merge` (a spill to disk);
  - `Heap Fetches` high on an index-only scan;
  - a `Nested Loop` with a large `loops=` count.
- Seed with `INSERT INTO t SELECT ... FROM generate_series(1, 1000000) g;` and then `ANALYZE t;`.
- For a real workload, `pg_stat_statements` ranks queries by total time. `pg_stat_user_indexes.idx_scan = 0` points at unused indexes. Ask for these numbers rather than connecting.

## Indexes and DDL locks

- Plain `CREATE INDEX` blocks writes to the table for the whole build. `CREATE INDEX CONCURRENTLY` doesn't, but it can't run inside a transaction block. Check whether the migration runner wraps each migration in one.
- Adding a column with a constant default is a metadata change. A volatile default (e.g. `now()` per row, `gen_random_uuid()`) rewrites the table.
- `ALTER COLUMN ... TYPE` usually rewrites the table. So does adding a `NOT NULL` column without a default to a populated table, which fails outright.
- New `FOREIGN KEY` and `CHECK` constraints scan the table under lock. Add them `NOT VALID`, then `VALIDATE CONSTRAINT` separately, which takes a weaker lock.
- Any DDL that needs an exclusive lock waits behind running queries, and every query that arrives after it waits behind it. Migrations should `SET lock_timeout` so they fail fast instead of stalling the app.
- An interrupted `CREATE INDEX CONCURRENTLY` leaves an invalid index under the intended name, and `IF NOT EXISTS` skips it on the next run. Check `SELECT indexrelid::regclass FROM pg_index WHERE NOT indisvalid;` after the build; drop an invalid one with `DROP INDEX CONCURRENTLY` and build again.
- `psql` reports a failed migration as success unless `-v ON_ERROR_STOP=1` is set (checked on psql 16.15). With `psql -f`, it carries on past the failed statement, applies the statements before and after it, and exits 0. With `psql -1 -f`, the failure rolls back the whole file, and it still exits 0. With `-v ON_ERROR_STOP=1` it stops at the error and exits 3. A deploy job that runs migrations through `psql` needs that flag to notice a failure.
- Index types: B-tree by default. GIN for arrays, JSONB containment and trigram search (`pg_trgm` for `LIKE '%x%'`). BRIN for very large tables sorted by time. Partial indexes need the query's `WHERE` to imply the index predicate.
- **Partial indexes under prepared statements.** Drivers such as asyncpg and JDBC send parameters (`brand_id = $1`), and after a few runs Postgres may switch to a generic plan that can't see the value. Check a partial index still gets chosen: `SET plan_cache_mode = force_generic_plan; PREPARE q(int) AS <query with $1>; EXPLAIN EXECUTE q(17);`. A predicate like `brand_id IS NOT NULL` is still provable from `brand_id = $1`; one like `status = 'open'` is only provable when the query has the same literal.

## Load and resilience

- Useful settings: `statement_timeout`, `lock_timeout` and `idle_in_transaction_session_timeout`, set per role or per connection.
- Long transactions, including idle-in-transaction sessions, keep old row versions alive. Tables and indexes then bloat and autovacuum falls behind.
- With a transaction-mode pooler in front (e.g. PgBouncer), session state doesn't survive between transactions: `SET`, advisory locks, `LISTEN`, temporary tables and, on older setups, prepared statements. Check for code that relies on it.
- `SELECT ... FOR UPDATE SKIP LOCKED` for queue tables.
- Advisory locks are per session: a pooled connection returned without unlocking keeps the lock.

## Injection

- In PL/pgSQL, `EXECUTE` with string concatenation is the risk. Use `format('... %I ... %L', ident, value)` or `EXECUTE ... USING`.
- `quote_ident` / `quote_literal` are the quoting functions.
- `set_config()` and `SET` built from input deserve the same suspicion.

## TimescaleDB

- **Chunk exclusion.** It needs a bound on the time column the planner can see. A constant, or a parameter on newer versions, works; a time filter applied only after a join or a function doesn't. Check the plan lists only the expected chunks.
- **Continuous aggregates (caggs):**
  - The refresh policy's start and end offsets define what is ever recomputed. Rows that arrive late outside that window never reach the aggregate.
  - `materialized_only = false` adds live raw data to the materialised data at query time. Mixing that with your own raw read double counts.
  - Caggs get no retention by default; give them their own retention policy.
  - Deleting raw rows only reaches the aggregate for buckets inside the refresh window, so erasure needs an explicit delete on the aggregate too.
- **Compression:**
  - Updates and deletes on compressed chunks are costly.
  - The compression job takes strong locks on the chunk it compresses, so long reads or refreshes holding that chunk make it wait, and everything behind it waits too.
  - Late inserts into compressed ranges are slower.
- **First run of a new aggregate.** The first refresh over a long window is one large job. Schedule it off-peak, or refresh in smaller windows by hand first.
- `time_bucket` buckets are UTC-aligned by default. A read that buckets in local time must not be mixed with UTC buckets.
- `first()` / `last()` give the value at the earliest or latest time per group without sorting each group.

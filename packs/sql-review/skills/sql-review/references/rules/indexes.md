# Rules: Indexes

Applies to: any change to a query's filters, joins or sort order, and any migration that creates, drops or rebuilds an index or constraint.

Each rule starts with its ID; use it in findings and on the 🟢 PASS line.

- **IDX-MISSING · Every new filter, join and sort has an index that serves it.** Column order matters: equality columns first, then the range column, then the sort column. In `full`, the plan on seeded data shows the index being used.
- **IDX-EXACT-MATCH · Partial and expression indexes match the query exactly.** The predicate or expression text must be one the planner can match. Pin it with a test when the query text lives in code and the index lives in a migration.
- **IDX-EXCESS · Not over-indexed.** Every index costs every insert and update, and on hot write tables that cost is real. Flag:
  - indexes whose leading columns repeat another index's;
  - indexes nothing reads;
  - single-column indexes on low-variety columns;
  - one index per column where one composite index would serve.
- **IDX-FK-CHILD · Foreign keys are indexed on the child side** when parents are deleted or their keys updated; otherwise each parent change scans the child table, or locks it.
- **IDX-BUILD · Building the index is safe at production size.** Find out what the build locks, how long it takes on the real row count, and whether the engine's online option is used. Check that option is allowed inside the project's migration runner and is available in the production edition.
- **IDX-INVALID-LEFT · A failed online build is not silently skipped.** An interrupted online index build (`CONCURRENTLY` or the engine's equivalent) can leave an invalid index behind under the intended name. A re-run guarded by `IF NOT EXISTS` then skips it and reports success, while queries keep scanning. Check validity after the build, or drop and rebuild when it is invalid.

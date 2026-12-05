# Rules: Query shape

Applies to: any change that adds or alters a query, an ORM call, or code that lists, searches or reports on data.

Each rule starts with its ID; use it in findings and on the 🟢 PASS line.

- **QRY-COLUMNS · Asks for what it needs.** Only the columns used and only the rows shown. Watch `SELECT *` on wide tables, and ORM loads of whole objects to read one field.
- **QRY-NPLUS1 · One query, not one per row.** A query inside a loop, or an ORM relation loaded lazily per item, turns one page view into hundreds of round trips. Batch it, join it, or load the relation up front.
- **QRY-SARGABLE · Filters the index can use.** A filter stops using an index when:
  - the indexed column is wrapped in a function (`lower(email)`, `date(created_at)`);
  - the column's type is cast implicitly to match a parameter;
  - a `LIKE` starts with `%`;
  - an `OR` spans different columns.
  Rewrite the filter, or index the expression exactly as the query writes it.
- **QRY-BOUNDED · Bounded.** User-facing lists have a limit with an upper cap. Time-series reads have both a lower and an upper time bound, so old partitions or chunks are skipped. `IN (...)` lists built from user input have a cap.
- **QRY-PAGING · Pages without skipping.** `OFFSET` gets slower the deeper the page, because skipped rows are still read. For deep or infinite lists use keyset paging: continue from the last row's sort key, with a unique tie-breaker column in both the `ORDER BY` and the cursor.
- **QRY-AGGREGATE · Counts and aggregates.** An exact `count(*)` over a large table on every request is a full scan in disguise. Several reads of the same window for different aggregates can usually be one scan. Sorting large groups to pick one value per group can spill to disk.
- **QRY-SAME-ANSWER · Same answer as before.** When a query is rewritten for speed, compare results on data with NULLs, ties, duplicates, empty ranges, time-zone edges and the row limit.
- **QRY-MATCH-UNIQUE · Lookups match the uniqueness rule.** A lookup must use the same rule as the constraint that makes it unique. A case-insensitive lookup against a case-sensitive unique key can return two rows, and "take the first" then picks an arbitrary account, possibly another tenant's. Make the constraint match the lookup (for example a unique index on the lower-cased value), and expect exactly one row.
- **QRY-ORDER-STABLE · Ordering is stable and says where NULLs go.** `ORDER BY ... LIMIT` without a unique tie-breaker returns ties in any order, so pages repeat or skip rows. In a descending sort many engines put NULLs first, so "most recent" lists can start with never-seen rows. Add a unique column last, and state NULL placement where the engine allows it.

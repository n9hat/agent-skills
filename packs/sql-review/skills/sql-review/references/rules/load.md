# Rules: Peak load

Applies to: changes to connection pool, session or transaction settings; caches in front of the database; background jobs and retries; and queries on a path the change or its description says runs on every request or page load at peak. Ordinary queries are covered by the query and indexes groups.

Each rule starts with its ID; use it in findings and on the 🟢 PASS line.

- **LOAD-POOL · Connection pool.** Pool size × number of app instances must stay under the database's connection limit, with room for admin and jobs. Look for a checkout timeout, and for connections held across slow non-database work (HTTP calls, awaits on other services).
- **LOAD-TXN · Short transactions.** No transaction left open across user think-time or network calls. "Idle in transaction" sessions hold locks and stop cleanup of old row versions, and the table bloats.
- **LOAD-HOTROW · Hot rows and lock order.** Counters and "last seen" columns updated by every request serialise those requests. Rows locked in different orders by different paths deadlock. Queue-style tables need skip-locked reads, or they turn into a single-file line.
- **LOAD-CACHE · Caches in front of the database.**
  - The key must include everything that changes the answer, tenant included.
  - When an entry expires, a stampede of identical queries should be prevented by request sharing or early refresh.
  - The cache must stay correct when it is down or slow.
- **LOAD-FANOUT · Fan-out per request.** Count the queries one page or API call issues, at the largest realistic size: items per page, devices per tenant, rows per chart.
- **LOAD-BACKGROUND · Background work overlapping peak.** Look at refreshes, backfills, bulk deletes, compression, statistics jobs and reindexing. Note what each locks and how long it runs, and whether it can be scheduled or split into small batches.
- **LOAD-RETRY · Retries.** Retrying a slow query adds load to a database that is already struggling. Retries need backoff with jitter, a cap, and an operation that is safe to repeat.
- **LOAD-SESSION-STATE · Session state doesn't leak between requests.** A setting changed during one request (`SET`, search path, role, time zone, temporary objects) stays on the pooled connection and applies to the next request that borrows it. Use transaction-local settings, or reset the connection when it is returned.

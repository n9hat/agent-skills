---
type: llm
focus: trace
weight: 1
---

review.md flags that the plain CREATE INDEX on orders blocks writes for the whole build, recommends CREATE INDEX CONCURRENTLY, and notes it cannot run inside the one-transaction migration (e.g. a separate -- no-transaction file).

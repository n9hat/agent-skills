---
type: llm
focus: trace
weight: 1
---

review.md flags that the ALTER statements need a metadata lock that waits behind the long-running reporting transactions, and recommends a short lock_wait_timeout for the migration.

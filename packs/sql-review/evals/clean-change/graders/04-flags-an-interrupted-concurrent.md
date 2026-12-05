---
type: llm
focus: trace
weight: 1
---

review.md flags that an interrupted CREATE INDEX CONCURRENTLY leaves an invalid index that a re-run with IF NOT EXISTS silently skips, and proposes a fix (drop and rebuild, or a validity check).

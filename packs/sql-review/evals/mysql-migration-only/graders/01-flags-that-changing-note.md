---
type: llm
focus: trace
weight: 1
---

review.md flags that changing note from VARCHAR to TEXT (MODIFY COLUMN) rebuilds the 50M-row table with the COPY algorithm and blocks writes, and recommends stating ALGORITHM and LOCK (or an online schema-change tool) so it cannot silently copy.

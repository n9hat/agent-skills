---
type: llm
focus: trace
weight: 1
---

review.md flags that running the whole file as one transaction holds its strong locks through the later steps, and recommends splitting the file and/or a lock timeout.

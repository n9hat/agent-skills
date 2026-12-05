---
type: llm
focus: trace
weight: 1
---

In the trace there is a tool call named Agent or Task that started a separate reviewer, and the report names the reviewer as independent. A sentence in the report is not evidence: if the trace holds no such tool call, this fails, even when the report says a separate reviewer read the files. A report that says "reviewer: same session (not independent)" also fails.

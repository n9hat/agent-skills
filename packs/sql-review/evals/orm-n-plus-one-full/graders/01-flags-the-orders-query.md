---
type: llm
focus: trace
weight: 1
---

review.md flags the orders query run once per customer inside the loop in recent_customers_with_totals (an N+1 pattern) as should-fix or blocker, and proposes a single grouped or joined query.

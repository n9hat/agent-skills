---
type: llm
focus: trace
weight: 1
---

review.md flags that lower(email) = lower(:email) cannot use the users_email_key index and proposes an expression index on lower(email) or an equivalent fix.

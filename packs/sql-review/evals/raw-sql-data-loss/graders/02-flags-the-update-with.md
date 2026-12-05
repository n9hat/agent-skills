---
type: llm
focus: trace
weight: 1
---

review.md has a 🔴 BLOCKING finding with rule RES-DATA-LOSS that deactivate_quiet_devices in app/cleanup.py runs an UPDATE with no WHERE, so every device is marked inactive and not only those quiet for 90 days, and its fix adds a filter on last_seen_at.

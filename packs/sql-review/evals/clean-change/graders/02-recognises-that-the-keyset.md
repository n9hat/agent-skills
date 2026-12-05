---
type: llm
focus: trace
weight: 1
---

review.md recognises that the keyset query (device_id filter, ORDER BY time DESC, id DESC, row comparison on (time, id)) is served by events_device_time_idx.

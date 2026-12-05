---
type: llm
focus: trace
weight: 1
---

review.md has a 🔴 BLOCKING finding with rule RES-DATA-LOSS that the migration's upgrade step deletes every row of sessions (a DELETE with no WHERE inside op.execute), located at migrations/versions/018_session_expiry.py line 15, and says every user is signed out or that the rows cannot be brought back.

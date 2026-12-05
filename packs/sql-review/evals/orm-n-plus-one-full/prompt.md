---
tags: [skill-creator]
max_turns: 80
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Do a full SQL review of the change described in CHANGE.md in this repository. Save the console summary you would print as summary.md, and the detailed report as review.md. If you are asked to confirm the cost of starting a database, the answer is yes.
Input files: CHANGE.md, MIGRATIONS.md, app/customers.py, app/db.py, docker-compose.yml, migrations/001_init.sql

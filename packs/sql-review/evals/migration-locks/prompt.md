---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Do a SQL review of the change described in CHANGE.md in this repository. Save the console summary you would print as summary.md, and the detailed report as review.md.
Input files: CHANGE.md, MIGRATIONS.md, app/db.py, app/orders.py, docker-compose.yml, migrations/001_init.sql, migrations/014_orders_region_and_state.sql

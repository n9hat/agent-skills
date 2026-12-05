# sql-review cheatsheet

| To | Run |
|---|---|
| Review my branch against main | `/sql-review` |
| Compare with another branch | `/sql-review --base develop` |
| Review a merge or pull request | `/sql-review --mr 68` (number or link; `--pr` is the same) |
| Review only some files or folders | `/sql-review app/orders/ migrations/` |
| Prove plan, index and lock claims | `/sql-review full` |
| Run with nobody to answer | `/sql-review --unattended` (automatic when `CI` is set) |
| Same, with proof | `/sql-review full --unattended --yes` |
| Save the report, or write JSON | add `--out [PATH]`, or `--json` |
| Run it in Codex | type `$sql-review` instead of `/sql-review` |

**Modes**
- `quick` (default): reads the SQL, ORM calls and migrations, needs only the repository, and marks plan claims "likely". About 4–5 min and 85–105k tokens in trials.
- `full`: quick, then proves those claims on a scratch database in Docker (SQLite: the `sqlite3` tool). About 6–11 min and 170k tokens. It shows the cost and asks first; the default is no, and `--yes` says yes in advance.

**Marks**
- 🔴 **Must fix:** wrong data, data loss, injection, or an outage on merge or deploy.
- 🟠 **Should fix:** a slowdown, lock or resilience gap that normal use or the deploy can trigger.
- 🟡 **Consider:** an improvement, or an exception your repository already records.
- 🟢 **Pass:** rules checked with no finding, which shows what the review covered.
- ❔ A question waiting on you. Findings tied to it aren't safe to fix automatically.
- Each finding says how sure it is: *plain in the code*, *worked out from the code*, *likely* (full can prove it) or *proven on a test database*. `RESULT` is FAIL on any 🔴. Read the `NOT CHECKED` line under it before you trust a PASS.

**Output**
- The console always gets a short summary.
- The detailed report (rule IDs, evidence, fix, how to verify) goes to `.reviews/sql-review.md` if you say yes at the start (default no; `--out` says yes). Older reports are kept as `sql-review-<date-time>.md`. `--json` writes `.reviews/sql-review.json` without asking.
- Unattended runs ask nothing, only report and never fix. They save nothing unless `--out` or `--json` is passed, and `full` needs `--yes` or it stays `quick`.

**Rule groups** (only the ones a change touches are read)
- `QRY-` N+1, filters that can't use an index, unbounded reads, paging, ordering, same answer after a rewrite
- `IDX-` missing, excess, safe builds, invalid leftovers
- `LOAD-` pool, transactions, hot rows, caches, fan-out, background jobs, retries, session state
- `RES-` timeouts, data loss, rollout-safe and re-runnable migrations, runner exit codes, growth, erasure
- `INJ-` bound values, allowlisted identifiers, dynamic SQL, privileges, leaks

**Scratch database** (full mode; `S=scripts/scratch-db.sh` in the skill folder)
```bash
$S up postgres --id rev1 --image postgres:16  # also --timeout SECONDS
$S exec rev1 "EXPLAIN ANALYZE SELECT ..."     # or SQL on stdin; --timeout
$S exec rev1 --var brand=17 < plan.sql        # psql/sqlcmd variables
$S url rev1                                   # full URL: only under env -i
$S down rev1                                  # --all --yes: all it started
```
Engines (`$S engines`): postgres, timescaledb, mysql, mariadb, sqlserver, oracle, sqlite. `--image` takes the engine's own repositories; any other image needs `--any-image`, after you have read its name. SQL Server and Oracle need `--accept-license` on `up`, which is your decision about the vendor's licence; neither has been tested live yet. Each database gets a random port bound to 127.0.0.1, and `down` deletes its data. Exit codes: 0 done · 1 failed (for `exec`: the SQL failed or timed out) · 2 usage · 3 refused.

**It never** edits your code, commits, pushes, posts comments, writes a file you didn't agree to (`--out` and `--json` count as agreeing), or touches a database it didn't start.

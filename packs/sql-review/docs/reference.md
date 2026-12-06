# SQL review pack: reference

Detail the [README](../README.md) leaves out. The one-page [cheat sheet](../skills/sql-review/CHEATSHEET.md) covers daily use.

## Reviewing a merge request

`--mr <link or number>` (or `--pr`, the same option) reviews a GitLab merge request or GitHub pull request directly: it fetches the change with plain git (no token), reviews it against the target branch, and never posts anything. Git can't tell which branch a merge request targets, so the skill assumes the default branch and marks it "(assumed)"; pass `--base develop` (or whichever) when it targets another one. Without git, the skill takes the scope from the paths you name or a change description.

## Outputs

- **On the console, a short summary for you**, in plain words: the result, the counts, one line per problem with where it is and what to do, how sure each one is, questions for you, then `RESULT` and `NOT CHECKED`. No rule IDs.
- **In a file, the detailed report** for you or an agent to fix from: `.reviews/sql-review.md`, with rule IDs, evidence, fix and verification for each finding. At the start of every run the skill asks whether to save it; the default answer is no, and `--out` answers yes in advance. Earlier reports are kept as `sql-review-<date-time>.md`.
- **With `--json`**, the same findings also go to `.reviews/sql-review.json` for tools such as a review bot or a fixing agent, without a question.
- **Unattended** means `--unattended` was passed or the `CI` environment variable is set. Then the skill asks nothing and only produces output; nothing is saved unless `--out` or `--json` is passed, and `full` needs `--yes` or it stays `quick`.

## Reading the detailed report

```
🔴 BLOCKING · RES-RUNNER-EXIT · MIGRATIONS.md:3 — a failed migration still exits 0
   evidence: psql -1 -f without -v ON_ERROR_STOP=1
   why: …   fix: …   verify: …
🟢 PASS · IDX-EXCESS, RES-GROWTH, INJ-BIND
❔ app/orders.py:4 (RES-ROLLOUT) — decision: what region do existing rows get?
RESULT: FAIL — 21 rules checked · 🔴 5 · 🟠 0 · 🟡 1 · ❔ 7
NOT CHECKED: load, injection (not touched) · production version unconfirmed
```

- **🔴 BLOCKING:** wrong data, data loss, injection, or an outage on merge or deploy. Fix before merging.
- **🟠 SHOULD FIX:** a real slowdown, lock or resilience gap that normal use or the deploy can trigger.
- **🟡 CONSIDER:** an improvement, or something your repository records as an accepted exception.
- **🟢 PASS:** the rules checked with no finding. This is what the review actually covered.
- **Rule IDs** (`QRY-`, `IDX-`, `LOAD-`, `RES-`, `INJ-`) point to the rule in `references/rules/`.
- **Location:** a line that exists today. A new file the fix creates is named in the fix.
- **How sure a finding is:** each evidence line starts with one word. The console summary says the same in plain words.
  - **evident:** plain in the code.
  - **reasoned:** worked out from the code, nothing run.
  - **likely:** a plan, index or lock claim from the code, which `full` can prove.
  - **checked:** proven on the scratch database in `full`; its "Live check" section says what was seeded and run.
- **Rules checked** in RESULT counts the rule IDs with a verdict (findings plus 🟢 PASS), so you can recount it from the report.
- **❔ Waiting on the author:** every question and decision a person must answer. A finding with an item here isn't safe to fix automatically.
- **Existing problems:** older issues found nearby. Listed, not counted, not accepted.
- **RESULT:** FAIL if there is any 🔴, otherwise PASS, with the counts. **NOT CHECKED** says what this review didn't cover; read it before trusting a PASS.

## The scratch database

`scripts/scratch-db.sh` starts, uses and removes a throwaway database:

```bash
scratch-db.sh up postgres --image postgres:18    # prints id=, engine=, url=
scratch-db.sh exec <id> "EXPLAIN ANALYZE SELECT ..."
scratch-db.sh down <id>
```

- **It only acts on databases it started.** Its containers are named `sql-review-<id>` and carry its own label; anything else with that name is refused (exit 3). SQLite files get an ownership marker that works the same way.
- **One container per review**, on a random port bound to 127.0.0.1, so parallel reviews never collide. Without `--id` the script makes one up. Re-running `up` with the same id reuses the database, and is refused when it asks for another image than the one that database was started from. `down --all --yes` removes everything it started (without `--yes` it only lists it).
- **SQLite runs in `sqlite3`'s safe mode** (no shell commands, no `readfile`/`writefile`, no `ATTACH`; needs sqlite3 3.37 or later). SQL that names the `fsdir` or `zipfile` modules, which safe mode leaves open, is refused, also when the word is in a comment or a column name. This narrows what reviewed SQL can do on your machine; it is not a sandbox.
- **The password stays out of transcripts.** `up` prints the URL with the password masked. `url ID` prints the full URL, meant to be used inside a command (`DATABASE_URL="$(scratch-db.sh url <id>)" ...`) rather than printed.
- **Licences stay your decision.** The SQL Server and Oracle images are under their vendors' licence terms. The script refuses them unless `--accept-license` is passed, and the skill tells the agent to ask you first.
- **Its state folder is yours.** SQLite scratch files live in `$TMPDIR/sql-review` (or `SQL_REVIEW_STATE`). A folder the script creates is for your user only. A folder that is a symbolic link or belongs to someone else is refused, by every command.

| Engine | Default image | Plan command |
|---|---|---|
| `postgres` | `postgres:18` | `EXPLAIN (ANALYZE, BUFFERS)` |
| `timescaledb` | `timescale/timescaledb:2.32.2-pg17` | `EXPLAIN (ANALYZE, BUFFERS)` |
| `mysql` | `mysql:8.4` | `EXPLAIN ANALYZE` |
| `mariadb` | `mariadb:11.4` | `ANALYZE FORMAT=JSON` |
| `sqlserver` | `mcr.microsoft.com/mssql/server:2022-latest` | `SET STATISTICS XML ON` |
| `oracle` | `container-registry.oracle.com/database/free:latest` | `DBMS_XPLAN.DISPLAY_CURSOR` |
| `sqlite` | none (local file) | `EXPLAIN QUERY PLAN` |

Pass `--image` with the image your project pins, so the review runs on the version you ship. An image is code that runs on your machine, so `--image` takes the engine's own repositories only (`postgres` also takes `timescale/timescaledb`); for any other, add `--any-image` yourself. The SQL Server and Oracle defaults are the vendors' rolling tags; pin a version with `--image` if you need the same one every time. Containers start with `no-new-privileges` and a cap on processes; they have network access, like any container.

## Use without installing

The skill folder is self-contained: `SKILL.md`, its references and templates, and one Bash script. To try it on a project without installing anything, point your agent at the folder, for example: "Follow `~/agent-skills/packs/sql-review/skills/sql-review/SKILL.md` to review this change." The agent runs `scripts/scratch-db.sh` by its path only in `full` mode.

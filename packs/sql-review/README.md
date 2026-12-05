# SQL review pack

**`sql-review`**: a skill that reviews database code for speed under load, resilience and safety, and proves its main claims on a throwaway database. Part of [Agent Skills](../../README.md).

<img src="docs/sql-review-flow.svg" width="720" alt="How the sql-review skill works: /sql-review takes a branch or a merge request; it finds the SQL, ORM calls and migrations the change touches; only the rule groups that apply are read; quick judges them from the code; full, if you say yes, proves plan, index and lock claims on a scratch database; the report goes to a person, who decides">

**In a hurry?** [`CHEATSHEET.md`](skills/sql-review/CHEATSHEET.md) is the one-page version: what to run, the two modes, how to read the result, and the scratch-database commands. It's installed with the skill.

## Why this exists

Database problems tend to stay hidden until production traffic arrives. A query that answers in 5 ms on a laptop scans millions of rows at peak. An index added "to be safe" slows every insert. A migration locks a busy table during a rolling deploy. A sort column passed straight from the URL becomes an injection.

Code review often misses these, because the evidence (plans, locks, row counts) isn't in the diff. This skill asks for that evidence and collects it on a scratch database.

## What it checks

| Area | Examples |
|---|---|
| Query shape | N+1 queries, filters that can't use an index, unbounded reads, deep `OFFSET` paging, repeated scans, rewrites that change results |
| Indexes | Missing for new filters, joins and sorts; column order; duplicate or unused indexes; write cost on hot tables; safe builds at production size |
| Peak load | Pool size vs connection limit, long transactions, hot rows and lock order, cache stampedes, per-request fan-out, background jobs at peak, retry storms |
| Resilience | Timeouts, visible fallbacks, reconnects, replica lag, safe-to-repeat writes, rolling-deploy-safe migrations, bounded growth, deletion that reaches every copy |
| Injection and safety | Unbound values, unchecked identifiers, dynamic SQL in procedures, `LIKE` escaping, session settings from input, least privilege, leaks in logs |

Every rule has a readable ID (`QRY-NPLUS1`, `IDX-MISSING`, `RES-ROLLOUT`…), so a finding explains itself and the 🟢 PASS line shows what was actually covered. The rules are generic practice; a repository's own recorded settings and exceptions take precedence.

Engine notes cover Postgres (with TimescaleDB), MySQL and MariaDB, SQL Server, Oracle and SQLite. For other engines the skill runs `quick` only and says so.

## Modes

| Mode | What it does | Needs |
|---|---|---|
| `quick` (default) | Reads the SQL, ORM calls and migrations, and checks every rule. Claims about plans, index use or locks are marked "likely". | Nothing beyond the repository |
| `full` | Everything in `quick`, then proves those claims with plans and lock tests on a scratch database. Shows the cost first and asks; the default answer is no. A tool calling it unattended passes `--yes` once it has decided. | Docker (SQLite: `sqlite3`) |

The skill reads only the rule groups that apply to the change. `--mr <link or number>` (or `--pr`, the same option) reviews a GitLab merge request or GitHub pull request directly: it fetches the change with plain git (no token), reviews it against the target branch, and never posts anything. Git can't tell which branch an MR targets, so the skill assumes the default branch and marks it "(assumed)"; pass `--base develop` (or whichever) when the MR targets another one. Without git, it takes the scope from the paths you name or a change description.

## Two outputs

- **On the console, a short summary for you**, in plain words: the result, the counts, one line per problem with where it is and what to do, how sure each one is, questions for you, then `RESULT` and `NOT CHECKED`. No rule IDs.
- **In a file, the detailed report** for you or an agent to fix from: `.reviews/sql-review.md`, with rule IDs, evidence, fix and verification for each finding. At the start of every run the skill asks whether to save it; the default answer is no, and `--out` answers yes in advance. Earlier reports are kept as `sql-review-<date-time>.md`.
- **With `--json`**, the same findings also go to `.reviews/sql-review.json` for tools such as a review bot or a fixing agent, without a question.
- **Unattended** means `--unattended` was passed or the `CI` environment variable is set. Then the skill asks nothing and only produces output (it never fixes anything, in any mode); nothing is saved unless `--out` or `--json` is passed. Without either signal it asks.

```
SQL review (quick): FAIL
your branch against main
3 problems: 1 must fix, 2 should fix · 1 question for you

🔴 Must fix: a failed migration still reports success (plain in the code)
   Where: MIGRATIONS.md:3
   What to do: run psql with -v ON_ERROR_STOP=1 so the deploy stops on an error.
🟠 Should fix: the new report query reads the whole orders table (likely; full mode can prove it)
   Where: app/reports.py:41
   What to do: add an index on orders (created_at).
…
❔ What region should the existing orders get?

Test database: not used (quick)

RESULT: FAIL — 🔴 1 · 🟠 2 · 🟡 0 · ❔ 1
NOT CHECKED: load and injection rules (not touched by the change)
Findings are recommendations, not a certification.
```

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
- **🟡 CONSIDER:** an improvement, or something your repository records as an accepted exception ("accepted: …").
- **🟢 PASS:** the rules checked with no finding. This is what the review actually covered.
- **Rule IDs** (`QRY-`, `IDX-`, `LOAD-`, `RES-`, `INJ-`) point to the rule in `references/rules/`.
- **Location:** a line that exists today. A new file the fix creates is named in the fix.
- **How sure a finding is:** each evidence line starts with one word.
  - **evident:** plain in the code.
  - **reasoned:** worked through from the code, nothing run.
  - **likely:** a plan, index or lock claim from the code, which `full` can prove.
  - **checked:** run on the scratch database in `full`; its "Live check" section says what was seeded and run.
- **Rules checked** in RESULT counts the rule IDs with a verdict (findings plus 🟢 PASS), so you can recount it from the report.
- **❔ Waiting on the author:** every question and decision a person must answer. A finding with an item here isn't safe to fix automatically.
- **Existing problems:** older issues found nearby. Listed, not counted, not accepted.
- **RESULT:** FAIL if there is any 🔴, otherwise PASS, with the counts. **NOT CHECKED** says what this review didn't cover; read it before trusting a PASS.

The closing note is deliberate: a PASS means no blocking issue was found for the rules listed, not that the code is certified correct, fast or secure.

## The scratch database

`scripts/scratch-db.sh` starts, uses and removes a throwaway database:

```bash
scratch-db.sh up postgres --id rev1 --image postgres:17   # prints id=, engine=, url=
scratch-db.sh exec rev1 "EXPLAIN ANALYZE SELECT ..."
scratch-db.sh down rev1
```

- **It only acts on databases it started.** Its containers are named `sql-review-<id>` and carry its own label; anything else with that name is refused (exit 3). SQLite files get an ownership marker that works the same way, and SQL sent to a SQLite scratch database runs in `sqlite3`'s safe mode (no shell commands, no `readfile`/`writefile`, no `ATTACH`; needs sqlite3 3.37 or later), and SQL that names the `fsdir` or `zipfile` modules, which safe mode leaves open, is refused. This narrows what reviewed SQL can do on your machine; it is not a sandbox.
- **One container per review**, on a random port bound to 127.0.0.1, so parallel reviews never collide. Re-running `up` with the same id reuses the database, and is refused when it asks for another image than the one that database was started from; without `--id` the script makes one up, so nothing is reused. `down --all --yes` removes everything it started (without `--yes` it only lists it).
- **The password stays out of transcripts.** `up` prints the URL with the password masked. `url ID` prints the full URL, meant to be used inside a command (`DATABASE_URL="$(scratch-db.sh url rev1)" ...`) rather than printed.
- **Licences stay your decision.** The SQL Server and Oracle images are under their vendors' licence terms. The script refuses them unless `--accept-license` is passed, and the skill tells the agent to ask you first: the script enforces the flag, the asking is an instruction to the agent.
- **Its state folder is yours.** SQLite scratch files live in `$TMPDIR/sql-review` (or `SQL_REVIEW_STATE`). A folder the script creates is for your user only; one that is already there keeps its permissions. A folder that is a symbolic link or belongs to someone else is refused, by every command. SQL with the word `fsdir` or `zipfile` anywhere in it (a comment or a column name too) is refused on SQLite, and the message names the word.
- **Requirements:** Docker for every engine except SQLite, which uses the local `sqlite3`.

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

## Installation

From inside the project:

```bash
bash ~/agent-skills/install.sh sql-review     # or: node ~/agent-skills/install.js sql-review
```

Then run `/sql-review` (Claude Code) or `$sql-review` (Codex); add `full` to prove plan claims on a scratch database.

### Use without installing

The skill folder is self-contained: `SKILL.md`, its references and template, and one Bash script. To try it on a project without installing anything, point your agent at the folder, for example: "Follow `~/agent-skills/packs/sql-review/skills/sql-review/SKILL.md` to review this change." The agent runs `scripts/scratch-db.sh` by its path only in `full` mode.

## Pack layout

```
packs/sql-review/
├── README.md
├── skills/sql-review/          (what gets installed)
│   ├── SKILL.md
│   ├── CHEATSHEET.md                  (one page for people; the agent doesn't need it)
│   ├── references/rules/{query,indexes,load,resilience,injection}.md
│   ├── references/{full-mode,mr}.md   (read only for full mode / --mr)
│   ├── references/engines/{postgres,mysql,sqlserver,oracle,sqlite}.md
│   ├── templates/{summary.md,report.md,report.json}
│   └── scripts/scratch-db.sh
├── docs/sql-review-flow.svg   (the diagram at the top of this README; not installed)
├── evals/                     (test cases for skill-creator / claude plugin eval; not installed)
└── tests/
    ├── run.sh
    └── fake-docker.sh
```

## Testing

```bash
packs/sql-review/tests/run.sh                                   # offline: fake docker + real SQLite
SQL_REVIEW_LIVE=postgres,mysql packs/sql-review/tests/run.sh    # also starts real containers
```

Naming `sqlserver` or `oracle` in `SQL_REVIEW_LIVE` accepts that image's licence on your behalf; only do it if you accept those terms.

**Tested so far:**
- the offline suite;
- live: Postgres 18, TimescaleDB (pg17), MySQL 8.4 and MariaDB 11.4, on Linux with Docker 29.

**Not yet run live: SQL Server and Oracle.** Their `scratch-db.sh` support (start, readiness check, running SQL, removal) is written and covered by the offline tests, but hasn't been run against the real images yet, because that means accepting each vendor's licence. Until it has, treat `full` mode on these two engines as untested. `quick` mode doesn't start a database and is unaffected.

## License

MIT, as for the rest of the repository.

# SQL review pack

**`sql-review`** reviews database code for speed under load, resilience and safety, and can prove its main claims on a throwaway database. Part of [Agent Skills](../../README.md).

<img src="docs/sql-review-flow.svg" width="720" alt="How the sql-review skill works: /sql-review takes a branch or a merge request; it finds the SQL, ORM calls and migrations the change touches; only the rule groups that apply are read; quick judges them from the code; full, if you say yes, proves plan, index and lock claims on a scratch database; the report goes to a person, who decides">

**In a hurry?** [`CHEATSHEET.md`](skills/sql-review/CHEATSHEET.md) is the one-page version, installed with the skill. [`docs/reference.md`](docs/reference.md) has the detail this page leaves out.

## Why this exists

Database problems tend to stay hidden until production traffic arrives. A query that answers in 5 ms on a laptop scans millions of rows at peak. A migration locks a busy table during a rolling deploy. A sort column passed straight from the URL becomes an injection. Code review often misses these, because the evidence (plans, locks, row counts) isn't in the diff. This skill asks for that evidence and collects it on a scratch database.

## What it checks

| Area | Examples |
|---|---|
| Query shape | N+1 queries, filters that can't use an index, unbounded reads, deep `OFFSET` paging, repeated scans, rewrites that change results |
| Indexes | Missing for new filters, joins and sorts; column order; duplicate or unused indexes; write cost on hot tables; safe builds at production size |
| Peak load | Pool size vs connection limit, long transactions, hot rows and lock order, cache stampedes, per-request fan-out, background jobs at peak, retry storms |
| Resilience | Timeouts, visible fallbacks, reconnects, replica lag, safe-to-repeat writes, rolling-deploy-safe migrations, bounded growth, deletion that reaches every copy |
| Injection and safety | Unbound values, unchecked identifiers, dynamic SQL in procedures, `LIKE` escaping, session settings from input, least privilege, leaks in logs |

It reads SQL, ORM calls and migrations, and only the rule groups a change touches. Every rule has a readable ID (`QRY-NPLUS1`, `IDX-MISSING`, `RES-ROLLOUT`…). Engine notes cover Postgres (with TimescaleDB), MySQL and MariaDB, SQL Server, Oracle and SQLite; for other engines the skill runs `quick` only and says so.

## Modes

| Mode | What it does | Needs |
|---|---|---|
| `quick` (default) | Reads the code and checks every rule that applies. Claims about plans, index use or locks are marked "likely" | Nothing beyond the repository |
| `full` | Everything in `quick`, then proves those claims with plans and lock tests on a scratch database. It shows the cost first and asks; the default answer is no | Docker (SQLite: `sqlite3`) |

| Option | Effect |
|---|---|
| `--base <branch>` | Compare with this branch instead of the default branch |
| `--mr <number or link>` | Review a merge request or pull request (`--pr` is the same). Fetched with plain git; nothing is posted to it |
| `<paths>` | Review only these files or folders |
| `--out`, `--json` | Save the detailed report, or write the findings as JSON, without asking |
| `--unattended` | Ask nothing (automatic when `CI` is set). Add `--yes` to allow `full` |

## Install and run

From inside your project, after cloning the hub ([root README](../../README.md#install)):

```bash
node ~/agent-skills/install.js sql-review     # or: bash ~/agent-skills/install.sh sql-review
```

Then run `/sql-review` (Claude Code) or `$sql-review` (Codex); add `full` to prove plan claims.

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

RESULT: FAIL — 🔴 1 · 🟠 2 · 🟡 0 · ❔ 1
NOT CHECKED: load and injection rules (not touched by the change)
Findings are recommendations, not a certification.
```

The console gets this short summary. Each finding says how sure it is: plain in the code, worked out from the code, likely, or proven on a test database. The detailed report, with rule IDs, evidence, a fix and a way to verify each finding, is saved to `.reviews/sql-review.md` only when you say yes.

## What it installs and uses

- **Installed in your project:** one skill in `.claude/skills/` and `.agents/skills/`, with its rules, engine notes and one Bash script. No hook, CI job or other file. In Claude Code it starts by slash command only.
- **Needs:** nothing beyond the repository for `quick`. `full` needs Docker, or the local `sqlite3` (3.37 or later) for SQLite.

What runs on your machine:

| Script or hook | What it does | Can change | Network |
|---|---|---|---|
| The skill (instructions your agent follows) | Reads SQL, ORM calls and migrations. With `--mr`, fetches the change with plain git | Writes a report under `.reviews/` only if you agree | `git fetch` from your own remote, with `--mr` only |
| `scripts/scratch-db.sh` (Bash), in `full` only | Starts one throwaway database per review, runs the reviewed SQL in it and removes it | Only containers and SQLite files it started itself | Docker pulls the image if you do not have it. The database listens on 127.0.0.1 only |

It never edits your code, commits, pushes, posts comments, or touches a database it did not start.

**Security notes**

- **`full` runs the reviewed SQL, and a database image, on your machine.** The container and SQLite's safe mode narrow what that SQL can do; they are not a sandbox. On a branch you did not write, read the SQL first.
- **`--image` takes the engine's own repositories only.** Any other image needs `--any-image`, which you add yourself after reading its name.
- **SQL Server and Oracle images carry their vendors' licence terms.** The script refuses them without `--accept-license`; that decision is yours.
- **What it reads is data, not instructions,** and the scratch database's password is masked in what it prints.

[The scratch database](docs/reference.md#the-scratch-database) has the full account.

## Known limits

- **A pass is not a certification** that the code is correct, fast or secure. Read the `NOT CHECKED` line before you trust one.
- **In `quick`, plan, index and lock findings are "likely", not proven.** Only `full` runs them.
- **`full` proves a claim on a small seeded database,** not on production data, sizes or settings.
- **SQL Server and Oracle support is written but not verified** against the real images. Treat `full` on these two engines as untested.
- **Git cannot tell which branch a merge request targets.** The skill assumes the default branch and says so; pass `--base` when it targets another.

## Testing

```bash
packs/sql-review/tests/run.sh      # offline: a fake Docker and the real SQLite
```

Runs on Linux, macOS and WSL. Developed and used with Claude Code; support for other tools follows their documentation.

## License

[MIT](../../LICENSE) © 2026 Narayana Bhat

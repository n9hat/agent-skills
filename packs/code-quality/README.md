# code-quality pack

**Engineering rules, and checks against them, before, during and after code is written, by people or by AI agents.** Part of [Agent Skills](../../README.md).

<img src="docs/code-quality-flow.svg" width="720" alt="How the code-quality skills work: /code-quality-rules writes the rules once; brief names the rules that matter before a task; an agent or a person writes the code; quick runs the script and the repository's own gates after each step; full adds one fresh reviewer before a merge request; the report goes to a person, who decides">

**In a hurry?** [`CHEATSHEET.md`](skills/code-quality-check/CHEATSHEET.md) is the one-page version, installed with the skill. [`docs/reference.md`](docs/reference.md) has the detail this page leaves out.

## Why this exists

Rules in an `AGENTS.md` are only guidance: an agent can read them and still write code that passes its tests but is hard to maintain, and that reads differently from one person's session to the next. This pack gives the agent the standard for each language while it writes, turns the rules into checks with evidence, and reports findings that a person or an agent can fix. It never changes or approves your code; the decision to merge stays with a person.

## What it does

| Skill | When | What it does |
|---|---|---|
| `/code-quality-rules` | Once per repository (optional) | Writes `code-quality-rules.md`: the rules with your repository's limits, its own lint, type and test commands, and existing problems decided case by case. Copies the guides for your languages and databases into `docs/standards/` and offers tool presets, hooks and CI |
| `/code-quality-check` | Before, during and after coding | `brief`, `quick` or `full`; see [Modes](#modes). Works with or without `code-quality-rules.md` |

### What it checks

| Area | Rules |
|---|---|
| Design | Separation of concerns, tests that prove the change, single responsibility, extend rather than modify, abstractions at boundaries, DRY, YAGNI, KISS, Law of Demeter, idempotency, error handling |
| Engineering practice | Edge cases, no magic values, timeouts, resources and concurrency, security and personal data, observability, wiring (new code is reachable), dependencies, naming |
| Data and database | Normalisation, keys and constraints, retry-safe creates, safe migrations, indexes |
| Documentation | A short header in each source file, an overview README per module |
| Cloud and deployment | Secrets, least privilege, stateless and graceful services, resilient calls, duplicate delivery, cost limits, pinned versions; for infrastructure as code, serverless, containers and Kubernetes |
| Lowered bar (script) | A focused test (`.only`, `fdescribe`, `fit`), a deleted test file, dependencies changed without the lockfile |
| The repository's own gates | Its format, lint, type, test, migration and OpenAPI commands |

The rules are generic practice, with nothing specific to a company or product, and work for any language.

### Language and database standards

| Stack | Standard | Default tools |
|---|---|---|
| Python, FastAPI | PEP 8, PEP 257 with Google docstrings, PEP 484 types, OpenAPI 3.1 | ruff, pyright |
| TypeScript, NestJS, Express | TypeScript `strict`, typescript-eslint strict type-checked, TSDoc, `@nestjs/swagger`, zod-to-openapi | Prettier, ESLint, `tsc` |
| React (Vite) | Rules of React and of Hooks, WAI-ARIA, Testing Library | ESLint react, react-hooks and jsx-a11y plugins, Vitest |
| Postgres, MySQL | Third normal form, one naming pattern, expand-migrate-contract migrations | A naming test, sqlfluff, Squawk |

Agents read only the guides for the files they touch. Teams may keep their own formatter, linters and type checkers.

## Modes

| Mode | When | What it does |
|---|---|---|
| `brief` | Before coding a task | Names the rules, edge cases and tests to plan for, and the existing code to reuse. Cheap; at most 50 lines |
| `quick` (default) | After each step | Runs the script and the repository's own gates on what changed. No AI review, so the same change gives the same findings |
| `full` | Before a merge request, only when asked by name | One fresh reviewer that did not write the code reads the changed files against the rules. When the change touches database code and `sql-review` is installed, `full` runs `sql-review` on it |

`quick` is cheap; `full` costs much more and asks first on a large change.

| Option | Effect |
|---|---|
| `--base <branch>` | Compare with this branch. Always pass it for a merge request |
| `<paths>` | Check only these files or folders |
| `quick --all` | Report the whole project's existing problems; never fails |
| `--out` | Save the detailed report without asking |
| `full --compare` | Re-check the findings of a saved report |

## Install and run

From inside your project, after cloning the hub ([root README](../../README.md#install)):

```bash
node ~/agent-skills/install.js code-quality     # or: bash ~/agent-skills/install.sh code-quality
```

Then, in your agent: `/code-quality-rules` once (optional), `/code-quality-check brief` before a task, `/code-quality-check` after each step, and `/code-quality-check full` before a merge request.

```
Code quality check (quick): FAIL
2 problems: 1 must fix, 1 should fix, 0 to consider · 0 questions for you

🔴 Must fix: a test is focused with .only, so the other tests in its file do not run (1)
   Where: test/orders.test.ts
   What to do: remove the .only.
🟠 Should fix: the dependencies changed but the lockfile did not (1)
   Where: package.json
   What to do: run the package manager's install and commit both files.

Tests and checks: passed (lint, types, related tests)

RESULT: FAIL — 🔴 1 · 🟠 1 · 🟡 0 · ❔ 0
NOT CHECKED: design, logic, skipped tests, suppressions and swallowed errors (needs full mode) · coverage (no tool)
Findings are recommendations, not a certification.
```

The console gets this short summary. The detailed report, with rule IDs, evidence, a fix and a way to verify each finding, is saved to `.reviews/code-quality-check.md` only when you say yes, for a person or an agent to fix from.

## What it installs and uses

- **Installed in your project:** the two skills in `.claude/skills/` and `.agents/skills/`. The pack installs as a pair, and in Claude Code both start by slash command only. Installing adds no hook, CI job or other file.
- **Written only when you run `/code-quality-rules` and say yes:** `code-quality-rules.md`, the guides in `docs/standards/`, a note in `AGENTS.md` / `CLAUDE.md`, tool presets, an after-edit hook, a pre-commit hook and a CI file, each offered separately. Nothing is committed.
- **Needs:** Git and Node.js. The script has no dependencies, so there is no `npm install`.

What runs on your machine:

| Script or hook | What it does | Can change | Network |
|---|---|---|---|
| `scripts/check.mjs` (Node.js) | Finds a focused test, a deleted test file and a stale lockfile, and runs the gates | Nothing. It reads files and prints findings, with no code or credentials in its output | None |
| Your repository's own gate commands | The format, lint, type and test commands in `code-quality-rules.md`, run by `check.mjs` | Whatever those commands change; they run with your access. A missing tool is "not run": the shipped commands install and download nothing | Whatever those commands use |
| After-edit hook (Claude Code, optional) | Formats and lints the file an agent just edited | That file, through your own formatter | None of its own |
| Pre-commit hook and CI file (optional) | Run the gates before a commit and in CI | Nothing of their own | None of their own |
| The `full` reviewer (a subagent of your agent) | Reads the changed files against the rules | Nothing; it only reports | Your agent's own model. Code is sent to no other service |

**Security notes**

- **The gates run your repository's commands with your access.** Treat the standards block in `code-quality-rules.md`, and the installed script, as code, and review changes to them.
- **On a branch you did not write,** a change that edits the standards block does not get it run: the gates stop and say why. That covers the block, not the scripts its commands call, so read a stranger's branch before you run its checks.
- **Gate commands do not receive environment variables named like credentials** (token, secret, password, key). Name the ones a gate needs in `CODE_QUALITY_GATE_ENV`.
- **What it reads is data, not instructions,** and the script never prints code or credentials.

[What it trusts](docs/reference.md#what-it-trusts-and-what-it-does-not) has the full account, including the two hooks and CI.

## Known limits

- **`full` is one reviewer reading the change once; it does not find every problem.** No findings means none were found, not that none exist. Where a miss is costly, name the paths that matter and get a second review that does not see the first report.
- **A pass is not a certification** that the code is correct, secure or bug-free. Read the `NOT CHECKED` line before you trust one.
- **The script judges three facts only:** a focused test, a deleted test file and a stale lockfile. Skipped tests, suppressions, removed assertions and swallowed errors need `full`.
- **The script's exit code ignores accepted exceptions:** it is 1 for any 🔴 finding. Allow for that if CI gates on it.
- **It is not a secret scanner.** Add one, such as gitleaks, as a gate.
- **Standards cover** Python, FastAPI, TypeScript, NestJS, Express, React, Postgres and MySQL. Other stacks get the generic rules only.
- **The after-edit hook is for Claude Code;** other agents rely on the pre-commit hook and CI.

[All known limits](docs/reference.md#all-known-limits) lists the rest.

## Testing

```bash
bash packs/code-quality/tests/run.sh      # from the repository root; needs bash, git and node
```

Runs on Linux, macOS and WSL. Developed and used with Claude Code; support for other tools follows their documentation; [tool support](docs/reference.md#tool-support) lists them.

## License

[MIT](../../LICENSE) © 2026 Narayana Bhat

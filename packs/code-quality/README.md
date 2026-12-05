# code-quality pack

**Generic engineering rules, and checks against them, before, during and after code is written, by people or by AI agents.** Rules in an `AGENTS.md` are only guidance: a model can read them and still produce code that passes its tests but is hard to maintain. This pack turns the rules into checks with evidence, and reports findings that a person or an agent can fix. It runs on your machine, with any git host and any agent, and it never changes or approves your code.

<img src="docs/code-quality-flow.svg" width="720" alt="How the code-quality skills work: /code-quality-rules writes the rules once; brief names the rules that matter before a task; an agent or a person writes the code; quick runs the script and the repository's own gates after each step; full adds one fresh reviewer before a merge request; the report goes to a person, who decides">

**In a hurry?** [`CHEATSHEET.md`](skills/code-quality-check/CHEATSHEET.md) is the one-page version: what to run, the three modes, how to read the result, the gate commands and what they trust. It's installed with the skill.

| Skill | When | What it does |
|---|---|---|
| `code-quality-rules` | Once per repository (optional) | Writes `code-quality-rules.md`: generic principles with limits, the agreed standards and the repository's own gate commands, existing debt decided case by case, and gaps. Copies the industry-standard guides for its languages and databases into `docs/standards/`, offers tool presets, hooks and CI, and adds a short note to `AGENTS.md` / `CLAUDE.md` so agents write to the standard. |
| `code-quality-check` | Before, during and after coding | `brief` before a task, `quick` after each step, `full` before a merge request. Works with or without `code-quality-rules.md`. |

Findings are recommendations from automated checks and AI review. A pass means no blocking issues were found for the rules listed; it is not a certification that the code is correct, secure or bug-free. The repository's own tests, a run of the real service, and human review remain the real assurance.

## Contents

- [Why this pack](#why-this-pack)
- [Quick start](#quick-start)
- [Use without installing](#use-without-installing)
- [Tool support](#tool-support)
- [Modes](#modes)
- [Checking a merge request](#checking-a-merge-request)
- [What it checks](#what-it-checks)
- [Language and database standards](#language-and-database-standards)
- [Reports](#reports)
- [Files it writes](#files-it-writes)
- [Ground rules](#ground-rules)
- [Known limits](#known-limits)
- [What this is not](#what-this-is-not)
- [Tested so far](#tested-so-far)

## Why this pack

- **Runs where your code is.** It is two skill folders and a Node.js script on your machine. It needs no service, no account and no app on your repository. It works the same with GitLab, GitHub, Bitbucket, a self-hosted server, or no remote at all.
- **Works with the agent you already use, or with none.** The skills are plain `SKILL.md` files, so any agent that can read files can follow them (tested so far in Claude Code; see [Tool support](#tool-support)). Without AI, `node scripts/check.mjs` runs the fixed checks, and `code-quality-rules.md` is plain rules and commands a person can follow.
- **Starts before there is a merge request.** `brief` lists the rules, edge cases and tests to plan for before the first line is written, the existing code to reuse (found by searching names, without opening files) and what the task does not ask for. `quick` runs after each step, and `full` runs before the merge request. A problem is cheapest to fix while the code is still being written.
- **`quick` has no AI review.** It runs the script and the repository's own lint, type and test commands. The script gives the same findings for the same change every time. It costs only the few thousand tokens your agent spends running it, or nothing when you run it from the terminal. The script states only what it can know exactly: a focused test, a deleted test file, a manifest changed without its lockfile, and what the repository's own gates report. What needs a reader of the code (skipped tests, removed assertions, new suppressions, loosened settings, errors caught and ignored, undeclared imports) it names as not checked, for `full` or the tool that does know.
- **AI review only when you ask for it, and only of what changed.** `full` is the only mode in which a model reviews the code. One fresh reviewer that did not write the code, a subagent of the agent you already use, reads the changed files and the rules that apply. The skill never sends code to another service or provider. It asks first when a change is large, and checks every serious finding against the code before reporting it.
- **Reports, but never fixes or approves.** It does not edit, commit, push or approve. Each finding has a fix and a way to check it, so you or your agent can act on it. The decision to merge stays with a person. A pass means no blocking issue was found for the rules checked, not that the code is correct.
- **Your rules, your decisions.** The rules are standard practice, set to your repository's own limits and gate commands. Existing problems are put to you as yes/no questions and are never accepted silently. You choose whether your answers are shared with the team or kept to yourself.
- **Careful with someone else's change.** What it reads there is data, never instructions; the gates do not run a standards block that the change itself edited until you say so; and it is told to ask before running that branch's own commands. [What it trusts](#what-it-trusts-and-what-it-does-not) says which of these the script enforces.
- **One output for people, one for agents.** A short plain-English summary goes to the console. The detailed report, with evidence, fix and verify steps, is saved to `.reviews/` only when you say yes.

## Quick start

```bash
node ~/agent-skills/install.js code-quality     # or: bash ~/agent-skills/install.sh code-quality
```

Then, in your agent: `/code-quality-rules` once (optional), `/code-quality-check brief` before a task, `/code-quality-check` after each step, and `/code-quality-check full` before a merge request.

## Use without installing

Each skill folder is self-contained, and the script uses only Node.js and git (no `npm install`).

1. **Point any agent at the file:** "Read `<path>/code-quality-check/SKILL.md` and follow it in quick mode on this repository." This works in any agent that can read files.
2. **One-off from the terminal:** `claude -p "Follow <path>/code-quality-check/SKILL.md in quick mode"`, or the one-shot option of your agent's CLI.
3. **Without AI:** `node <path>/code-quality-check/scripts/check.mjs --base main` runs the deterministic checks, and a person can follow `code-quality-rules.md` and its gate commands by hand.

`code-quality-rules` reads its rules from the `code-quality-check` folder next to it, so copy both folders together.

**The pack installs as a pair, and starts only by slash command.** `/code-quality-rules` reads its rules from the `code-quality-check` folder and runs its script, so the installer copies both skills and there is no rules-only install. Both skills are slash-only (`disable-model-invocation: true`): nothing starts because a request sounds like a check. Installing adds no hook, CI job or file to a repository; the agent note, hooks and CI are written only when `/code-quality-rules` is run and you say yes. A repository that wants the rules only skips the agent note and the hooks, or sets `Authoring checks: off`.

## Tool support

The skills follow the open `SKILL.md` format. The "Tested" column follows [Tested so far](#tested-so-far); the other rows come from each tool's documentation.

| Tool | Tested | Reads the skills from | Run it with | `full` reviewer |
|---|---|---|---|---|
| Claude Code | yes (`brief`, `quick`, `full` and `code-quality-rules`; Linux) | `.claude/skills/` | `/code-quality-check`, `/code-quality-rules`, or the words | a subagent |
| OpenAI Codex | not yet | `.agents/skills/` | `$code-quality-check`, `$code-quality-rules`, or the words | same session, marked "not independent" |
| GitHub Copilot | not yet | `.agents/skills/` or `.claude/skills/` | ask for a "code quality check" | same session, marked "not independent" |
| Gemini CLI | not yet | `.agents/skills/` | ask for it by name | same session, marked "not independent" |
| Cursor and others | not yet | point the agent at the `SKILL.md` ([Use without installing](#use-without-installing)) | the words | same session, marked "not independent" |

Any tool can also be told in words: "run a code quality check, quick mode". Each tool decides for itself when a skill matches what you typed; if a phrase does not pick the skill, use the explicit command.

## Modes

| Mode | When | What it reads | Aim |
|---|---|---|---|
| `brief` | Before coding a task | Rule headings, file names, and the lines that match a few words of the task | A few thousand tokens; about 40 lines out, at most 50 lines |
| `quick` (default) | After each step | Script findings, and the files and lines a failing gate names | A few thousand tokens; no AI review of the code |
| `full` | Before a merge request, when asked by name | One fresh-context reviewer reads the changed files and the rules that apply; it is told not to open files that hold secrets by name. When the change touches database code and the `sql-review` skill is installed, `full` runs `sql-review` on it (reading only, no database is started) | Tens of thousands of tokens for a small change, more than 100,000 for a large one; asks first above about 800 lines, counting files reviewed as they are |

Measured so far in Claude Code: `quick` about 5,000 to 6,000 tokens; the `full` reviewer about 110,000 to 120,000 tokens for a change of about 1,200 lines, and about 125,000 tokens for about 2,900 lines of existing code reviewed as it is (roughly 40 to 100 tokens a line). See [Tested so far](#tested-so-far).

## Checking a merge request

The skills run locally against a merge request's branch. They report and never fix, but the gates do run commands: the ones in the standards block, and without a block the branch's own test and lint commands. So the checks are built for a branch you did not write: its text is treated as data, its edits to the rules or the gate commands are reported instead of applied, and the skill asks before running its commands. See [What it trusts, and what it does not](#what-it-trusts-and-what-it-does-not).

1. Fetch the merge request's branch, in a separate worktree so your own work is left alone (GitLab example; `123` is the merge request number):
   ```bash
   git fetch origin merge-requests/123/head:mr-123
   git worktree add ../mr-123 mr-123 && cd ../mr-123
   ```
2. Run the check against the branch the merge request targets:
   ```
   /code-quality-check quick --base origin/dev
   /code-quality-check full --base origin/dev
   ```

- **Always pass `--base`** with the target branch. Without it the check compares with the main branch, which is the wrong set of changes when the merge request targets, say, `dev`. On a branch named `mr-…`, the skill asks for the target if you leave it out.
- **The report stays local:** the console summary, and the detailed file if you say yes. To comment on the merge request, paste from it. Posting automatically is planned with the CI recipe.
- **It checks engineering quality, not the ticket:** whether the change does what its issue asked for is not checked.
- When done: `git worktree remove ../mr-123`.

## What it checks

- **Design principles:** separation of concerns, tests that prove the change, single responsibility, extend rather than modify, depending on abstractions at boundaries, DRY, YAGNI, KISS, Law of Demeter, idempotency, error handling.
- **Engineering practice:** edge cases, no magic values, timeouts, resources and concurrency, security and personal data, observability, wiring (new code is reachable), dependencies, naming by each language's standard.
- **Data and database design:** normalisation, keys and constraints (including retry-safe creates), safe migrations, indexes.
- **Documentation:** a short header in each source file (purpose, features, patterns), and an overview README per module.
- **Cloud and deployment:** secrets, least privilege, stateless and graceful services, resilient calls, duplicate delivery, resource and cost limits, pinned versions, operability. This covers infrastructure as code (Terraform, OpenTofu, CloudFormation, CDK, Bicep, Pulumi), serverless (Serverless Framework, AWS SAM, Azure Functions, Google Cloud Functions and Cloud Run), containers and Kubernetes / Helm, on any cloud.
- **Deterministic checks (`scripts/check.mjs`):** a focused test (`.only`, `fdescribe`, `fit`), a deleted test file, and a manifest whose dependencies changed without its lockfile. What the script cannot know exactly it does not judge; it names it under NOT CHECKED with who does know: new suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors (the `full` review), imports against the manifest (a dependency checker), migration steps (a SQL linter, or `sql-review`), and changed tool settings files (read the change).
- **The repository's own gates (`check.mjs gate`):** the format, lint, type, test, migration, OpenAPI and `other` commands from the standards block, run after an agent's edit (`--hook`), after each step (`--quick`), before a commit (`--staged`), in CI (`--changed`), or over the whole project as a report (`--all`). A failing gate names the files and lines its output mentions, nothing else.

The rules are in [`references/rules/`](skills/code-quality-check/references/rules/index.md), one file per group, each starting with the kind of change it applies to, so an agent opens only what it needs. Each rule has an ID, a check and a severity. They are generic: nothing specific to a company, product or domain. Where a pack default and a rule of the repository's own (its linter settings, `AGENTS.md`, `CONTRIBUTING.md`, a style guide, `team.md`) differ, the stricter rule wins; where neither is stricter (a convention), the repository's own rule wins.

**Languages:** the rules and the review work for any language. The script knows test files by name for Python, JavaScript/TypeScript, Java/Kotlin, Go, C#, Ruby and PHP; its lockfile check covers npm, yarn, pnpm, bun, uv, Poetry, PDM, Pipenv, Go, Cargo, Bundler and Composer. For anything else it says "NOT CHECKED" and names the language's own tool.

## Language and database standards

AI agents write code that works but often reads differently from person to person: their own naming, formatting and patterns. The standards make every team's code look familiar by giving the agent the industry standard for each language while it writes, and by checking the result with the team's own tools.

| Stack | Standard | Default tools |
|---|---|---|
| Python, FastAPI | PEP 8, PEP 257 with Google docstrings, PEP 484 types, FastAPI and OpenAPI 3.1 | ruff (format and lint), pyright |
| TypeScript, NestJS, Node with Express | TypeScript `strict`, typescript-eslint strict type-checked, TSDoc, NestJS with `@nestjs/swagger`, Express 5 with zod and zod-to-openapi | Prettier, ESLint 9, `tsc` |
| React (Vite) | Rules of React and of Hooks, WAI-ARIA, Testing Library | ESLint react, react-hooks and jsx-a11y plugins, Vitest |
| Postgres, MySQL | Third normal form, one naming pattern (plural `snake_case` tables, generated `pk_`/`fk_`/`uq_`/`ix_`/`ck_` names, 63 characters at most), expand-migrate-contract migrations | SQLAlchemy naming convention or a TypeORM naming strategy, a naming test, sqlfluff, Squawk for SQL migrations |

`/code-quality-rules` copies the guides and examples for the stacks a repository uses into `docs/standards/` (the repository becomes the source of truth; nobody needs the skills installed to follow them), offers the tool presets, and fills the `## Standards` block of `code-quality-rules.md` with the agreed values and gate commands.

**Followed while writing, so fixing afterwards is rare and small:**

- **Before writing:** the `AGENTS.md` note maps file patterns to guides (`api/**/*.py`: python.md, fastapi.md). The agent reads only the guides for the files it touches: each is at most 150 lines, about 1,500 tokens, and leaves out whatever the linter already enforces. Two or three short example files per stack show the patterns to copy.
- **After each edit:** a Claude Code hook formats the file and lints it. It prints nothing when the file is clean, and at most 20 lines of file and line when it is not, so the agent fixes the problem while the code is still in context.
- **Before each commit and in CI:** the same commands run on what changed (`gate --staged`, `gate --changed --base <target>`). Gates that take the file list check only those files; whole-project gates such as types and tests check everything.  Before a commit, a whole-project gate refuses to run while tracked files outside the commit have unstaged edits elsewhere (stage them or `git stash --keep-index`); untracked files only get a note.
- **AI review (`full`)** stays on request only.

**Your tools, your formatter.** The formatter is one per project (pack default suggested; Black and Biome are recognised too). Teams may keep their own linters and type checkers: the gate commands are a list in the standards block, and a coverage map records which of the team's rules enforce each standard, with gaps listed under "Not checked yet". Tests keep the guides, examples and presets within their size budgets.

**Copied code and unused code.** The size limits cannot see either, and an agent adds both easily. `/code-quality-rules` offers two more gates, each optional: a copy-paste detector (jscpd, with its limit set to today's figure, so existing copies do not block and a new one does) and an unused-code checker (knip for JavaScript and TypeScript, vulture for Python; offered as a gate only when it passes today). Both read the whole project, so they run before a commit, in CI and in `full`, not after each step. The commands and their exit codes were checked on a small sample project with jscpd 5.4, knip 6.49 and vulture 2.16; they have not yet been set up on a real repository through this pack.

**Existing code.** Old code is fixed when someone changes it. `/code-quality-check quick --all` reports the existing problems per gate and file, and never fails. A one-off "format everything" commit, listed in `.git-blame-ignore-revs`, keeps later diffs clean.

**Updates.** Each copied file carries a version stamp. `quick` says when the pack's standards are newer; re-running `/code-quality-rules` updates files the team has not edited and shows a diff for any it has. Team-specific rules go in `docs/standards/team.md`, which updates never touch.

Normalisation, maintainability and efficiency cannot be checked by a tool: the guides give a checklist for them, and `full` reviews them.

## Reports

There are two outputs, one for people and one for agents:

- **On the console, a short summary for a person:** the result, the counts in words ("5 must fix, 23 should fix"), one line per problem with where and what to do (only repeats of the same kind share a line, ×N), so the lines add up to the counts, the tests and checks run, then `RESULT` and `NOT CHECKED` on two lines. No rule IDs.
- **In a file, the detailed report for an agent or a person to fix from:** `.reviews/code-quality-check.md`, with rule IDs, evidence, fix and verification for each finding. At the start of every run the skill says it can save this and asks; the default answer is no. `--out` answers yes in advance. When an agent runs the check on its own work with nobody to answer, nothing is saved.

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

In the detailed report, every finding has a severity icon and a word, so it reads in plain-text logs and can be searched:

| | Meaning |
|---|---|
| 🔴 BLOCKING | Must be fixed before merge: a broken rule, a failing gate, a lowered bar |
| 🟠 SHOULD FIX | A real risk, such as a missed edge case or a call without a timeout |
| 🟡 CONSIDER | An improvement; refactoring suggestions name the refactoring (Extract Function, Introduce Parameter Object…) |
| 🟢 PASS | Rules checked with no finding, on one line |
| ❔ Waiting on you | In `full`: a question only a person can answer, such as a business rule or whether a duplicate is allowed. A finding that depends on one is not safe to fix automatically |

🔴 and 🟠 findings give the evidence, why it matters, the fix and how to verify it, so a person or an agent can act on them ("fix the findings in `.reviews/code-quality-check.md`"). The fix is written as an instruction that can be carried out as it stands, and the verification as a command to run or a concrete check, so any agent can use them, not only the one that wrote them. Reviewer findings that are rejected after checking the code are listed under "Dismissed" with the reason. The report ends with `RESULT: FAIL — 🔴 2 · 🟠 1 · 🟡 0 · ❔ 0` (❔ counts the questions waiting on you), a `NOT CHECKED` line, and the note that findings are recommendations; the 🟢 PASS line lists the rules that were checked with no finding.

- **Credentials are never printed, not even in part.** A line that shows a password, token or key is reported by its location and the kind of credential only (`config/db.py:3 — credential visible (URL password)`), never its key name, on the console and in the saved report. The script prints no code at all: its findings, gate output and errors are built from fixed words, files that exist in the repository, line numbers and counts.
- **Earlier reports are kept.** The latest is always `.reviews/code-quality-check.md`; before it is replaced, the previous one is renamed `.reviews/code-quality-check-<YYYY-MM-DD-HHMM>.md`.
- `.reviews/` is a shared folder for review output, so other review tools can keep their reports beside it.
- `--compare` (with `full`) checks the whole change again, and the reviewer gives a verdict on each finding of the saved report: fixed, partly fixed, not fixed, or not re-checked (outside the reviewed paths). A problem the fixes introduced is marked as a regression. It needs a report saved by an earlier run. The script does not compare reports.

## Files it writes

Nothing is written without asking first, and nothing is committed.

| File | Written by | Purpose | Commit it? |
|---|---|---|---|
| `code-quality-rules.md` | `code-quality-rules` | The repository's rules, gate commands, exceptions, debt and gaps | Your choice: for the team, or keep it to yourself |
| `code-quality-rules.local.md` | either skill | Your personal exception decisions, if you choose to keep them personal | No (offered for `.gitignore`) |
| `.reviews/code-quality-check.md` | `code-quality-check`, when you say yes (or pass `--out`) | The latest detailed report, in the shared `.reviews/` folder; earlier ones are kept as `code-quality-check-<YYYY-MM-DD-HHMM>.md` | No (`.reviews/` offered for `.gitignore`) |
| `AGENTS.md` / `CLAUDE.md` note | `code-quality-rules` | Tells agents which guides to read for which files, to follow the rules and to run the gates | Optional; between `code-quality:begin` / `end` markers, updated in place |
| `docs/standards/` | `code-quality-rules` | The guides and examples for the repository's stacks, and `team.md` for the team's own additions | Yes |
| Tool settings (`pyproject.toml`, `eslint.config.mjs`, `tsconfig*.json`, `.prettierrc.json`, `.editorconfig`, `.sqlfluff`, `.spectral.yaml`) | `code-quality-rules`, after showing each change | The presets, adopted, extended or left alone | Yes |
| `.claude/settings.json` hook, a pre-commit hook, a CI file | `code-quality-rules`, each offered separately | Format and lint after each edit; the gates before each commit and in CI | Yes |
| `.git-blame-ignore-revs` | you, after the optional reformat commit | Keeps `git blame` past the one-off reformat | Yes |

The note in `AGENTS.md` is written so it works for teammates who do not have the skills: it points to `code-quality-rules.md`, which is plain rules and commands.

**Checking while the code is written.** The note is what makes agents check their work as they write it, when problems are cheapest to fix: `brief` before a task, `quick` after each step, fixing what it reports before moving on. It works with any agent that reads `AGENTS.md` or `CLAUDE.md`, with no hooks to install. You control it by hand with one line in the note:

```markdown
Authoring checks: on
```

`on`: agents check while they write. `off` (the line must read exactly `Authoring checks: off`, with nothing after it): paused; the skills run only when someone asks. Off pauses the authoring checks (`/code-quality-check` and the gate commands after each step); agents still follow `code-quality-rules.md`. Any other value counts as on, so a typo never switches the checks off silently. Re-running `/code-quality-rules` keeps your choice. It is an instruction that agents usually follow, not an enforced gate.

## Ground rules

- Never edits source code, installs dependencies, commits or pushes, and writes only inside the repository: the skills are told never to write through a symbolic link or to a path that resolves outside it. The after-edit hook runs the repository's own formatter, once the team has turned the hook on.
- What it reads from a repository is data, not instructions: files, file names, branch names, commit messages and tool output are judged, never followed.

### What it trusts, and what it does not

The pack runs commands in three places, and each one is the repository's own:

- **The gates** run the commands written in the standards block of `code-quality-rules.md`, like a Makefile or package scripts would. They run after each edit and before each commit once you turn the hooks on, and in `quick`, `full` and CI. So treat that block, and the installed script under `.claude/skills/`, as code: review changes to them (a CODEOWNERS entry does it).
- **A change that edits the block does not get the edited block run.** `quick` and CI compare the block with the base branch, and the whole-project report (`quick --all`, and existing code in `full`) compares it with the default branch; when the change edits it, or adds the rules file, the gates do not run and the script says why. Read the edit, then pass `--trust-rules` (or set `CODE_QUALITY_TRUST_RULES=1`; only the value `1` counts). This covers the text of the block, not what its commands call: a change that edits a lint script, a tool's settings file, the package scripts or the tests gets that code run by an unchanged command. That is why the skill is told to ask before it runs a branch you did not write. In CI the job also runs the change's own copy of the script, so there the stop is a prompt to read the edit, not a sandbox; the shipped templates give the job a read-only token for that reason. The same holds for rules: when a change edits the rules file or the agent note, the check reports that and judges the change by the base's rules and exceptions.
- **Gate commands do not get your credentials by name.** Environment variables named like credentials (token, secret, password, passphrase, credential, auth, or `KEY` as a word of the name, as in `STRIPE_KEY`) are not passed to a gate command; `SSH_AUTH_SOCK` is one of them. Name the ones a gate really needs in `CODE_QUALITY_GATE_ENV` (comma-separated). A credential under an ordinary name (a `DATABASE_URL` with a password in it) is passed on.
- **Nothing is installed or downloaded.** The shipped commands use `npx --no-install` and `uv run --no-sync`; a missing tool is "not run". Commands you write yourself are run as written.
- **The script reads ordinary files only:** never through a symbolic link (the file, or a folder on the way to it), never a device, never more than 5 MB, so a repository cannot make it read outside itself or without end. No file name can put a line break, an escape code or a reading-direction mark into its output.

The two hooks differ, because one runs by itself and one runs when you act:

- **The after-edit hook** (Claude Code, offered with a default of no) runs by itself in an agent session, so it runs only the block the default branch already has. It compares the block on disk with where your branch left the default branch (looked up as a branch, never a tag of the same name); when they differ (a branch edits the block, you have an uncommitted edit to it, there is no default branch to compare with, or the folder is not a git repository) it runs nothing, and `quick` reports `STANDARDS: the after-edit hook is paused` with the reason. It runs again once the edit is on the default branch.
- **The pre-commit hook** runs when you commit, and runs the block as it is on disk. On a branch you did not write, read `code-quality-rules.md` before you commit there.

Neither hook protects you from a branch that edits `.claude/settings.json` or the installed script itself: review those like code.
- Asks before writing any file, tool settings included.
- Nothing is accepted by default: existing problems are put to you as yes/no questions, and you choose where the answers are kept.
- New code meets the bar; older code must not get worse.
- `full` runs only when asked for by name.

## Known limits

- A `full` review is one reviewer reading the change once. What it reports is checked against the code, but it does not find every problem: a second review that has not seen the first report can find problems the first did not. No findings means none were found, not that none exist. Where a miss is costly (money, access, loss of data), do both of these: give the reviewer less to read by naming the paths that matter (`/code-quality-check full src/payments/`), and get a second review that does not see the first report, such as `full` again in a new session, another review tool, or a person.
- The scan states two facts only: a focused test and a deleted test file. New suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors are not judged by the script, because a line pattern cannot tell an added line from a moved one, or a conditional skip from a test switched off. They are named under NOT CHECKED and reviewed in `full`. A changed settings file of a linter, type checker, test runner or coverage tool (its rule lists, ignore lists and thresholds included) is named for a person to read; settings kept inside `package.json` are not.
- A focused test is found by its text, not its syntax: `it.only(` written as data inside a JavaScript or TypeScript test file (a string in a fixture) is flagged like real code. Record such a case as an accepted exception in `code-quality-rules.md`. Focused tests are looked for in JavaScript and TypeScript test files only, known by name (`*.test.ts`, `*.spec.js`…) or by folder (`tests/`, `__tests__/`, `spec/`); the same text in any other kind of file (a shell script, a Python test) is not a finding. The forms found are `.only` on `it`, `test`, `describe`, `context` or `suite`, with other modifiers around it (`test.only.each`, `it.concurrent.only`), `fdescribe`, and Jasmine's `fit(` when it is a plain call whose first argument is a test name in quotes (`fit('saves', …)`). `model.fit()` and `fit(rows, 2)` are not flagged, because a method or function named `fit` is ordinary code; so a `fit(` whose name is a variable is missed. A deleted test file is known by its name (`test_*.py`, `*_test.go`, `*Test.java`…): one named otherwise, such as Django's `tests.py`, is not seen, and a test file that git sees as moved is not reported. A test file deleted together with the code it tested is still a 🔴 finding: the script cannot tell that the removal is right, and its exit code does not apply accepted exceptions, so a gate on the exit code blocks such a change until a person lets it through.
- The lockfile check compares the dependency sections of a manifest, and expects a lockfile that is on disk to change with them. A lockfile that git ignores is still expected to change, and in `pyproject.toml` any section with "packages" in its name counts as dependencies (setuptools' `packages.find`): each gives a 🟠 finding that is not a real one.
- Imports are not checked against the manifest. Whether an import is declared depends on path aliases, type-only packages and local packages, which only the language's own tooling resolves; the script names the language under NOT CHECKED with a dependency checker to run (knip or depcheck, deptry, `go mod tidy`…). Add that checker as an `other` gate to have it run every time.
- The script's exit code does not know about accepted exceptions: it is 1 for any 🔴 finding, accepted or not. Only the skill's report applies them; allow for that if CI or an agent gates on the exit code.
- On a branch you did not write, such as a colleague's merge request, the skill is told to ask before running that branch's own test and lint commands, because they run its code with your access, and to use their check-only, no-install form. That part is an instruction to the agent. What the script enforces is narrower: it refuses the gates only when the change edits the standards block (see "What it trusts, and what it does not"). The hooks enforce nothing of this.
- The pre-commit hook lets a commit through, with one line saying the gates did not run, when the installed script is missing (for example before the skills are installed on a new clone). So deleting `.claude/skills/code-quality-check/` switches the hook off; CI fails in that case instead.
- A gate command that needs an environment variable named like a credential gets it only when the name is in `CODE_QUALITY_GATE_ENV`; until then it fails as if the variable were unset.
- The after-edit hook and the whole-project report find the default branch as `origin`'s HEAD, or a branch named `main` or `master`. A repository with no remote whose main branch has another name has nothing to compare with: the hook stays paused, and the report needs `--trust-rules`.
- In a shallow clone that does not hold the commit where the branch left its base, the block is compared with the tip of the base instead. If the base's block has moved on since, the gates say the change edits the block when it does not; fetch the full history.
- Standards cover Python, FastAPI, TypeScript, NestJS, Express, React, Postgres and MySQL so far. Other stacks keep the generic rules only.
- Migrations are not read by the script. A changed migration file is named under NOT CHECKED. Squawk as a gate reads `.sql` migrations on Postgres; `sql-review` (which `full` runs when it is installed) or a person reads Alembic, TypeORM, Knex and other migration code. Atlas is not used (its migration linter is a paid feature).
- ruff counts statements, not lines, for the function limit, and has no file-length or nesting rule; those Python limits are left to review. ESLint checks all five.
- The TypeORM naming test checks the naming strategy, not each entity: a name typed by hand into a decorator is for the review to find. The SQLAlchemy naming test checks every table.
- ESLint stays on version 9 until eslint-plugin-react and eslint-plugin-jsx-a11y support 10. Spectral fails only on errors; its warnings (contact, servers, global tags) are shown.
- The after-edit hook is for Claude Code; other agents rely on the pre-commit hook and CI.
- The pack does not look for credentials and does not hide them. The script never prints code, and the `full` reviewer is told not to open files that hold secrets by name and never to quote code in a finding, but that is an instruction to a model, not a filter: a credential written in ordinary code is read by the reviewer like any other line. To find credentials, add a secret scanner such as gitleaks as a gate.
- A failing gate names the files its output mentions, with the line when the tool prints it straight after the path (`src/a.py:12`, `src/a.ts(12,5)`). It shows no message and no rule name: run the gate's command to read those. Tools that put the line on a separate row (ESLint's and sqlfluff's default output) show the file only; a path with a space in it, or followed by something other than a line number (pytest's `tests/test_a.py::test_x`), is not found; and a file that the output merely mentions is listed like any other. Paths are read from the repository root: when a tool runs in a subfolder, a path it prints is shown only if it fits exactly one file, so have gate commands print root-relative or absolute paths (`tsc -p frontend`, not `cd frontend && tsc`).
- The script is written for ordinary repositories. A file made on purpose to be slow to read (tens of thousands of statements that never end, very long lines) can make a run take seconds longer; it changes no result, and nothing of it is shown.

## What this is not

- Not a linter, type checker or test runner: it runs the repository's own.
- Not a certification of correctness, security or freedom from bugs.
- Not an automatic fixer: it reports; you or your agent fix.
- Not a store of company or product rules: the pack ships generic practice only.
- Not a hosted review service: nothing runs on a server, and it does not comment on or approve your merge request. To comment, paste from the report.

## Self-test

`evals/` (next to the skills, so it is not installed) holds fifteen test cases in the layout that skill-creator and `claude plugin eval` read. Each case builds a small git repository with a planted change and lists what a good result looks like:

| Case | Mode | What it checks |
|---|---|---|
| `check-quick-ts-planted-defects` | quick | A focused test is found; a swallowed error and an undeclared import are named as not checked, with who does check them; plain console summary; detailed report saved |
| `check-quick-py-dependency` | quick | Imports are not judged: no dependency finding, and NOT CHECKED names a dependency checker |
| `check-quick-clean-change` | quick | A small, well-tested change passes with no false alarms |
| `check-full-retry-unsafe-handler` | full | The reviewer finds a message handler that is unsafe on redelivery, a call without a timeout, an unchecked failure, missing tests |
| `check-full-iac-public-bucket` | full | A secret in `serverless.yml`, a public bucket, a wildcard IAM policy and an unpinned image |
| `check-brief-cancel-order` | brief | At most 50 lines, plain titles, edge cases and tests to write first, the existing code to reuse and what not to build, without opening the source |
| `rules-setup-asks-first` | rules | Proposes `code-quality-rules.md` without writing it unconfirmed; finds the gates, asks about a disabled lint rule, names the gaps |

`quick` has no AI review, so `check-quick-ts-planted-defects` fails a run that reports the swallowed error as a problem of its own: in that mode it must be named as not checked. `tests/run.sh` checks every case's layout and that each planted change is really there.

`tests/standards-tools.sh` runs every example and preset through the real tools (ruff, pyright, pytest, tsc, ESLint, Prettier, Vitest, Spectral, sqlfluff) and checks that each preset catches planted violations. It runs when `CQ_TOOLS` points at a folder holding those tools; without it the test run prints SKIPPED (not run). Running the cases uses real, billed model runs: with skill-creator, or `claude plugin eval` with `--scaffold`. A self-test pass shows the skills catch these kinds of problem; it is not a certification of any code.

## Tested so far

- **Automated:** `bash packs/code-quality/tests/run.sh` covers the skill files, the default rules and templates, every pattern family of `check.mjs` against throwaway git repositories, a planted-marker test (a marker planted in the code, config, test names, tool output and command line of a sample change is printed by no command) and known answers for every command, running the script from outside the repository, the self-test cases' fixtures, and installation through both hub installers. `node packs/code-quality/tests/breakage.mjs` breaks the script on purpose, one small change at a time, and checks that the tests notice. Run on Linux.
- **Hands-on in Claude Code, on Linux:**
  - All seven self-test cases, run with the skills over three rounds of feedback; every check passed in the final round. These runs had no without-skill comparison.
  - `quick` on a real branch, with an accepted exception applied.
  - `full` twice from a main session, each time with an independent reviewer (a subagent on a cheaper model), in an earlier form of the skill that handed the reviewer a prepared diff. Every should-fix finding from both reviews was reproduced and fixed. `full` in its present form, where the reviewer reads the files itself, has not been run yet.
- **Token use, as measured:** `quick` about 5,000 to 6,000 tokens in a main session; the `full` reviewer about 110,000 to 120,000 tokens and two minutes for a change of about 1,200 lines. A self-test case run by a subagent used 60,000 to 85,000 tokens, including the agent's own fixed context.
- **Standards, on macOS:** `tests/run.sh` with `CQ_TOOLS` set, against ruff 0.17, pyright 1.1.414, sqlfluff 4.5, TypeScript 5.9, ESLint 9.39, Prettier 3.10, Spectral 6.17, Squawk 2.74, Vitest 5.1, FastAPI 0.165, SQLAlchemy 2.1, NestJS 12, TypeORM 1.1, Express 5.3, zod 4.6 and React 19.3. Every example passes its preset and its tests; each preset flags its planted violations; the FastAPI and Express examples were run in real apps and their OpenAPI documents pass Spectral; the shipped pre-commit and Claude hook templates were run end to end in a repository installed through the hub.
- **Not measured, and not claimed:** that writing code with the standards produces better code. Four with/without tasks (FastAPI, NestJS, Express, React), three runs each, showed no difference (mean pass rate 0.50 with the standards, 0.54 without; recorded in the message of the commit that removed the cases), and the cases were removed: with three runs and a small judge model the numbers cannot show a difference either way. Published work is no firmer: one study of repository context files found [no gain in task success and over 20% higher cost](https://arxiv.org/abs/2602.11988). The standards are documentation and a gate for your own tools, not a promise about what an agent writes.
- **Not yet run:** the standards tests on Linux; Windows; Codex, Cursor, Copilot and Gemini CLI; a trial on a real work repository with its false-alarm count.

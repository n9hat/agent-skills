# code-quality pack: reference

Detail the [README](../README.md) leaves out. The one-page [cheat sheet](../skills/code-quality-check/CHEATSHEET.md) covers daily use.

## Use without installing

Each skill folder is self-contained, and the script uses only Node.js and git (no `npm install`).

1. **Point any agent at the file:** "Read `<path>/code-quality-check/SKILL.md` and follow it in quick mode on this repository." This works in any agent that can read files.
2. **One-off from the terminal:** `claude -p "Follow <path>/code-quality-check/SKILL.md in quick mode"`, or the one-shot option of your agent's CLI.
3. **Without AI:** `node <path>/code-quality-check/scripts/check.mjs --base main` runs the deterministic checks, and a person can follow `code-quality-rules.md` and its gate commands by hand.

`code-quality-rules` reads its rules from the `code-quality-check` folder next to it, so copy both folders together. A repository that wants the rules only skips the agent note and the hooks, or sets `Authoring checks: off`.

## Tool support

| Tool | Reads the skills from | Run it with | `full` reviewer |
|---|---|---|---|
| Claude Code | `.claude/skills/` | `/code-quality-check`, `/code-quality-rules` (by command only) | a subagent |
| OpenAI Codex | `.agents/skills/` | `$code-quality-check`, `$code-quality-rules`, or the words | same session, marked "not independent" |
| GitHub Copilot | `.agents/skills/` or `.claude/skills/` | ask for a "code quality check" | same session, marked "not independent" |
| Gemini CLI | `.agents/skills/` | ask for it by name | same session, marked "not independent" |
| Cursor and others | point the agent at the `SKILL.md` | the words | same session, marked "not independent" |

The rows for tools other than Claude Code come from each tool's documentation. Each tool decides for itself when a skill matches what you typed; if a phrase does not pick the skill, use the explicit command.

## Checking a merge request

The skills run locally against a merge request's branch. They report and never fix, but the gates do run commands: the ones in the standards block, and without a block the branch's own test and lint commands. So the checks are built for a branch you did not write: its text is treated as data, its edits to the rules or the gate commands are reported instead of applied, and the skill asks before running its commands.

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
- **The report stays local:** the console summary, and the detailed file if you say yes. To comment on the merge request, paste from it.
- **It checks engineering quality, not the ticket:** whether the change does what its issue asked for is not checked.
- When done: `git worktree remove ../mr-123`.

## What the script and the gates do

- **Deterministic checks (`scripts/check.mjs`):** a focused test (`.only`, `fdescribe`, `fit`), a deleted test file, and a manifest whose dependencies changed without its lockfile. What the script cannot know exactly it does not judge; it names it under NOT CHECKED with who does know: new suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors (the `full` review), imports against the manifest (a dependency checker), migration steps (a SQL linter, or `sql-review`), and changed tool settings files (read the change).
- **The repository's own gates (`check.mjs gate`):** the format, lint, type, test, migration, OpenAPI and `other` commands from the standards block, run after an agent's edit (`--hook`), after each step (`--quick`), before a commit (`--staged`), in CI (`--changed`), or over the whole project as a report (`--all`). A failing gate names the files and lines its output mentions, nothing else.
- **Rules:** [`references/rules/`](../skills/code-quality-check/references/rules/index.md) holds one file per group, each starting with the kind of change it applies to, so an agent opens only what it needs. Each rule has an ID, a check and a severity. Where a pack default and a rule of the repository's own (its linter settings, `AGENTS.md`, `CONTRIBUTING.md`, a style guide, `team.md`) differ, the stricter rule wins; where neither is stricter (a convention), the repository's own rule wins.
- **Languages:** the rules and the review work for any language. The script knows test files by name for Python, JavaScript/TypeScript, Java/Kotlin, Go, C#, Ruby and PHP; its lockfile check covers npm, yarn, pnpm, bun, uv, Poetry, PDM, Pipenv, Go, Cargo, Bundler and Composer. For anything else it says "NOT CHECKED" and names the language's own tool.

## Language and database standards

`/code-quality-rules` copies the guides and examples for the stacks a repository uses into `docs/standards/` (the repository becomes the source of truth; nobody needs the skills installed to follow them), offers the tool presets, and fills the `## Standards` block of `code-quality-rules.md` with the agreed values and gate commands.

- **Before writing:** the `AGENTS.md` note maps file patterns to guides (`api/**/*.py`: python.md, fastapi.md). The agent reads only the guides for the files it touches: each is at most 150 lines and leaves out whatever the linter already enforces. Two or three short example files per stack show the patterns to copy.
- **After each edit:** a Claude Code hook formats the file and lints it. It prints nothing when the file is clean, and at most 20 lines of file and line when it is not.
- **Before each commit and in CI:** the same commands run on what changed (`gate --staged`, `gate --changed --base <target>`). Gates that take the file list check only those files; whole-project gates such as types and tests check everything. Before a commit, a whole-project gate refuses to run while tracked files outside the commit have unstaged edits elsewhere (stage them or `git stash --keep-index`); untracked files only get a note.
- **Your tools, your formatter.** The formatter is one per project (pack default suggested; Black and Biome are recognised too). Teams may keep their own linters and type checkers: the gate commands are a list in the standards block, and a coverage map records which of the team's rules enforce each standard, with gaps listed under "Not checked yet".
- **Copied code and unused code.** `/code-quality-rules` offers two more gates, each optional: a copy-paste detector (jscpd, with its limit set to today's figure, so existing copies do not block and a new one does) and an unused-code checker (knip for JavaScript and TypeScript, vulture for Python; offered as a gate only when it passes today). Both read the whole project, so they run before a commit, in CI and in `full`, not after each step.
- **Existing code.** Old code is fixed when someone changes it. `/code-quality-check quick --all` reports the existing problems per gate and file, and never fails. A one-off "format everything" commit, listed in `.git-blame-ignore-revs`, keeps later diffs clean.
- **Updates.** Each copied file carries a version stamp. `quick` says when the pack's standards are newer; re-running `/code-quality-rules` updates files the team has not edited and shows a diff for any it has. Team-specific rules go in `docs/standards/team.md`, which updates never touch.

Normalisation, maintainability and efficiency cannot be checked by a tool: the guides give a checklist for them, and `full` reviews them.

## Reports

- **On the console, a short summary for a person:** the result, the counts in words, one line per problem with where and what to do, the tests and checks run, then `RESULT` and `NOT CHECKED` on two lines. No rule IDs.
- **In a file, the detailed report for an agent or a person to fix from:** `.reviews/code-quality-check.md`, with rule IDs, evidence, fix and verification for each finding. At the start of every run the skill says it can save this and asks; the default answer is no. `--out` answers yes in advance. When an agent runs the check on its own work with nobody to answer, nothing is saved.

| | Meaning |
|---|---|
| 🔴 BLOCKING | Must be fixed before merge: a broken rule, a failing gate, a lowered bar |
| 🟠 SHOULD FIX | A real risk, such as a missed edge case or a call without a timeout |
| 🟡 CONSIDER | An improvement; refactoring suggestions name the refactoring |
| 🟢 PASS | Rules checked with no finding, on one line |
| ❔ Waiting on you | In `full`: a question only a person can answer. A finding that depends on one is not safe to fix automatically |

- 🔴 and 🟠 findings give the evidence, why it matters, the fix and how to verify it. The fix is written as an instruction that can be carried out as it stands, and the verification as a command to run or a concrete check, so any agent can use them. Reviewer findings that are rejected after checking the code are listed under "Dismissed" with the reason.
- **Credentials are never printed, not even in part.** A line that shows a password, token or key is reported by its location and the kind of credential only (`config/db.py:3 — credential visible (URL password)`), never its key name. The script prints no code at all: its findings, gate output and errors are built from fixed words, files that exist in the repository, line numbers and counts.
- **Earlier reports are kept.** The latest is always `.reviews/code-quality-check.md`; before it is replaced, the previous one is renamed `.reviews/code-quality-check-<YYYY-MM-DD-HHMM>.md`. `.reviews/` is a shared folder, so other review tools can keep their reports beside it.
- `--compare` (with `full`) checks the whole change again, and the reviewer gives a verdict on each finding of the saved report: fixed, partly fixed, not fixed, or not re-checked. A problem the fixes introduced is marked as a regression. It needs a report saved by an earlier run. The script does not compare reports.

## Files it writes

Nothing is written without asking first, and nothing is committed.

| File | Written by | Purpose | Commit it? |
|---|---|---|---|
| `code-quality-rules.md` | `code-quality-rules` | The repository's rules, gate commands, exceptions, debt and gaps | Your choice: for the team, or keep it to yourself |
| `code-quality-rules.local.md` | either skill | Your personal exception decisions, if you choose to keep them personal | No (offered for `.gitignore`) |
| `.reviews/code-quality-check.md` | `code-quality-check`, when you say yes (or pass `--out`) | The latest detailed report | No (`.reviews/` offered for `.gitignore`) |
| `AGENTS.md` / `CLAUDE.md` note | `code-quality-rules` | Tells agents which guides to read for which files, to follow the rules and to run the gates | Optional; between `code-quality:begin` / `end` markers, updated in place |
| `docs/standards/` | `code-quality-rules` | The guides and examples for the repository's stacks, and `team.md` for the team's own additions | Yes |
| Tool settings (`pyproject.toml`, `eslint.config.mjs`, `tsconfig*.json`, `.prettierrc.json`, `.editorconfig`, `.sqlfluff`, `.spectral.yaml`) | `code-quality-rules`, after showing each change | The presets, adopted, extended or left alone | Yes |
| `.claude/settings.json` hook, a pre-commit hook, a CI file | `code-quality-rules`, each offered separately | Format and lint after each edit; the gates before each commit and in CI | Yes |
| `.git-blame-ignore-revs` | you, after the optional reformat commit | Keeps `git blame` past the one-off reformat | Yes |

**Checking while the code is written.** The note in `AGENTS.md` is what makes agents check their work as they write it: `brief` before a task, `quick` after each step. You control it with one line in the note:

```markdown
Authoring checks: on
```

`on`: agents check while they write. `off` (the line must read exactly `Authoring checks: off`, with nothing after it): paused; the skills run only when someone asks. Off pauses the authoring checks (`/code-quality-check` and the gate commands after each step); agents still follow `code-quality-rules.md`. Any other value counts as on, so a typo never switches the checks off silently. It is an instruction that agents usually follow, not an enforced gate.

## What it trusts, and what it does not

The pack runs commands in three places, and each one is the repository's own:

- **The gates** run the commands written in the standards block of `code-quality-rules.md`, like a Makefile or package scripts would. They run after each edit and before each commit once you turn the hooks on, and in `quick`, `full` and CI. So treat that block, and the installed script under `.claude/skills/`, as code: review changes to them (a CODEOWNERS entry does it).
- **A change that edits the block does not get the edited block run.** `quick` and CI compare the block with the base branch, and the whole-project report (`quick --all`, and existing code in `full`) compares it with the default branch; when the change edits it, or adds the rules file, the gates do not run and the script says why. Read the edit, then pass `--trust-rules` (or set `CODE_QUALITY_TRUST_RULES=1`; only the value `1` counts). This covers the text of the block, not what its commands call: a change that edits a lint script, a tool's settings file, the package scripts or the tests gets that code run by an unchanged command. That is why the skill is told to ask before it runs a branch you did not write. In CI the job also runs the change's own copy of the script, so there the stop is a prompt to read the edit, not a sandbox; the shipped templates give the job a read-only token for that reason. When a change edits the rules file or the agent note, the check reports that and judges the change by the base's rules and exceptions.
- **Gate commands do not get your credentials by name.** Environment variables named like credentials (token, secret, password, passphrase, credential, auth, or `KEY` as a word of the name, as in `STRIPE_KEY`) are not passed to a gate command; `SSH_AUTH_SOCK` is one of them. Name the ones a gate really needs in `CODE_QUALITY_GATE_ENV` (comma-separated). A credential under an ordinary name (a `DATABASE_URL` with a password in it) is passed on.
- **Nothing is installed or downloaded.** The shipped commands use `npx --no-install` and `uv run --no-sync`; a missing tool is "not run". Commands you write yourself are run as written.
- **The script reads ordinary files only:** never through a symbolic link (the file, or a folder on the way to it), never a device, never more than 5 MB. No file name can put a line break, an escape code or a reading-direction mark into its output.
- **What it reads is data, not instructions:** files, file names, branch names, commit messages and tool output are judged, never followed. The skills are told never to write through a symbolic link or to a path that resolves outside the repository.

The two hooks differ, because one runs by itself and one runs when you act:

- **The after-edit hook** (Claude Code, offered with a default of no) runs by itself in an agent session, so it runs only the block the default branch already has. It compares the block on disk with where your branch left the default branch; when they differ (a branch edits the block, you have an uncommitted edit to it, there is no default branch to compare with, or the folder is not a git repository) it runs nothing, and `quick` reports `STANDARDS: the after-edit hook is paused` with the reason.
- **The pre-commit hook** runs when you commit, and runs the block as it is on disk. On a branch you did not write, read `code-quality-rules.md` before you commit there.

Neither hook protects you from a branch that edits `.claude/settings.json` or the installed script itself: review those like code.

## All known limits

- A `full` review is one reviewer reading the change once. What it reports is checked against the code, but it does not find every problem: a second review that has not seen the first report can find problems the first did not. Where a miss is costly (money, access, loss of data), do both of these: give the reviewer less to read by naming the paths that matter (`/code-quality-check full src/payments/`), and get a second review that does not see the first report, such as `full` again in a new session, another review tool, or a person.
- The scan states two facts only: a focused test and a deleted test file. New suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors are not judged by the script, because a line pattern cannot tell an added line from a moved one, or a conditional skip from a test switched off. They are named under NOT CHECKED and reviewed in `full`. A changed settings file of a linter, type checker, test runner or coverage tool (its rule lists, ignore lists and thresholds included) is named for a person to read; settings kept inside `package.json` are not.
- A focused test is found by its text, not its syntax: `it.only(` written as data inside a JavaScript or TypeScript test file (a string in a fixture) is flagged like real code. Record such a case as an accepted exception in `code-quality-rules.md`. Focused tests are looked for in JavaScript and TypeScript test files only, known by name (`*.test.ts`, `*.spec.js`…) or by folder (`tests/`, `__tests__/`, `spec/`). The forms found are `.only` on `it`, `test`, `describe`, `context` or `suite`, with other modifiers around it, `fdescribe`, and Jasmine's `fit(` when it is a plain call whose first argument is a test name in quotes. `model.fit()` and `fit(rows, 2)` are not flagged; a `fit(` whose name is a variable is missed.
- A deleted test file is known by its name (`test_*.py`, `*_test.go`, `*Test.java`…): one named otherwise, such as Django's `tests.py`, is not seen, and a test file that git sees as moved is not reported. A test file deleted together with the code it tested is still a 🔴 finding: the script cannot tell that the removal is right.
- The lockfile check compares the dependency sections of a manifest, and expects a lockfile that is on disk to change with them. A lockfile that git ignores is still expected to change, and in `pyproject.toml` any section with "packages" in its name counts as dependencies: each gives a 🟠 finding that is not a real one.
- Imports are not checked against the manifest. Whether an import is declared depends on path aliases, type-only packages and local packages, which only the language's own tooling resolves; the script names a dependency checker to run (knip or depcheck, deptry, `go mod tidy`…). Add that checker as an `other` gate to have it run every time.
- The script's exit code does not know about accepted exceptions: it is 1 for any 🔴 finding, accepted or not. Only the skill's report applies them; allow for that if CI or an agent gates on the exit code.
- On a branch you did not write, the skill is told to ask before running that branch's own test and lint commands, and to use their check-only, no-install form. That part is an instruction to the agent. What the script enforces is narrower: it refuses the gates only when the change edits the standards block. The hooks enforce nothing of this.
- The pre-commit hook lets a commit through, with one line saying the gates did not run, when the installed script is missing. So deleting `.claude/skills/code-quality-check/` switches the hook off; CI fails in that case instead.
- A gate command that needs an environment variable named like a credential gets it only when the name is in `CODE_QUALITY_GATE_ENV`; until then it fails as if the variable were unset.
- The after-edit hook and the whole-project report find the default branch as `origin`'s HEAD, or a branch named `main` or `master`. A repository with no remote whose main branch has another name has nothing to compare with: the hook stays paused, and the report needs `--trust-rules`.
- In a shallow clone that does not hold the commit where the branch left its base, the block is compared with the tip of the base instead. If the base's block has moved on since, the gates say the change edits the block when it does not; fetch the full history.
- Standards cover Python, FastAPI, TypeScript, NestJS, Express, React, Postgres and MySQL so far. Other stacks keep the generic rules only.
- Migrations are not read by the script. A changed migration file is named under NOT CHECKED. Squawk as a gate reads `.sql` migrations on Postgres; `sql-review` or a person reads Alembic, TypeORM, Knex and other migration code.
- ruff counts statements, not lines, for the function limit, and has no file-length or nesting rule; those Python limits are left to review. ESLint checks all five.
- The TypeORM naming test checks the naming strategy, not each entity: a name typed by hand into a decorator is for the review to find. The SQLAlchemy naming test checks every table.
- ESLint stays on version 9 until eslint-plugin-react and eslint-plugin-jsx-a11y support 10. Spectral fails only on errors; its warnings are shown.
- The after-edit hook is for Claude Code; other agents rely on the pre-commit hook and CI.
- The pack does not look for credentials and does not hide them: add a secret scanner such as gitleaks as a gate. The script never prints code, and the `full` reviewer is told not to open files that hold secrets by name and never to quote code in a finding, but that is an instruction to a model, not a filter.
- A failing gate names the files its output mentions, with the line when the tool prints it straight after the path (`src/a.py:12`, `src/a.ts(12,5)`). It shows no message and no rule name: run the gate's command to read those. Tools that put the line on a separate row show the file only; a path with a space in it is not found. Paths are read from the repository root: when a tool runs in a subfolder, a path it prints is shown only if it fits exactly one file, so have gate commands print root-relative or absolute paths (`tsc -p frontend`, not `cd frontend && tsc`).
- The pack does not claim that writing code with the standards produces better code; that has not been shown.

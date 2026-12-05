# Setting up the standards in a repository

Read by `code-quality-rules` when it sets up or updates the language and database standards. Every write below is shown first and done only after a yes. Paths such as `standards/guides/` are relative to this skill's folder.

## 1. Detect what the repository uses

From manifests and file names only (no source reading):

| Signal | Means |
|---|---|
| `pyproject.toml` / `requirements*.txt` with `fastapi` | python, fastapi |
| `sqlalchemy`, `alembic` | sqlalchemy examples and naming test |
| `package.json` with `@nestjs/core` | typescript, nestjs |
| `express` (without NestJS) | typescript, express |
| `react` with `vite` | typescript, react |
| `typeorm` | typeorm examples and naming strategy |
| `psycopg`, `asyncpg`, `pg` | postgres |
| `pymysql`, `mysqlclient`, `mysql2` | mysql |

Also note: the package manager (`uv.lock`, `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`), the runtime versions (`requires-python`, `.nvmrc`, `engines.node`; else Python 3.12 and Node 22), the formatter already in use, and the main source folders (for the file map). Say what was found in one short list before going on.

## 2. Copy the guides and examples

- Copy `standards/guides/<guide>.md` for each detected stack into `docs/standards/`, always with `typescript.md` for any TypeScript stack and `database.md` for any database.
- Copy the matching `standards/examples/<stack>/` folders into `docs/standards/examples/<stack>/`.
- Keep the example tests out of the project's test run: they would be collected as project tests, and a Python example can clash with a project test of the same name. Add `--ignore=docs/standards/examples` to pytest's `addopts`, and `docs/standards/examples` to the excludes of Jest or Vitest and of `tsconfig.json`. Linters may still read them; they pass the presets.
- Create `docs/standards/team.md` from `templates/team.md` if it does not exist. The skill never changes `docs/standards/team.md` after that.
- Updating: each copied file starts with a `code-quality standards <version>` stamp. A file whose content still equals the pack's copy of its stamped version is replaced by the new version without a question. A file with local edits is never replaced silently: show the diff, suggest moving the local rule to `team.md`, and ask. A preset that cannot hold a comment (`.prettierrc.json`) has no stamp: when it differs from the pack's current copy, show the diff and ask.

## 3. Tool settings (presets)

The formatter is chosen once per project: suggest the pack default (ruff format, Prettier) unless the project already uses Black or Biome, and keep that choice. Linters and type checkers may be the team's own.

- For each preset in `standards/presets/` that applies, compare with the repository's existing file and offer one of: **adopt** (write or merge the preset), **extend** (keep the team's file and add what is missing, using the tool's own extend mechanism), or **keep** (leave it alone).
- Python: merge the `[tool.ruff]` and `[tool.pyright]` tables of `presets/python/pyproject.toml` into `pyproject.toml`. Set ruff's `target-version` from `requires-python`. Use `typeCheckingMode = "strict"` for a new codebase and `pyright-standard` (`"standard"`) for an existing one, tightened as files change.
- TypeScript: `eslint.config.mjs` (keep only the framework blocks in use; set `NODE_FILES` and `REACT_FILES` to the repository's folders), `tsconfig.base.json` plus the framework file (`tsconfig.node.json`, `tsconfig.nestjs.json`, `tsconfig.react.json`), `.prettierrc.json`.
- Everywhere: `.editorconfig`. Databases: `.sqlfluff` with `dialect` set to `postgres` or `mysql`. APIs: `.spectral.yaml`.
- List the dev dependencies the presets need (for example `uv add --dev ruff pyright`, `npm install -D eslint@^9 typescript-eslint prettier ...`) for the person to run. Never install anything. Use the real package names: TypeScript's compiler is `typescript`, the SQL migration linter is `squawk-cli`, and Spectral is `@stoplight/spectral-cli` (the npm packages called `tsc`, `squawk` and `spectral` are unrelated). Gate commands use `npx --no-install` and `uv run --no-sync`, so a missing tool fails as "not run" instead of being downloaded or installed (a bare `uv run` installs missing packages first). Write every gate command in a form that installs nothing.
- A loosened setting in an existing file (a rule switched off, a lower limit) goes to the person as the usual yes/no debt question.

## 4. The standards block and the coverage map

Fill the `## Standards` block of `code-quality-rules.md` from `templates/code-quality-rules.md`:

- `languages`, `frameworks`, `databases` from step 1; `naming` and `docstrings` as the template unless the team chooses otherwise.
- `limits`: for each one, the stricter value of the repository's own (its linter settings and its standards documents, found in step 1) and the template's. Show any limit where the two differ. When updating to a new pack version, never loosen a limit without asking: a looser new default is a yes/no question, like debt. Write the same numbers into the presets you adopt (ESLint `LIMITS`, ruff `max-args` and `max-complexity`; ruff's `max-statements` counts statements, so it is set by hand); `check.mjs standards` reports a tool setting that says something else.
- `gates.other`: named commands for checks the block has no slot for (a secret scanner, an IaC scanner, architecture rules, or another language's lint and tests), for example `other: {secrets: "gitleaks detect --no-banner", arch: "npx --no-install depcruise src"}`. They run before a commit, in CI and in the debt report, not after each edit, so choose commands that work in all three. In an `other` command, `{files}` is every changed file of every kind; leave it out for a language-specific check and let the tool find its own files. A repository in a language the pack has no guide for can keep `languages: []`, `formatter: {}` and `file_map: {}` and use only `other`.
- **Two design gates under `gates.other`, each offered separately (default: no).** The size limits cannot see copied code or code that nothing uses, and an agent adds both easily. Both tools read the whole project, because a copy is found only by comparing with the code already there; so they run before a commit, in CI and in `full`, not after each step.
  - `duplicates`: a copy-paste detector, for example `duplicates: "npx --no-install jscpd <source folders> --threshold <N>"` (it reads most languages). It fails when the share of copied lines is above `<N>` percent. Ask the person to run it once, and set `<N>` to today's figure rounded up to a whole number: the copies that exist do not block, a new one does. Lower `<N>` as copies are removed; raising it is a yes/no debt question.
  - `unused`: an unused-code checker, for example `unused: "npx --no-install knip"` for JavaScript and TypeScript, or `unused: "uv run --no-sync vulture <source folders> --min-confidence 80"` for Python. It fails on any finding and has no setting for "no more than today", so offer it as a gate only when it passes today. At `--min-confidence 80` vulture reports unused imports and unreachable code only; an unused function has a lower confidence and is found at the default, which also gives more false findings, so say which the person is choosing. When it does not, record its count under "Debt to fix" and leave the gate out until the count is zero.
  - Add the tools to the list of dev dependencies for the person to install (`jscpd`, `knip`, `vulture`). A repository that takes neither gets both under "Not checked yet".
- `formatter` and `type_check` from step 3 (`pyright-strict` or `pyright-standard`).
- `gates`: the repository's own commands with its package manager (`uv run --no-sync ...`, `npx --no-install ...`, `pnpm exec ...`). Leave out gates with no tool. For APIs, the `openapi` gate regenerates the spec and fails when it differs from the committed file, then runs Spectral, for example `uv run --no-sync python scripts/export_openapi.py && git diff --exit-code openapi.json && npx --no-install spectral lint openapi.json`.
- `file_map`: one line per pattern, using the repository's real folders (`"api/**/*.py": [python, fastapi]`, `"web/**/*.tsx": [typescript, react]`, `"**/migrations/**": [database]`).
- `coverage`: only when a team keeps its own linter or type checker. For each limit and naming rule, record which of the team's rules enforce it (for example `params: "pylint max-args=5"`); a standard no tool enforces goes under "Not checked yet" with a suggested rule.

Then run `node <code-quality-check folder>/scripts/check.mjs standards --repo .` and fix anything it reports before going on.

## 5. The agent note

Generate the file map lines of `templates/agents-block.md` from `file_map`, one per pattern: `` - `api/**/*.py`: python.md, fastapi.md ``. `check.mjs standards` fails when the note and `file_map` disagree, so always regenerate the note after changing the map.

## 6. Hooks

The hooks and CI call `.claude/skills/code-quality-check/scripts/check.mjs`, so the skills must be installed inside the repository (`node install.js code-quality` from the hub). If they are not, say so and offer the install command instead of writing hooks that point nowhere. Tell the person to commit `.claude/skills/code-quality-check/` together with the hooks or CI: teammates and CI run the committed copy. A pre-commit hook that cannot find it prints one line saying the gates did not run and lets the commit through; CI fails instead.

Say what the hooks trust, before installing them: they run the committed script under `.claude/skills/code-quality-check/` and the commands in the standards block, on every edit and every commit, with the developer's access. A change to either is a change to what runs on everyone's machine, so suggest that both be reviewed like code (a CODEOWNERS entry for `.claude/skills/` and `code-quality-rules.md`). Gate commands do not receive environment variables named like credentials (token, secret, password, passphrase, credential, auth, or `KEY` as a word of the name); a gate that needs one is given it by name in `CODE_QUALITY_GATE_ENV` (comma-separated).

- **After each edit (Claude Code, default: no):** offer it with what it does, and add it only on a yes: it runs by itself in every agent session in this repository, after each file an agent edits, and runs the standards block's format and lint commands on that file. On a yes, merge `templates/hooks/claude-settings.json` into the committed `.claude/settings.json`, so the whole team gets it. It prints nothing on success. It runs only the block the default branch already has: while a branch (or uncommitted work) edits the block, or the repository has no default branch to compare with, the hook is paused and runs nothing, and `quick` says so in a `STANDARDS:` line. So after this set-up it starts working once `code-quality-rules.md` is on the default branch.
- **Before each commit:** if the repository already uses husky, lefthook or the pre-commit framework, add one entry to it (`templates/hooks/pre-commit` as `.husky/pre-commit`, `templates/hooks/lefthook.yml`, `templates/hooks/pre-commit-config.yaml`). Otherwise offer `.githooks/pre-commit` from `templates/hooks/pre-commit`. Git skips a hook that is not executable, without an error, so make it executable and record that in Git for everyone: `chmod +x .githooks/pre-commit && git update-index --chmod=+x .githooks/pre-commit` (the second command after `git add`). Then print `git config core.hooksPath .githooks` for each developer to run once.
- **What a failing gate shows:** the files its output mentions, and the line when the tool prints it straight after the path (`path:line:col` or `path(line,col)`, as ruff, flake8, pylint, mypy, pyright, tsc, hadolint and most `gcc` or `unix` reporters do). No message and no rule name is shown, and the other lines are counted. Tools that put the line on a separate row (ESLint's and sqlfluff's default output) show the file only; pick a `path:line:col` reporter if you want the line. Paths are read from the repository root: a tool that runs in a subfolder should print root-relative or absolute paths (`tsc -p frontend`, not `cd frontend && tsc`), or its files are shown only when the path fits exactly one file. The script does not check imports against the manifest or read migration steps; to have those checked on every run, add the tools that do as gates (a dependency checker such as knip or deptry under `other`, squawk under `migrations`).
- **Partly staged files:** with `.githooks`, husky or lefthook, the gates read files from disk, so a file with both staged and unstaged edits is refused with a note to stage or stash the rest; the pre-commit framework stashes unstaged edits itself.
- **Whole-project gates and unstaged edits elsewhere:** a whole-project gate (the shipped `types`, or any command without `{files}`) reads every tracked file from disk, so it is not run, and the commit is refused, while a tracked file outside the commit has unstaged edits; the message names the files. Stage them or run `git stash --keep-index` first. Untracked files only get a note. The pre-commit framework stashes unstaged edits itself, so it never hits this.

## 7. CI

Offer `templates/ci/github-actions.yml` or `templates/ci/gitlab-ci.yml` for the host in use. They run `gate --changed --base <target branch>`: the same gates plus tests, on what the change touches. Both templates give the job a read-only token where the host allows it, pin what they download (actions to commit SHAs, the image to a digest; say that Dependabot or Renovate keeps the pins current), and install without running package scripts. When a merge request edits the standards block, the gates do not run and the job fails with the reason: a maintainer reads the edit, then re-runs with `CODE_QUALITY_TRUST_RULES=1`. Tell the person this when offering the template.

## 8. Reformat once (optional)

Formatting only the files people touch makes early reviews noisy. Offer one separate commit, made by the person: run the formatter over the whole project, commit it alone, then add that commit's hash to `.git-blame-ignore-revs` (GitHub and GitLab read it; locally `git config blame.ignoreRevsFile .git-blame-ignore-revs`). Never make this commit yourself.

## 9. Finish

List every file written or changed, uncommitted, with the next steps: install the dev dependencies, run `/code-quality-check quick --all` for a report of existing problems (fixing is optional), and propose the change in a merge request.

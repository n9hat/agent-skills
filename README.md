# Agent Skills

**Agent Skills is a set of installable skill packs for AI coding agents.** Each pack is a small set of skills in the open `SKILL.md` format that solves one problem well, for people and AI agents working on the same code. The packs work with Claude Code, Codex, Copilot, Gemini CLI and other tools that read `SKILL.md`, and most of what they produce is plain Markdown that a person can use with no AI tool at all.

The packs do not ask anyone to switch framework or tooling: **everyone keeps their own way of working.** Install only the packs you need, per project. Everything runs on your machine, through Git and the agent you already use, with any git host: no service, no account, no app on your repository.

## Packs

| Pack | Skills | What it does |
|---|---|---|
| [`bridge`](packs/bridge/README.md) | `bridge-handoff`, `bridge-takeover` | Passes a branch's working context to another person, timezone, or machine through Git, with any AI tool or none |
| [`code-quality`](packs/code-quality/README.md) | `code-quality-rules`, `code-quality-check` | Generic engineering rules and industry-standard language and database guides that agents follow while they write, with checks before, during and after coding and findings a person or an agent can fix |
| [`sql-review`](packs/sql-review/README.md) | `sql-review` | Reviews database code for speed under load, resilience and injection, and proves the main findings on a throwaway database |

Each pack's README explains what it does, how to use it, and exactly what has been tested.

## Quick start

```bash
git clone --branch v0.2.0 https://github.com/n9hat/agent-skills.git ~/agent-skills
cd /path/to/your/project
node ~/agent-skills/install.js <pack>          # for example: bridge
```

Start a new session in the project, then use the pack's commands, listed in its README. Needs Git 2.23+ and Node.js 16.7+ (or bash and jq with `install.sh`); see [Installation](#installation).

## Contents

- [Packs](#packs)
- [Quick start](#quick-start)
- [Installation](#installation)
  - [Packs from other repositories](#packs-from-other-repositories)
- [Tool support](#tool-support)
- [Repository layout](#repository-layout)
- [Adding a pack](#adding-a-pack)
- [Tested so far](#tested-so-far)
- [Testing](#testing)
- [License](#license)

## Installation

Clone this repository once, then install the packs you want from inside the project you want to equip. You need Git 2.23 or later.

```bash
git clone --branch v0.2.0 https://github.com/n9hat/agent-skills.git ~/agent-skills

cd /path/to/your/project
bash ~/agent-skills/install.sh <pack>...       # needs bash (and jq for some packs)
# or
node ~/agent-skills/install.js <pack>...       # needs Node.js 16.7 or later
```

| Option | Effect |
|---|---|
| `PACK...` | Install these packs |
| `--all` | Install every pack found |
| `--list` | List the packs found, then exit |
| `--packs-dir DIR` | Also look for packs in `DIR`; repeat it for several directories |
| `--target DIR` | Install into `DIR` instead of the current directory |
| `--no-hook` | Skip startup hooks that a pack would add |

The installer copies each pack's skills into `.agents/skills/` (read by Codex, Copilot, and Gemini CLI, according to their documentation) and `.claude/skills/` (read by Claude Code), then runs the pack's own installer, if it has one, for anything else the pack needs. It is safe to run again: a re-install says how many files it replaced because they differed from the pack (local edits to installed skills are overwritten) and names files it found that the pack does not ship, which it leaves in place. Every pack name is checked before anything is written, and so is every place the skills are copied to: if one is a symbolic link, it refuses, because the write would land outside the project. A pack's own installer checks the other files it writes (bridge: `AGENTS.md` and `.claude/settings.json`) when it runs, after the skills are copied; it refuses a link there too and leaves those two files unchanged.

`--branch v0.2.0` pins the tested release; [CHANGELOG.md](CHANGELOG.md) lists what each release contains. To upgrade later, check out the new tag, then run the installer again in each project; until you do, a project keeps the version it has:

```bash
git -C ~/agent-skills fetch --tags && git -C ~/agent-skills checkout <new tag>
```

Commit the installed files so everyone who clones the project gets the skills. Agents load skills when a session starts, so start a new session after installing.

**Skills are installed per project.** A tool finds them through the folder a session is opened in, so open the project folder itself. A session opened at a parent folder, such as `~/projects/`, does not see the skills of the projects inside it.

**To use the skills in every project,** copy the skill folders into your personal skills folder instead. For Claude Code that is `~/.claude/skills/`:

```bash
cp -R ~/agent-skills/packs/*/skills/* ~/.claude/skills/
```

The commands then work in any project you open, with three limits:

- The code-quality after-edit hook, pre-commit hook and CI templates call the script inside the project, so a project that uses them still needs a project install. CI always needs the committed copy.
- The bridge startup reminder is not set up, so nothing tells you a handover is waiting; type `/bridge-takeover` yourself.
- Paths in the cheat sheets are written for a project install; from a personal install they start at `~/.claude/skills/`.

To upgrade, check out the new tag, delete the old skill folders and copy again. The installer has no option for this yet; `--user` is planned. Checked so far: the five commands appear in a new Claude Code session on Linux.

Some packs can also be used without installing, by pointing an agent at a skill's `SKILL.md`; the pack's README says when that works.

### Packs from other repositories

`--packs-dir` installs packs that live somewhere else, for example a private repository you share only with a team or course:

```bash
git clone git@github.com:<you>/<private-skills>.git ~/private-skills
bash ~/agent-skills/install.sh --packs-dir ~/private-skills/packs <pack>
```

The other repository only needs the same `packs/<name>/skills/<skill>/SKILL.md` layout. If two directories contain a pack with the same name, the first one wins, and this repository's `packs/` always comes first.

## Tool support

The skills use the open `SKILL.md` format, and the installer writes them where Claude Code, Codex, Copilot, and Gemini CLI look for them. Run a skill by its command (for example `/bridge-handoff` in Claude Code or `$bridge-handoff` in Codex), or ask for it in words; each tool matches skills on their description. A pack that needs more, such as a startup reminder, explains it in its README. See [Tested so far](#tested-so-far) for what has actually been run.

## Repository layout

```
install.sh                       # hub installer (bash)
install.js                       # hub installer (Node.js, same behaviour)
llms.txt                         # short summary of this repository for AI tools
packs/
  bridge/
    README.md                    # what the pack does and how to use it
    install.sh, install.js       # pack extras: AGENTS.md note, Claude Code hook
    templates/                   # files the pack extras write
    docs/bridge-flow.svg         # the animated diagram in the pack's README; not installed
    skills/
      bridge-handoff/SKILL.md, CHEATSHEET.md
      bridge-takeover/SKILL.md, scripts/promote.sh
    tests/run.sh                 # tests for this pack
  code-quality/
    README.md
    docs/code-quality-flow.svg   # the diagram in the pack's README; not installed
    skills/
      code-quality-rules/SKILL.md, references/, templates/, standards/ (guides, examples, presets)
      code-quality-check/SKILL.md, CHEATSHEET.md, scripts/check.mjs + scripts/lib/, references/rules/, templates/
    evals/                       # self-test cases (skill-creator / claude plugin eval); not installed
    tests/run.sh, standards-tools.sh, fixtures/
  sql-review/
    README.md
    docs/sql-review-flow.svg     # the diagram in the pack's README; not installed
    skills/
      sql-review/SKILL.md, CHEATSHEET.md, scripts/, references/, templates/
    evals/                       # self-test cases; not installed
    tests/run.sh, fake-docker.sh
tests/
  installer.sh                   # tests for the hub installers
  run-all.sh                     # runs every test above
```

## Adding a pack

1. Create `packs/<pack>/skills/<skill>/SKILL.md` for each skill, with `name: <skill>` (matching the folder) and a precise `description` that says when to use it.
2. Add `packs/<pack>/README.md`, a one-page `CHEATSHEET.md` in the pack's main skill folder (installed with it; at most 50 lines), and `packs/<pack>/docs/<pack>-flow.svg`, the diagram at the top of the README (not installed). Every pack has these three.
3. If the pack needs more than its skills (a note in `AGENTS.md`, a hook), add **both** `install.sh` and `install.js` to the pack. They receive `--target DIR` and, if the user passed it, `--no-hook`.
4. Add `packs/<pack>/tests/run.sh` and make `bash tests/run-all.sh` pass.
5. Add the pack to the [Packs](#packs) table, and to `llms.txt`.

A pack can also carry its own `LICENSE` if its terms differ from this repository's.

## Tested so far

- **Hub installers:** the automated tests below, on Linux and on macOS.
- **Per pack:** each pack's README lists exactly what was run, for example the [bridge](packs/bridge/README.md#tested-so-far) and [code-quality](packs/code-quality/README.md#tested-so-far) packs.
- **Not yet run anywhere:** hands-on use of the skills in an AI tool on macOS (only the automated tests ran there); Windows outside WSL.

Reports from other tools and platforms are welcome as issues.

## Testing

```bash
bash tests/run-all.sh      # needs bash, node and jq
```

## License

[MIT](LICENSE) © 2026 Narayana Bhat

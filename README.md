# Agent Skills

**Installable skill packs for AI coding agents.** Each pack is a small set of skills in the open `SKILL.md` format that solves one problem. Everything runs on your machine, through Git and the agent you already use, with any git host: no service, no account, no app on your repository.

## Packs

| Pack | Commands | What it does |
|---|---|---|
| [`bridge`](packs/bridge/README.md) | `/bridge-handoff`, `/bridge-takeover` | Passes a branch's working context to another person, timezone or machine through Git, with any AI tool or none |
| [`code-quality`](packs/code-quality/README.md) | `/code-quality-rules`, `/code-quality-check` | Engineering rules and language and database standards that agents follow while they write, with checks before, during and after coding |
| [`sql-review`](packs/sql-review/README.md) | `/sql-review` | Reviews database code for speed under load, resilience and injection, and can prove its main findings on a throwaway database |

Each pack's README says what it does, what it installs and uses, and its known limits.

## Install

Needs Git 2.23 or later, and Node.js 16.7 or later (or bash and jq with `install.sh`).

```bash
git clone --branch v0.2.0 https://github.com/n9hat/agent-skills.git ~/agent-skills
cd /path/to/your/project
node ~/agent-skills/install.js <pack>...       # or: bash ~/agent-skills/install.sh <pack>...
```

| Option | Effect |
|---|---|
| `PACK...` | Install these packs |
| `--all` | Install every pack found |
| `--list` | List the packs found, then exit |
| `--target DIR` | Install into `DIR` instead of the current directory |
| `--no-hook` | Skip startup hooks that a pack would add |
| `--packs-dir DIR` | Also look for packs in `DIR`, for example your own private packs |

- **What it writes.** Each pack's skills go into `.claude/skills/` (Claude Code) and `.agents/skills/` (Codex, Copilot, Gemini CLI). A pack that needs more says so in its README.
- **Safe to run again.** A re-install replaces the installed skills, so local edits to them are lost; it says how many files it replaced. It refuses to write through a symbolic link.
- **Afterwards.** Commit the installed files so everyone who clones the project gets the skills, then start a new session in the project folder itself. A session opened at a parent folder does not see them.
- **Upgrade.** `git -C ~/agent-skills fetch --tags && git -C ~/agent-skills checkout <new tag>`, then run the installer again in each project. [CHANGELOG.md](CHANGELOG.md) lists what each release contains.

### Use the skills in every project

Skills are installed per project. To have the commands in every project you open, copy the skill folders into your personal skills folder instead. For Claude Code:

```bash
cp -R ~/agent-skills/packs/*/skills/* ~/.claude/skills/
```

Two things do not come with a personal install: the bridge startup reminder (type `/bridge-takeover` yourself), and the code-quality hooks and CI templates, which call the script inside the project and so still need a project install. To upgrade, delete the old skill folders and copy again.

## Tool support

Runs on Linux, macOS and WSL. Developed and used with Claude Code; support for other tools follows their documentation. Run a skill by its command, for example `/bridge-handoff` in Claude Code or `$bridge-handoff` in Codex.

## Contributing

Bug reports are welcome as issues. [CONTRIBUTING.md](CONTRIBUTING.md) has the repository layout, how to add a pack and how to run the tests.

## License

[MIT](LICENSE) © 2026 Narayana Bhat

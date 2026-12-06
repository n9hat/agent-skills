# Contributing

Bug reports are welcome as issues. Say which pack and command, the tool and platform you ran it on, and what you expected.

## Repository layout

```
install.sh, install.js           # hub installers (bash, and Node.js with the same behaviour)
llms.txt                         # short summary of this repository for AI tools
packs/<pack>/
  README.md                      # what the pack does and how to use it
  docs/<pack>-flow.svg           # the diagram in the README; not installed
  docs/reference.md              # detail the README leaves out; not installed
  skills/<skill>/SKILL.md        # what gets installed, with its scripts, references and templates
  skills/<main skill>/CHEATSHEET.md   # one page for people, installed with the skill
  install.sh, install.js         # only if the pack needs more than its skills (bridge)
  evals/                         # self-test cases, where a pack has them; not installed
  tests/run.sh                   # tests for this pack
tests/
  installer.sh                   # tests for the hub installers and the documents
  run-all.sh                     # runs every test above
```

Only `packs/<pack>/skills/` is copied into a project.

## Adding a pack

1. Create `packs/<pack>/skills/<skill>/SKILL.md` for each skill, with `name: <skill>` (matching the folder) and a precise `description` that says when to use it.
2. Add `packs/<pack>/README.md`, a one-page `CHEATSHEET.md` in the pack's main skill folder (at most 50 lines), `packs/<pack>/docs/<pack>-flow.svg` and `packs/<pack>/docs/reference.md`. The README stays short and has a "What it installs and uses" section; the detail goes in the reference document.
3. If the pack needs more than its skills (a note in `AGENTS.md`, a hook), add **both** `install.sh` and `install.js` to the pack. They receive `--target DIR` and, if the user passed it, `--no-hook`.
4. Add `packs/<pack>/tests/run.sh` and make `bash tests/run-all.sh` pass.
5. Add the pack to the Packs table in the README, and to `llms.txt`.

A pack can carry its own `LICENSE` if its terms differ from this repository's.

## Packs in another repository

`--packs-dir` installs packs that live somewhere else, for example a private repository you share only with a team:

```bash
git clone git@github.com:<you>/<private-skills>.git ~/private-skills
bash ~/agent-skills/install.sh --packs-dir ~/private-skills/packs <pack>
```

The other repository only needs the same `packs/<name>/skills/<skill>/SKILL.md` layout. If two directories contain a pack with the same name, the first one wins, and this repository's `packs/` always comes first.

## What the installer checks

Every pack name is checked before anything is written, and so is every place the skills are copied to: if one is a symbolic link, the installer refuses, because the write would land outside the project. A re-install says how many files it replaced because they differed from the pack, and names files it found that the pack does not ship, which it leaves in place. A pack's own installer checks the other files it writes (bridge: `AGENTS.md` and `.claude/settings.json`) when it runs, and refuses a link there too.

## Testing

```bash
bash tests/run-all.sh                       # everything; needs bash, git, node and jq
bash packs/<pack>/tests/run.sh              # one pack
```

- **code-quality:** `tests/standards-tools.sh` runs every example and preset through the real tools when `CQ_TOOLS` points at a folder holding them; without it the run prints SKIPPED. `evals/` holds self-test cases in the layout that skill-creator and `claude plugin eval` read; running them uses real, billed model runs.
- **sql-review:** the suite is offline by default (a fake Docker and the real SQLite). `SQL_REVIEW_LIVE=postgres,mysql packs/sql-review/tests/run.sh` also starts real containers. Naming `sqlserver` or `oracle` there accepts that image's licence on your behalf; only do it if you accept those terms.
- The documents are tested too: the public documents carry no measurements, test counts or lists of where things were run, and each README stays short.

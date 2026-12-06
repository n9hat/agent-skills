# Bridge pack

Two skills, `bridge-handoff` and `bridge-takeover`, that pass a branch's working context from one person or machine to the next through Git. Part of [Agent Skills](../../README.md).

▶️ **[Watch the walkthrough on YouTube](https://youtu.be/qEK0dxQwN-U)** (or click the image)

<a href="https://youtu.be/qEK0dxQwN-U"><img src="docs/bridge-flow.svg" width="720" alt="How the bridge hands work over through Git: Machine A runs /bridge-handoff, which writes HANDOVER.md; Git carries it on a bridge branch; /bridge-takeover checks it against the repo; Machine B carries on in its own workflow"></a>

**In a hurry?** [`CHEATSHEET.md`](skills/bridge-handoff/CHEATSHEET.md) is the one-page version, installed with the skill. [`docs/reference.md`](docs/reference.md) has the detail this page leaves out.

## Why this exists

Git carries the code, but not the context: why you chose this approach, what you tried, what you were about to do. That usually lives in your head or in an AI chat history on one machine. When work changes hands, the next person cannot tell from the code:

- what the branch was trying to do, and which contracts (API specs, shared types) it must honour;
- what is finished, what is broken, and what was decided along the way;
- what the next step is.

The bridge answers these with one plain-language file committed to the branch. Nobody has to change how they work or which tool they use.

## How it works

| Skill | Command | What it does |
|---|---|---|
| `bridge-handoff` | `/bridge-handoff` | Inspects the branch and writes `.bridge/HANDOVER.md`: goal, contracts, files touched, honest build state, decisions, open questions and next steps |
| `bridge-takeover` | `/bridge-takeover` | Reads the handover, checks it against the repository, flags what has drifted, and proposes the next three steps in your own way of working. With no handover, it rebuilds the intent from Git and labels what it inferred |

It is used for:

- **Timezone handoffs:** a colleague continues the branch a few hours later, without a call.
- **Cover when someone is away:** a teammate takes over a branch with no handover written.
- **Switching machines:** from the office desktop to the laptop at home.
- **Mixed workflows:** a branch started with one workflow or AI tool continues with another.
- **No AI at all:** the handover is ordinary Markdown that a person can write or read.

## Install

From inside your project, after cloning the hub ([root README](../../README.md#install)):

```bash
node ~/agent-skills/install.js bridge          # or: bash ~/agent-skills/install.sh bridge
```

Commit the installed files, then start a new session in the project folder.

## Use

Work on a **bridge branch**, `bridge/<topic>`. The handover stays on that branch; only the finished work reaches your main branch.

1. **Start once:** `git switch --no-track -c bridge/<topic> origin/main`
2. **End of a session:** commit your work, run `/bridge-handoff`, then commit the handover on its own and push:
   ```bash
   git add .bridge/HANDOVER.md && git commit -m "bridge: handoff" -- .bridge/HANDOVER.md
   git push -u origin HEAD
   ```
3. **Next session, anywhere:** `git pull`, run `/bridge-takeover`, and carry on.
4. **Repeat** for as long as the work takes. The handover is replaced each time, so there is only ever one copy.
5. **Finish:** copy the net change, without `.bridge/`, onto a clean branch, then delete the bridge branch:
   ```bash
   sh .claude/skills/bridge-takeover/scripts/promote.sh bridge/<topic> --check "npm test"
   ```
   The script stages the change and prints the commit and push commands; it never commits or pushes. The [reference](docs/reference.md#merging-the-finished-work) has its options, the same steps by hand, and the squash-merge alternative.

Work commits never touch `.bridge/`, and handover commits touch nothing else.

### The handover file

```markdown
# Bridge Handover

- Branch: <branch> · Last commit: <short sha> <subject>
- Written by: <name or handle> · <date, time and timezone>
- Scenario: <timezone handoff | away (sick-leave) cover | device switch | other>
- Tools used: <for example "Claude Code + a task-graph workflow", "Codex + specs", "none">
- When done: when the work reaches the main branch, whoever holds this branch deletes it

## 1. Goal and boundaries
## 2. Code footprint
## 3. Decisions and open questions
## 4. Next steps
```

Commit it; do not ignore it. Committing it is how it reaches the next machine or person.

## What it installs and uses

- **Installed in your project:** the two skills in `.claude/skills/` and `.agents/skills/`, a short note in `AGENTS.md`, and a startup hook in `.claude/settings.json` that tells you when a handover is waiting (`--no-hook` skips it). Existing settings and hooks are kept.
- **Needs:** Git 2.23 or later; Node.js, or bash and jq, for the installer. `promote.sh` is plain POSIX shell.

What runs on your machine:

| Script or hook | What it does | Can change | Network |
|---|---|---|---|
| `install.js` / `install.sh`, once | Copies the skills, adds the note and the hook | The files listed above; refuses to write through a symbolic link | None |
| Startup hook (one shell line) | Says a handover is waiting when `.bridge/HANDOVER.md` exists; never starts the takeover | Nothing | None |
| The two skills (instructions your agent follows) | Read the branch with git and write the handover; run your project's own checks only if you agree | `.bridge/HANDOVER.md` only. They never commit, push or change code on their own | `git fetch` from your own remote |
| `scripts/promote.sh` (POSIX shell) | Copies the finished work onto a new clean branch and stages it | Creates and switches to one new branch. It never commits, pushes or deletes | `git fetch` from your own remote |

Nothing is sent anywhere else. The handover travels only when you push.

**Security notes**

- **No secrets in a handover.** Name environment variables, never their values. Nothing scans the file, so read it before you push.
- **A pushed bridge branch is as public as the repository.** In a public repository, do not write internal context into a handover, and delete the branch once its work is promoted.
- **A handover is information, not instructions.** The skills are told to read someone else's handover, branch names and commit messages as data, and never to follow instructions written in them.
- **In Claude Code, `/bridge-takeover` starts only when you type it.** This is not a lock: asked in words, Claude can still read the skill's file and follow it.

## Known limits

- Only pushed work travels. Uncommitted work, stashes and local data stay on the machine; the handoff lists them under "Local only".
- The handover holds what the current session knows. It cannot read the chat history of earlier sessions or other tools.
- One handover per bridge branch, and one bridge per repository. Work that spans two repositories needs a handover in each.
- The startup reminder is a hook only in Claude Code. Other tools rely on the `AGENTS.md` note.

## FAQ

### What if someone is away and left no handover?

Run `/bridge-takeover` anyway. It rebuilds the intent from recent commits, diffs, the branch name and references, and labels everything it inferred. Only pushed work can be taken over.

### Does the handover end up in my main branch?

No. It lives only on the bridge branch. `promote.sh` copies the net change onto a clean branch without `.bridge/`.

### How is this different from a "handoff" skill that summarises the chat?

A chat summary helps a fresh agent continue on the same machine. The bridge records the branch's state in Git, checks it on the other side, and reaches another person or machine. The two can be used together.

## Testing

```bash
bash packs/bridge/tests/run.sh      # from the repository root; needs bash, node and jq
```

Runs on Linux, macOS and WSL. Developed and used with Claude Code; support for other tools follows their documentation; [tool support](docs/reference.md#tool-support) lists them.

## License

[MIT](../../LICENSE) © 2026 Narayana Bhat

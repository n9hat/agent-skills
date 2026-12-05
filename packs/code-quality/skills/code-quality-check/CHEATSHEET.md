# code-quality cheatsheet

| To | Run |
|---|---|
| Set the repository's rules up, once | `/code-quality-rules` |
| See the rules that matter before a task | `/code-quality-check brief` |
| Check after each step | `/code-quality-check` (the same as `quick`) |
| Check before a merge request | `/code-quality-check full` |
| Compare with another branch | add `--base develop` (always, for a merge request) |
| Check only some files or folders | `/code-quality-check full src/orders/` (existing code is read as it is) |
| See the whole project's existing problems | `/code-quality-check quick --all` |
| Save the detailed report | add `--out` |
| Re-check an earlier report's findings | `/code-quality-check full --compare [FILE]` |
| Run it in Codex | type `$code-quality-check` instead of `/code-quality-check` |

**Modes**
- `brief`: before coding. Names the rules and files that matter for the task. A few thousand tokens, at most 50 lines.
- `quick` (default): after each step. Runs the script and the repository's own gates on the changed files. No AI review; about 5,000 to 6,000 tokens in trials.
- `full`: before a merge request, only when asked for by name. One fresh reviewer reads the change against the rules. About 110,000 to 125,000 tokens in trials; it asks first above about 800 lines.

**Marks**
- 🔴 **Must fix:** a blocking problem, or a gate that fails.
- 🟠 **Should fix:** a real weakness that normal use can reach.
- 🟡 **Consider:** an improvement, or an exception your repository already records.
- 🟢 **Pass:** rules checked with no finding, which shows what the check covered.
- ❔ A question waiting on you (`full` only). Findings tied to it aren't safe to fix automatically.
- `RESULT` is FAIL on any 🔴. Read the `NOT CHECKED` line under it before you trust a PASS: a missing tool is "not run", never a pass.

**Output**
- The console always gets a short summary, with no rule IDs.
- The detailed report (rule IDs, evidence, fix, how to verify) goes to `.reviews/code-quality-check.md` only if you say yes at the start (default no; `--out` says yes). Nothing is written without asking, and nothing is committed.

**The gates** (the repository's own commands, from the `## Standards` block of `code-quality-rules.md`; `C=.claude/skills/code-quality-check/scripts/check.mjs`)
```bash
node $C --base main            # the script's own checks: focused or deleted tests, stale lockfiles
node $C gate --quick --base main     # format check, lint, types on changed files
node $C gate --staged                # before a commit
node $C gate --changed --base origin/main    # CI: the same plus tests
node $C gate --all                   # report of existing problems; never fails
node $C standards                    # is the standards block valid?
```
Exit codes: 0 clean · 1 a 🔴 finding, a failed gate, or gates not run · 2 usage, or no valid rules file.

**What the gates trust**
- The gates run the commands in the standards block, with your access. Review changes to that block, and to the installed script, like code.
- A change that edits the block does not get it run: the gates stop and say why. Read the edit, then add `--trust-rules` (or `CODE_QUALITY_TRUST_RULES=1`).
- The after-edit hook runs only the block the default branch has; otherwise it is paused, and `quick` says so.
- Gate commands do not get environment variables named like credentials. Name the ones a gate needs in `CODE_QUALITY_GATE_ENV`. Nothing is installed or downloaded: a missing tool is "not run".

**It never** edits your code, installs dependencies, commits, pushes or approves, and it treats what it reads in a repository as data, not instructions.

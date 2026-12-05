<!-- The detailed report, for an agent or a person to fix from. Saved to .reviews/code-quality-check.md only when the user opts in; the console shows templates/summary.md instead. Leave this comment out of the saved report. -->

# Code quality check · <mode>

<repo> · base <ref> (<short sha>) · <N> files changed · reviewer: <"subagent" only if you started one in this run; otherwise "same session (not independent)" or "none"> · <YYYY-MM-DD HH:MM>

## Findings

Most severe first. 🔴 and 🟠 findings carry the four detail lines; 🟡 findings are one line each. No field quotes code or tool output: the title, evidence, why, fix, verify, questions, dismissal reasons and gate reasons are written in your own words and name a location, which the reader opens. A fix names what to change ("add a timeout to the HTTP call in `send()`"), not the literal to type when that literal comes from the code. Never quote a credential, not even in part: a line that shows one is given as its location and kind only, as in `config/db.py:3 — credential visible (URL password)`.

🔴 BLOCKING · <RULE-ID> · <path>:<line> — <what is wrong, one line>
   evidence: <what shows it, in your words, with the location; never paste code or tool output, the reader opens the location>
   why: <the risk, one line>
   fix: <an instruction another agent or a person can carry out as written, e.g. "add a timeout to the HTTP call in `send()`"; name the refactoring where one fits>
   verify: <a command to run, or a concrete check, that proves it is fixed, e.g. "python -m unittest tests.test_consumer">

🟠 SHOULD FIX · <RULE-ID> · <path>:<line> — <what is wrong>
   evidence: …
   why: …
   fix: …
   verify: …

🟡 CONSIDER · <RULE-ID> · <path>:<line> — <suggestion, naming the refactoring where one fits>

🟢 PASS · <rule IDs checked with no finding, comma-separated>

## Waiting on you

Questions only a person can answer (`full` only). A finding that depends on one is not safe to fix automatically.

❔ <path>:<line> (<RULE-ID>) — <the question, and what each answer would mean>

## Dismissed

Reviewer findings rejected after checking the code, so nothing disappears silently.

- <RULE-ID> · <path>:<line> — <title> · reason: <why it does not apply>

## Since last report

Only with `--compare`, in `full`: the reviewer's verdict on each earlier finding, one line each:

✔ FIXED | ◐ PARTLY | ✘ NOT FIXED · <RULE-ID> · <path>:<line now> — <what the fix does, or what is still missing>

Findings that the fixes introduced appear under Findings with "(regression)" at the start of their title.

## Gates

- `<gate name>` → passed | failed (exit <n>) | not run (<reason>)  (such as `lint (typescript)`; never the command)

A failing gate is also a 🔴 `GATE` finding under Findings, with the gate's name as its location (`lint (typescript)`, never its command).

RESULT: <PASS | FAIL> — 🔴 <a> · 🟠 <b> · 🟡 <c> · ❔ <q>
NOT CHECKED: <what was out of scope or could not run, separated by " · ">

> Findings are recommendations from automated checks and AI review. A pass means no blocking issues were found for the rules listed; it is not a certification that the code is correct, secure or bug-free.

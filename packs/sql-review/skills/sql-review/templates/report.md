<!-- The detailed report, for an agent or a person to fix from. Saved to .reviews/sql-review.md only when the person says yes (or passes --out); the console shows templates/summary.md instead. With --json, the same findings also go to .reviews/sql-review.json in the shape of templates/report.json. Leave this comment out of the saved report. -->

# SQL review · <quick | full>

<repo> · <<GitLab | GitHub> MR <link> (target <branch> | target <branch> (assumed)) | base <ref> (<short sha>) | base: none (scope from <source>)> · engine <name and version> · live check: <ran on <image> | not run (quick) | not run: <reason>> · <date>

## Findings

Most severe first. 🔴 and 🟠 findings carry the four detail lines; 🟡 findings are one line each. `<path>:<line>` is always a line that exists today; a new file you propose (a migration, say) belongs in `fix`, never in the location.

🔴 BLOCKING · <RULE-ID> · <path>:<line> — <what is wrong, one line>
   evidence: <checked | likely | reasoned | evident> — <the code, plan line, lock wait or output that shows it; for likely: "prove with full: <reason>">
   why: <what users or operators would see, and when: peak, deploy, growth>
   fix: <the smallest change: exact SQL, index definition or code>
   verify: <the plan, query or command that proves it is fixed>

🟠 SHOULD FIX · <RULE-ID> · <path>:<line> — <what is wrong>
   evidence: …
   why: …
   fix: …
   verify: …

🟡 CONSIDER · <RULE-ID> · <path>:<line> — <suggestion>
🟡 CONSIDER · <RULE-ID> · <path>:<line> — <finding> · accepted: <reason recorded in the repo>

🟢 PASS · <rule IDs checked with no finding, comma-separated>

## ❔ Waiting on the author

Everything a person must answer before the review is complete or a fix can be applied: questions of fact or intent, and decisions a fix depends on. A finding with an item here is not safe to fix automatically.

- ❔ <path>:<line> (<RULE-ID>) — question: <what only the author can answer>
- ❔ <path>:<line> (<RULE-ID>) — decision: <the choice a fix depends on>
- ❔ <path>:<line> — question: <one not tied to a finding>

## Existing problems (not part of this change)

Found nearby but older than this change. Listed so they are not lost; not accepted, and not counted below.

- <RULE-ID> · <path>:<line> — <what is wrong>

## Live check

Only in full: image, setup flags used, what was seeded (rows, shape, scaled down from what), what was proved, and that the scratch database was removed.

RESULT: <PASS | FAIL> — <R> rules checked · 🔴 <a> · 🟠 <b> · 🟡 <c> · ❔ <q>
NOT CHECKED: <rule groups not loaded · what was out of scope · what could not run, separated by " · ">

> Findings are recommendations from automated checks and AI review. A pass means no blocking issues were found for the rules listed; it is not a certification that the code is correct, fast or secure.

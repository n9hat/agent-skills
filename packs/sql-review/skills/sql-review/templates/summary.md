<!-- The console summary, for a person. Plain words: no rule IDs, no evidence/why/fix/verify blocks (those belong in templates/report.md, saved to .reviews/sql-review.md). One line per problem, so the 🔴 / 🟠 / 🟡 lines add up to the RESULT counts. Leave this comment out of what you print. -->

SQL review (<quick | full>): <PASS | FAIL>
<What was reviewed, in plain words: "MR 68 on GitLab (against develop, assumed)", "your branch against main", or "the files you named">
<N> problems: <a> must fix, <b> should fix, <c> to consider · <q> questions for you        (or: No problems found.)

<One line per problem, most serious first. Different problems never share a line; only repeats of the same kind share one, with ×<count>:>
<🔴 Must fix | 🟠 Should fix | 🟡 Consider>: <what is wrong, in plain words> (<plain in the code | worked out from the code | likely; full mode can prove it | proven on a test database>) [×<count>]
   Where: <a file and line, or "3 migrations in migrations/">
   What to do: <one plain sentence>

<If there are more than 8 problems: every 🔴 and 🟠 still gets its own line; the 🟡 ones become one line:>
🟡 And <c> more to consider: see the detailed report.

<If any, one line each: questions and decisions only a person can answer, in plain words:>
❔ <question or decision>

<If any:> Accepted as exceptions: <count> (<reason, in plain words>)

Test database: <"postgres:16, seeded 100k users and 1M orders, removed afterwards" | "not used (quick)" | "not used: <why>">

RESULT: <PASS | FAIL> — 🔴 <a> · 🟠 <b> · 🟡 <c> · ❔ <q>
NOT CHECKED: <in plain words, separated by " · ">

<If saved:> Detailed report for you or your agent: .reviews/sql-review.md<, and .reviews/sql-review.json with --json>
<Housekeeping questions, such as adding .reviews/ to .gitignore, go here as a plain sentence, without ❔.>
Findings are recommendations, not a certification.

<!-- The console summary, for a person. Plain words, no rule IDs, no evidence/fix/verify blocks: those go in the detailed report (templates/report.md). One line per problem, so the 🔴 / 🟠 / 🟡 lines add up to the RESULT counts. Leave this comment out of what you print. -->

Code quality check (<mode>): <PASS | FAIL>
<N> problems: <a> must fix, <b> should fix, <c> to consider · <q> questions for you        (or: No problems found.)

<One line per problem, most serious first. Different problems never share a line; only repeats of the same kind of problem share one, with ×<count>:>
<🔴 Must fix | 🟠 Should fix | 🟡 Consider>: <what is wrong, in plain words> [×<count>]
   Where: <a file, or "3 files in src/orders/">
   What to do: <one plain sentence>

<If there are more than 8 problems: every 🔴 and 🟠 still gets its own line; the 🟡 ones become one line:>
🟡 And <c> more to consider: see the detailed report.

<If any, one line each:>
❔ <a question about the code that only a person can answer, in plain words>

<If any:> Accepted as exceptions: <count> (<reason, in plain words>)

<With --compare, in full:> Since last report: <f> fixed · <p> partly · <n> not fixed · <u> not re-checked (outside the reviewed paths)

Tests and checks: <passed | failed: name | not run: why>

RESULT: <PASS | FAIL> — 🔴 <a> · 🟠 <b> · 🟡 <c> · ❔ <q>
NOT CHECKED: <in plain words, separated by " · ">

<If saved:> Detailed report for you or your agent: .reviews/code-quality-check.md
<Housekeeping questions, such as adding .reviews/ to .gitignore, go here as a plain sentence, without ❔.>
Findings are recommendations, not a certification.

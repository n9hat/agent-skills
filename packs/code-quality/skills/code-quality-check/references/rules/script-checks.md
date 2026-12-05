Applies to: reading the output of scripts/check.mjs.

# Checked by the script

`scripts/check.mjs` reports these IDs; the review does not repeat them.

| ID | What it flags | Severity |
|---|---|---|
| BAR-FOCUS-TEST | A test focused (`.only`, `fdescribe`, `fit`), so the others in its file stop running | 🔴 |
| BAR-TEST-DELETED | A test file deleted | 🔴 |
| DEP-LOCKFILE-STALE | A manifest's dependencies changed without its lockfile. Imports are not read: each language is named under NOT CHECKED with a dependency checker to run | 🟠 |
| GATE | One of the repo's own gate commands failed | 🔴 |

The script does not judge the rest of a lowered bar, and names it under NOT CHECKED: new suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors. The review reads the change for these (TDD, ERR and the repository's own limits), judging each in context: a line that only moved is not new, and a conditional skip is not a test switched off.

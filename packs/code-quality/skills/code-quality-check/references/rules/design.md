Applies to: every source file.

# Design principles

### SOC — Separation of concerns
- **Rule:** Business logic, data access and presentation (UI, HTTP handlers, CLI) live in separate units. Handlers translate and delegate; they hold no business rules. Domain logic does not open connections or format responses.
- **Check:** Judgement: read imports and call sites of changed units. An architecture-rule tool (e.g. dependency-cruiser, import-linter, ArchUnit) if the repo has one.
- **Severity:** 🟠; 🔴 when a layer rule the repo enforces is broken.

### TDD — Tests prove the change
- **Rule:** New or changed behaviour has tests that would fail without the change, including at least one failure path. Bug fixes come with a test that reproduces the bug.
- **Check:** Find the tests for each changed behaviour; ask "would this test fail if the change were reverted?". Test-first order cannot be proven from a diff; do not report on it.
- **Severity:** 🟠; 🔴 for an untested change to money, security, data deletion or migration code.

### SRP — Single responsibility
- **Rule:** One unit, one job. If describing it needs "and", split it. Default limits: function ≤ 50 lines, file ≤ 400 lines, ≤ 5 parameters, nesting ≤ 3 levels, cognitive complexity ≤ 15.
- **Check:** The repo's linter limits if set, else the defaults above on changed units.
- **Severity:** 🟡; 🟠 when a limit is exceeded by more than half.
- **Refactor:** Extract Function, Extract Class, Introduce Parameter Object, Split Phase.

### OCP — Extend, don't modify
- **Rule:** A new variant (type, provider, rule, transition) is added as a new unit behind an existing interface, not as another branch in a growing `switch`/`if` chain inside tested code.
- **Check:** Judgement: look for a type or kind switch that the change extends.
- **Severity:** 🟡; 🟠 when the same switch now appears in more than one place.
- **Refactor:** Replace Conditional with Polymorphism, Strategy, a lookup table.

### DIP — Depend on abstractions at boundaries
- **Rule:** Core logic depends on interfaces for I/O (database, queues, HTTP, clock, file system), so it can be tested without them. Follow the pattern the repo already uses; do not add interfaces with only one trivial use.
- **Check:** Judgement: does changed core code construct its own clients or read global state?
- **Severity:** 🟡.
- **Refactor:** Extract Interface, inject the dependency through the constructor or parameters.

### DRY — Reuse before adding
- **Rule:** Before adding a helper, search for an existing one. Do not copy a block of logic; extract it. Two similar lines are fine; the same rule written twice is not.
- **Check:** Search the repo for similar names and logic; a duplicate detector (e.g. jscpd, PMD CPD) if present.
- **Severity:** 🟡; 🟠 when copied logic will drift (validation, pricing, permissions).
- **Refactor:** Extract Function, Pull Up Method, reuse the existing helper.

### YAGNI — No speculative code
- **Rule:** Build what the task needs now. No unused parameters, options, abstractions, feature flags or "for later" code paths. Remove dead code the change leaves behind.
- **Check:** Unused-code tools (e.g. knip, vulture, deadcode) if present; judgement for unused generality.
- **Severity:** 🟡.
- **Refactor:** Remove Dead Code, Inline Function, Collapse Hierarchy.

### KISS — Simplest design that works
- **Rule:** Prefer the plain solution: standard library over a new dependency, a function over a class hierarchy, data over code. Clever code needs a reason.
- **Check:** Judgement: could a simpler shape pass the same tests?
- **Severity:** 🟡.
- **Refactor:** Inline Class, Replace Inheritance with Delegation, Substitute Algorithm.

### LOD — Law of Demeter
- **Rule:** Talk to immediate collaborators only. No reach-through chains like `order.customer.address.city`; ask the nearest object for what you need. Fluent builders and plain data records are exempt.
- **Check:** Look for property or call chains of three or more hops on domain objects in changed lines.
- **Severity:** 🟡.
- **Refactor:** Hide Delegate, Move Method.

### IDEM — Safe to run again
- **Rule:** Anything that can be retried or replayed leaves the system in the same state whether it runs once or several times: message and event handlers, webhooks, scheduled jobs, migrations, and "create" requests. For creates, let the client send a request key, or rely on the natural unique key, and answer a repeat with the record made the first time.
- **Check:** For each changed write path, ask "what happens if this runs twice?".
- **Severity:** 🟠; 🔴 for duplicate payments, emails or records that a retry will certainly cause.

### ERR — Errors are handled, never swallowed
- **Rule:** Expected failures (bad input, not found, conflict) are explicit results or typed errors that the caller handles. Unexpected failures propagate to one boundary handler that logs them with context. No empty catch blocks, no catch-all that hides the cause, no stack traces in user-facing responses.
- **Check:** Read every changed `catch`/`except`/`rescue`/`if err != nil`.
- **Severity:** 🟠; 🔴 when a failure is silently swallowed on a write path.

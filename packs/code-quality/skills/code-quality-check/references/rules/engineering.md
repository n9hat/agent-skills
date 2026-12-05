Applies to: every source file.

# Engineering practice

### EDGE — Edge cases
- **Rule:** Changed code handles empty, null/missing, zero, negative, very large, duplicate, out-of-order and concurrent inputs, plus boundary values (first, last, off-by-one), time zones and encodings where relevant.
- **Check:** List the inputs of each changed unit and check each case is handled or impossible.
- **Severity:** 🟠.

### MAGIC — No magic values
- **Rule:** Thresholds, limits, URLs, factors, option lists and lookup tables are named constants or, if they change by environment or business decision, configuration or data. Not bare literals in code.
- **Check:** Look for unexplained numeric and string literals in changed logic.
- **Severity:** 🟡; 🟠 when the same value is repeated in more than one place.
- **Refactor:** Replace Magic Value with Named Constant or Configuration.

### TIMEOUT — Timeouts, resources and concurrency
- **Rule:** Every network or I/O call has a timeout. Retries are bounded, with backoff and jitter. Connections, files, locks and streams are closed on every path (`finally`, `with`, `using`, `defer`). Shared state is protected; no unbounded queues, caches or loops.
- **Check:** Read changed I/O calls and resource acquisitions.
- **Severity:** 🟠; 🔴 for a leak on a hot path.

### SEC — Security and privacy
- **Rule:** Validate input at trust boundaries. Parameterised queries only. No secrets, tokens or keys in code, config or logs. No personal data (names, emails, phone numbers, addresses, IDs) in logs or error messages. Check authorisation on every changed endpoint. Encode output for its context (HTML, shell, SQL).
- **Check:** Judgement plus the repo's security scanners (e.g. semgrep, bandit, gosec, gitleaks) if present.
- **Severity:** 🔴 for injection, a secret, missing authorisation or leaked personal data; 🟠 otherwise.

### OBS — Observability
- **Rule:** Failures and important state changes are logged with context (what, which ID, why), structured where the repo uses structured logs. Long-running or external work has metrics or traces if the repo has them. No log spam inside loops.
- **Check:** Read the failure paths of changed code.
- **Severity:** 🟡; 🟠 when a failure path leaves no trace at all.

### WIRE — New code is reachable
- **Rule:** Every new component (handler, job, consumer, route, hook, config key) is registered and called from a live entry point, not only from tests.
- **Check:** For each new public unit, find a non-test caller or registration.
- **Severity:** 🔴 when a feature is built but never wired in.

### DEPS — Dependencies
- **Rule:** New imports are declared in the manifest, in the right section (runtime vs development), with the lockfile updated and the package installed. Prefer the standard library or an existing dependency over a new one.
- **Check:** The script's DEP-* checks; the language's own tool where the script reports NOT CHECKED.
- **Severity:** 🔴 for an undeclared or dev-only runtime dependency; 🟠 otherwise.

### NAME — Naming
- **Rule:** Names say what a thing is or does, in the domain's words. Follow the language's official or community standard unless the repo's linter or existing code sets another:

  | Language | Convention |
  |---|---|
  | Python | PEP 8: `snake_case` functions, variables and modules; `PascalCase` classes; `UPPER_CASE` constants |
  | JavaScript / TypeScript | `camelCase` values and functions; `PascalCase` classes, types and components; file names as the repo does |
  | Java / Kotlin | `camelCase` methods and fields; `PascalCase` types; lower-case packages |
  | Go | Effective Go: `MixedCaps`, capitalised = exported, short lower-case package names, no underscores |
  | Rust | `snake_case` functions and modules; `PascalCase` types; `SCREAMING_SNAKE_CASE` constants |
  | C# | .NET guidelines: `PascalCase` types and public members; `camelCase` locals and parameters; `I` prefix for interfaces |
  | Ruby | `snake_case` methods; `PascalCase` classes; `?` for predicates, `!` for mutating methods |
  | PHP | PSR-1 / PSR-12: `PascalCase` classes; `camelCase` methods |
  | Shell | `lower_snake` locals; `UPPER_SNAKE` environment and exported variables |
  | SQL | see DB-NAME in `data.md` |
  | IaC / Kubernetes | Terraform `snake_case` resource names; Kubernetes names lower-case `kebab-case` |
- **Check:** The repo's linter; judgement for meaning.
- **Severity:** 🟡; 🟠 when a name is misleading.
- **Refactor:** Rename.

Applies to: new or substantially changed source files and modules.

# Documentation

### DOC-HEADER — Each source file says what it is
- **Rule:** Each non-trivial source file starts with a short comment: its purpose, the features it covers, and the patterns or principles it relies on (e.g. "Repository; handlers are idempotent"). A few lines, kept current. Not needed for tests, configuration or generated files.
- **Check:** Read the top of each new or substantially changed file.
- **Severity:** 🟡.

### DOC-README — Each module has an overview
- **Rule:** Each module or package has a README with a high-level overview: what it does, its main entry points, what it depends on and what depends on it, and how to run and test it. Update it when the module's public surface changes.
- **Check:** New module without a README; public surface changed with no README change.
- **Severity:** 🟡; 🟠 for a new module with none.

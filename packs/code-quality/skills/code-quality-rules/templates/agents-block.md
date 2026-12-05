<!-- code-quality:begin -->
## Code quality

Authoring checks: on

- Follow `code-quality-rules.md`. Before editing a file, read the guides its pattern lists (in docs/standards/), and docs/standards/team.md:
  - `<pattern>`: <guide>.md, <guide>.md
- Don't format by hand: the formatter runs after each edit. Never add a lint suppression or loosen a setting without asking.
- Change `on` to `off` above to pause the authoring checks below (`/code-quality-check` and the gate commands after each step); agents still follow `code-quality-rules.md`. Where this note, `code-quality-rules.md` or a guide differs from a rule written elsewhere in this repository (this file, `CLAUDE.md`, `CONTRIBUTING.md`, a style guide, `docs/standards/team.md`), the stricter rule wins; where neither is stricter (a convention), the repository's own rule wins.
- Before a task: `/code-quality-check brief`, and plan for the edge cases and tests it lists.
- After each step: `/code-quality-check` (quick), and fix what it reports before moving on. Without the skills, run the gate commands in `code-quality-rules.md`.
- Before a merge request: `/code-quality-check full`, only when the person asks for it. Findings are recommendations, not a certification.
<!-- code-quality:end -->

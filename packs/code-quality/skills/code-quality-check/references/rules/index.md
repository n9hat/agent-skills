# Default rules

Generic, widely accepted engineering practice for any language and any deployment target: on-prem, containers, or any cloud (AWS, GCP, Azure, Oracle). Nothing here is specific to a company, product or domain.

How to use these files:
- Each rule has an ID (`### ID — title`), the rule, how to check it, and its default severity. Report findings with the ID.
- **Load only what applies.** Each file below starts with an "Applies to" line; open only the files whose line matches the change. `brief` mode reads only those lines and the `###` headings.
- **The stricter rule wins.** If the repo's linter, formatter, `code-quality-rules.md` or its own standards documents set a limit or a style that differs from the default here, the stricter rule wins; where neither is stricter (a convention), the repository's own rule wins.
- **New code meets the bar; old code must not get worse.** Judge the lines a change adds or touches. Point at older code only when the change makes it worse or depends on it.
- Severity: 🔴 BLOCKING (must fix before merge) · 🟠 SHOULD FIX (real risk) · 🟡 CONSIDER (improvement or refactoring) · 🟢 PASS.

## Files

| File | Group | When it applies |
|---|---|---|
| [`design.md`](design.md) | Design principles | every source file |
| [`engineering.md`](engineering.md) | Engineering practice | every source file |
| [`data.md`](data.md) | Data and database design | the change touches a schema, migration, ORM model or SQL |
| [`documentation.md`](documentation.md) | Documentation | new or substantially changed source files and modules |
| [`cloud.md`](cloud.md) | Cloud and deployment | the change touches infrastructure as code (Terraform, OpenTofu, CloudFormation, AWS CDK, Bicep, ARM, Pulumi), serverless config (Serverless Framework `serverless.yml`, AWS SAM `template.yaml`, Azure Functions `host.json` / `function.json`, Google Cloud Functions or Cloud Run config), container files (Dockerfile, compose), or Kubernetes / Helm manifests. Provider-neutral: AWS, GCP, Azure, Oracle Cloud and others |
| [`script-checks.md`](script-checks.md) | Checked by the script | reading the output of scripts/check.mjs |

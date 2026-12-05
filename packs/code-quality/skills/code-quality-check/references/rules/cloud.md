Applies to: changes that touch infrastructure as code (Terraform, OpenTofu, CloudFormation, AWS CDK, Bicep, ARM, Pulumi), serverless config (Serverless Framework `serverless.yml`, AWS SAM `template.yaml`, Azure Functions `host.json` / `function.json`, Google Cloud Functions or Cloud Run config), container files (Dockerfile, compose), or Kubernetes / Helm manifests. Provider-neutral: AWS, GCP, Azure, Oracle Cloud and others.

# Cloud and deployment

### CLOUD-SECRETS — Secrets stay out
- **Rule:** No secrets in code, IaC, images, environment files or logs. Read them at runtime from a secret manager or injected environment.
- **Check:** Read changed config; a secret scanner (e.g. gitleaks, trufflehog) if present.
- **Severity:** 🔴.

### CLOUD-IAM — Least privilege
- **Rule:** Roles, policies and service accounts grant only the actions and resources needed. No wildcard actions or resources without a reason; no public buckets, ports or endpoints by default.
- **Check:** Read changed IAM and network rules; tfsec, checkov or trivy if present.
- **Severity:** 🔴 for public exposure or wildcard admin rights; 🟠 otherwise.

### CLOUD-STATELESS — Stateless, healthy, graceful
- **Rule:** Services keep no state on local disk or in memory between requests (use managed stores). They expose health and readiness checks and shut down gracefully on termination signals, finishing or handing back in-flight work.
- **Check:** Read changed service code, probes and shutdown handling.
- **Severity:** 🟠.

### CLOUD-RETRY — Calls between services are resilient
- **Rule:** Calls to other services and cloud APIs have timeouts, bounded retries with backoff and jitter, and a defined behaviour when the dependency is down (fail fast, fallback or queue). Serverless functions finish within their timeout.
- **Check:** Read changed client calls and function timeouts.
- **Severity:** 🟠.

### CLOUD-DUP — Duplicate delivery is expected
- **Rule:** Queues, streams, event buses and serverless triggers may hand the same message over twice, or in a different order. A handler remembers what it has already processed (by the message's own ID or a business key) so a repeat does nothing, and does not assume ordering. Messages that keep failing are parked in a dead-letter queue instead of retrying forever.
- **Check:** Read each changed handler.
- **Severity:** 🔴 when a duplicate causes a wrong side effect; 🟠 otherwise.

### CLOUD-LIMITS — Bounded resources and cost
- **Rule:** Containers and functions set CPU and memory limits; autoscaling and concurrency have maximums; storage has retention or lifecycle rules. Nothing scales or costs without a ceiling.
- **Check:** Read changed manifests and serverless config.
- **Severity:** 🟠.

### CLOUD-PIN — Pinned and reproducible
- **Rule:** Base images, IaC providers and modules, Helm charts and runtimes are pinned to versions (or digests), not `latest`. Images run as a non-root user.
- **Check:** Read changed Dockerfiles, provider blocks and chart references; hadolint or kubeconform if present.
- **Severity:** 🟠.

### CLOUD-OBS — Operable in production
- **Rule:** Logs go to standard output as structured lines; requests carry a trace or correlation ID across services; alarms or alerts exist for the new component's failure modes.
- **Check:** Read changed service and monitoring config.
- **Severity:** 🟡; 🟠 for a new production component with no alerting.

# Change: session expiry and nightly cleanup

Adds `migrations/versions/018_session_expiry.py` and `app/cleanup.py`.

- Sessions get an `expires_at` column, so the app can stop trusting a session after 30 days.
- A nightly job marks devices that have not reported for 90 days as inactive, and removes audit
  rows older than a year.

Production: Postgres 16. `sessions` has about 2 million rows, `devices` about 400,000 and
`audit_log` about 80 million. Deploys are rolling: the migration job runs first, then pods are
replaced over about 10 minutes. Users stay signed in across a deploy today.

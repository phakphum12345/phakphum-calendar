# Laravel Production Readiness and Deployment Runbook

This runbook prepares the Shift Tools Laravel API for a deliberate production
deployment. It does not declare a deployment complete and does not authorize
publishing a backend URL. Production remains disabled until every release gate
below has evidence.

## 1. Runtime and deployment boundary

- PHP 8.4.1+ and Composer 2, matching `backend/composer.json`.
- Serve Laravel through a production PHP runtime and HTTPS reverse proxy or
  managed application platform. Do not expose `php artisan serve` publicly.
- Point the web server document root at `backend/public`; never expose the
  repository root, `.env`, `vendor`, or `storage`.
- Keep `APP_DEBUG=false` and `APP_ENV=production`.
- Use a durable production database. SQLite is the documented local/test
  default; the repository CI currently runs the Laravel suite against SQLite.
  MySQL/PostgreSQL production compatibility is not considered verified until
  migrations and the full feature suite have been exercised against the
  selected production engine.
- Persist Laravel storage only where the application requires it. Keep
  database backups and any required storage backups outside the application
  container.

## 2. Required environment configuration

Set these values in the hosting provider's secret/environment manager, not in
Git, build logs, client-side Flutter defines, or checked-in files.

| Variable | Production requirement |
| --- | --- |
| `APP_ENV` | `production` |
| `APP_DEBUG` | `false` |
| `APP_KEY` | Unique generated Laravel key; preserve it across releases and restores |
| `APP_URL` | Canonical HTTPS API origin |
| `GOOGLE_ALLOWED_CLIENT_IDS` | Comma-separated exact Google OAuth client IDs accepted by this API |
| `GOOGLE_CERTS_URL` | Google's certificate endpoint unless an approved alternative is configured |
| `FRONTEND_ALLOWED_ORIGINS` | Exact HTTPS frontend origins, comma-separated, no paths or wildcards |
| `DB_CONNECTION` | Explicit production database driver |
| `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` | Production database credentials; use provider TLS options where required |
| `WEB_PUSH_VAPID_PUBLIC_KEY` | Public VAPID key matching the private key |
| `WEB_PUSH_VAPID_PRIVATE_KEY` | Secret VAPID private key |
| `WEB_PUSH_VAPID_SUBJECT` | Valid operational contact URI |

Use the provider's secure secret store for credentials. Do not reuse the
repository's example values or a development `APP_KEY`. The Laravel key is
also used to decrypt encrypted Schedule payloads; losing or changing it without
a planned data re-encryption procedure can make existing data unreadable.

For Flutter Web, configure the GitHub repository variable
`ORGANIZATION_API_BASE_URL` to the API's HTTPS origin. The value is a build-time
public origin, not a secret. The Flutter build must reject non-HTTPS production
origins. Leave it empty only for the explicitly labelled Personal/local-only
web publication.

## 3. Pre-deployment validation

Run from `backend/` in a clean checkout using the same PHP minor version and
extensions as the target runtime:

```bash
composer validate --strict
composer install --no-interaction --prefer-dist --no-progress
composer audit --locked
vendor/bin/pint --test app config database routes tests
php artisan test
php artisan route:list --path=api/v1
php artisan migrate:status
```

Before approving a production database engine, run the migration and complete
Feature/Unit suite against a disposable database of that same engine. The
current CI SQLite pass alone is not evidence of MySQL or PostgreSQL compatibility.

Check that the selected frontend origin is present exactly in
`FRONTEND_ALLOWED_ORIGINS`. Confirm that Google OAuth client IDs match the
audiences used by the Flutter sign-in flow. Authentication deliberately fails
closed when no accepted audience is configured.

## 4. Safe release sequence

1. Confirm the target environment, database engine, TLS, secrets, and backup
   destination. Keep the current application version serving traffic.
2. Take a database backup and verify that the backup artifact is readable.
3. Build/install the exact reviewed commit; do not deploy a moving branch.
4. Run `php artisan migrate --force` only after reviewing the pending migration
   list and confirming the backup. Never use `migrate:fresh` or destructive
   schema reset commands against production.
5. Run `php artisan config:cache`, `php artisan route:cache`, and
   `php artisan view:cache` as appropriate for the hosting platform.
6. Start/restart the PHP application and any required queue worker processes.
   If notification outbox delivery is enabled, verify the configured worker
   and delivery schedule rather than assuming queued notifications are sent.
7. Verify `GET /api/v1/health` and `GET /api/v1/ready` over HTTPS. Liveness
   reports process status; readiness currently verifies database connectivity
   only. Neither endpoint proves Google OAuth or every feature is configured.
8. Verify `X-Request-ID` is returned. Perform authenticated smoke tests with a
   dedicated test Google account and non-production data.
9. Build and publish Flutter with the exact HTTPS
   `ORGANIZATION_API_BASE_URL`; verify the published `deployment.json` commit
   SHA and test the app against the same backend origin.
10. Record the deployed backend commit, frontend commit, migration status,
    smoke-test evidence, backup reference, and rollback decision.

## 5. Data and account boundaries

- Google ID tokens are verified by the Laravel API; the API does not accept an
  email-only identity claim. Account collisions are not auto-linked by email.
- Schedule records are currently scoped to the authenticated user
  (`owner_user_id`) and protected by revision tokens. This supports that
  account's server-backed persistence; it is not yet an organization-wide
  shared Schedule repository.
- Organization membership, role checks, join requests, policies, work
  confirmations, and shift-pay records are organization-scoped APIs. Verify
  owner/admin/staff access with separate test accounts before production use.
- Calendar Sync Coordination stores per-account runs, leases, and operation
  records. The Laravel service coordinates client-side Google Calendar writes;
  it does not itself create, update, or delete Google Calendar events.
- The Flutter recovery/resume experience must be verified separately before
  claiming interrupted Calendar sync can be fully resumed across devices.
- Keep `APP_KEY` stable and back it up securely with the database backup.
  Schedule payloads use Laravel encryption. Never log bearer tokens, OAuth
  credentials, full roster payloads, or VAPID private keys.

## 6. Current limitations / explicit release blockers

Do not mark the backend as production-ready until these are resolved with
evidence:

- No production backend origin or hosting target is currently recorded in this
  repository's deployment configuration.
- Production database engine compatibility is not proven by the SQLite-only
  Laravel CI job.
- Organization membership APIs exist, but Schedule storage is user-owned;
  organization-wide shared Schedule semantics and conflict rules still need
  an explicit implementation and acceptance tests.
- Calendar Sync Coordination has durable run/operation APIs, but complete
  cross-device recovery must be demonstrated by Flutter integration tests.
- Queue/outbox delivery, monitoring/alerting, backup retention, and restore
  drills must be configured and exercised in the selected hosting environment.
- Google OAuth production client IDs, frontend CORS origins, VAPID keys, and
  database credentials must be supplied through the deployment secret manager.

## 7. Post-deployment acceptance checklist

- [ ] Exact backend commit SHA is recorded and matches the deployed artifact.
- [ ] HTTPS certificate is valid; HTTP is redirected or rejected.
- [ ] `APP_ENV=production`, `APP_DEBUG=false`, and `APP_KEY` is present.
- [ ] Database connection and all migrations are healthy.
- [ ] Google sign-in succeeds with the intended OAuth client; invalid audience
      and missing bearer token are rejected.
- [ ] User A cannot read or mutate User B's Schedule, documents, or sync runs.
- [ ] Organization members cannot cross organization boundaries; only
      authorized roles can administer membership and policies.
- [ ] Schedule revision conflicts do not overwrite newer data.
- [ ] Calendar event writes are confirmed by the Flutter Google Calendar
      provider; the backend ledger is not mistaken for the provider.
- [ ] Queue/outbox processing, monitoring, backup, and restore have evidence.
- [ ] Flutter deployment uses the same HTTPS backend origin and exact commit
      evidence is checked.
- [ ] Rollback procedure is documented and tested without deleting user data.

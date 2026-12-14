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
  default. The repository CI verifies Laravel migrations and the full feature
  suite against SQLite (in-memory) and MySQL 8.4. Both database jobs passed on
  `main` commit `2d2926ee1d286e6d01be3fd01366c838694d6359` (2 December 2026).
  PostgreSQL is not covered by the current backend CI. These tests establish
  compatibility evidence for the tested engines; they do not identify or
  validate the eventual production host, its exact database version, schema
  state, TLS settings, backup process, or operational configuration.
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
| `WEB_PUSH_VAPID_SUBJECT` | Valid operational contact URI |\n| `ROSTER_ANALYZER_URL` | Private network URL for the Python evidence service; not a public Flutter endpoint |\n| `ROSTER_ANALYZER_INTERNAL_TOKEN` | High-entropy shared secret stored only in Laravel/Python secret managers |\n| `ROSTER_ANALYZER_TIMEOUT` | Bounded upstream request timeout in seconds (default 45) |

Keep the Python roster analyzer on a private network with no public ingress. Laravel is its only intended caller; configure the same generated high-entropy internal token in the Laravel and Python service secret stores. Do not place the token in Git, Flutter build variables, logs, or client responses. Deploy the Python image from `services/roster_analyzer/Dockerfile` with Thai and English Tesseract language data. Its readiness endpoint verifies those language packs. A healthy Python service does not by itself enable roster analysis: the Laravel proxy must be configured and the Flutter reviewed-import integration must pass its own acceptance tests.\n\nUse the provider's secure secret store for credentials. Do not reuse the
repository's example values or a development `APP_KEY`. The Laravel key is
also used to decrypt encrypted Schedule payloads; losing or changing it without
a planned data re-encryption procedure can make existing data unreadable.

For Flutter Web, configure the GitHub repository variable
`ORGANIZATION_API_BASE_URL` to the API's HTTPS origin when enabling the full
shared organization backend. The value is a build-time public origin, not a
secret. The Flutter build must reject non-HTTPS production origins.

For compensation-only backend integration, configure the separate GitHub
repository variable `SHIFT_PAY_API_BASE_URL` to the same Laravel API's HTTPS
origin. This enables employment/compensation profiles, shift-pay rules, work
confirmations, calculation snapshots, personal estimates, and monthly/personal
statements without switching Schedule storage away from local
SharedPreferences. When `SHIFT_PAY_API_BASE_URL` is empty, the app reuses
`ORGANIZATION_API_BASE_URL` for backward compatibility. Do not put credentials
or bearer tokens in either frontend variable.

## 2A. Existing local Schedule data — migration gate

Setting the Flutter build-time variable `ORGANIZATION_API_BASE_URL` changes the
production dependency graph: `AppDependencies` selects
`BackendScheduleRepository` instead of
`SharedPreferencesScheduleRepository`. The current startup path loads the
configured repository; it does not enumerate and copy existing local
SharedPreferences Schedule records to Laravel.

The separate `SHIFT_PAY_API_BASE_URL` variable does not change the
Schedule repository selection and therefore does not trigger this Schedule
migration gate. It only configures the Shift Pay/organization API client used
by compensation and work-confirmation screens.

- Existing local Schedule data is not deleted by this switch. It remains in
  the device's SharedPreferences namespace, but it is no longer the selected
  repository and may not appear while the app is using the backend.
- The backend Schedule API is currently account-scoped by verified Google
  identity (`owner_user_id`), not organization-scoped. Configuring the URL
  does not create a shared organization roster.
- Do not enable the backend origin for existing users until a separately
  reviewed migration flow has been implemented and tested. It must enumerate
  local Schedule IDs, export/backup each source payload, authenticate the
  destination account, detect server-side conflicts without overwriting,
  conditionally create each destination record, read it back and compare its
  canonical fingerprint, and record per-Schedule success/failure for safe
  retry. The source copy must remain untouched until explicit verification
  and an approved cleanup decision.
- Current recovery features are not a full canonical Schedule backup:
  Timeline archives store source-sheet revisions, monthly Drive archives copy
  the original workbook, Grid recovery restores a reviewed import, and the
  documentation backup covers the documentation library. None is a verified
  backup/export of every local canonical Schedule record. The migration work
  must add a versioned Schedule export artifact, checksum/read-back validation,
  and a restore test before any source copy can be treated as backed up.
- Do not attempt to migrate by simply opening and saving the Schedule in the
  new backend mode. The backend repository's conditional-write contract and
  exact revision tokens must be used; an existing destination must require
  explicit user conflict resolution.
- Keep local-only publication as Personal mode until the migration gate,
  organization Schedule ownership contract, and cross-device acceptance tests
  are complete.

This gate is separate from Laravel deployment readiness. A healthy backend
and a valid HTTPS origin do not prove that user data has been migrated.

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

The current CI runs migrations and the complete Laravel feature/unit suite
against SQLite and MySQL 8.4. Before production approval, verify the selected
engine and exact major/minor version. If production uses MySQL 8.4, retain the
matching CI evidence and rehearse migrations against a disposable staging
instance with the same server configuration. If production uses PostgreSQL
or another engine, add and pass a dedicated migration plus full-suite CI job
for that engine first. In every case, separately rehearse backup and restore.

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
6. Start/restart the PHP application and any required Laravel queue workers.
   The repository also schedules `notifications:deliver --limit=50` every
   minute through Laravel's scheduler, with overlap protection. Configure the
   host to invoke `php artisan schedule:run` every minute (or its platform
   equivalent), then run `php artisan notifications:deliver --limit=50`
   manually as a smoke test and verify sent, retried, dead-lettered, and
   no-subscription counts. The outbox command is not a substitute for a
   separately required Laravel queue worker.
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
- CI currently verifies SQLite and MySQL 8.4 migrations plus the complete
  Laravel feature/unit suite; PostgreSQL is not covered. The actual production
  engine/version and its schema, TLS, backup, and restore configuration remain
  unconfirmed until a staging environment is selected and exercised.
- Organization membership APIs exist, but Schedule storage is user-owned;
  organization-wide shared Schedule semantics and conflict rules still need
  an explicit implementation and acceptance tests.
- Calendar Sync Coordination has durable run/operation APIs, but complete
  cross-device recovery must be demonstrated by Flutter integration tests.
- Queue/outbox delivery, monitoring/alerting, backup retention, and restore
  drills must be configured and exercised in the selected hosting environment.
- Google OAuth production client IDs, frontend CORS origins, VAPID keys, and
  database credentials must be supplied through the deployment secret manager.



### Current frontend publication evidence — 2026-12-06

The Flutter web frontend was published to [GitHub Pages](https://phakphum12345.github.io/phakphum-calendar/) at SHA `919a370c6242eeda6ac71bb83a610709a459b3c4`. The `Build and Deploy Web` workflow observed an empty `ORGANIZATION_API_BASE_URL`, selected `local-only` mode, deployed the Pages artifact, fetched the site root and `deployment.json`, and verified the exact deployed SHA. This is a successful **personal/local-only frontend publication**, not a Laravel backend deployment. No production API origin, database host, backend secret set, migrations, queue worker or scheduler has been established by this evidence.

## 7. Post-deployment acceptance checklist

- [ ] Exact backend commit SHA is recorded and matches the deployed artifact.
- [ ] HTTPS certificate is valid; HTTP is redirected or rejected.
- [ ] `APP_ENV=production`, `APP_DEBUG=false`, and `APP_KEY` is present.
- [ ] Database connection and all migrations are healthy.
- [ ] Production engine/version matches a tested CI target, and a staging
      migration plus backup/restore rehearsal has succeeded.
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

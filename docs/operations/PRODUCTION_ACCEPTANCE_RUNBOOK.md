# Production acceptance and release runbook

- Status: operational procedure; production readiness is **not established** by this document.
- Applies to: Flutter clients, Laravel API, database, Google integrations, Web Push, GitHub Pages and platform release artifacts.
- Principle: build success, a green parent workflow, an uploaded unsigned artifact, or a configured secret name is not proof of a deployed and usable product.



## Current observed deployment snapshot — 2026-12-06

- Frontend URL: [https://phakphum12345.github.io/phakphum-calendar/](https://phakphum12345.github.io/phakphum-calendar/).
- Deployed frontend SHA: `919a370c6242eeda6ac71bb83a610709a459b3c4` (PR #342 merge).
- GitHub Actions `Build and Deploy Web` / `Deploy GitHub Pages` completed successfully. The workflow recorded `PUBLISH_MODE=local-only` because `ORGANIZATION_API_BASE_URL` was empty, fetched both the site root and `/deployment.json`, and verified the deployment SHA exactly.
- This proves the **personal/local-only frontend is published** at the recorded SHA. It does **not** prove a Laravel backend deployment, organization/shared mode, multi-user persistence, Google server integration, or production readiness.
- The PR #342 merge SHA's overall post-merge push matrix was 8/11 successful at the latest refresh, with 3 workflows still in progress; the Pages deployment job itself had already passed.

## 1. Release identity and evidence

For every candidate release, record all of the following in the release record:

| Field | Required evidence |
|---|---|
| Source | repository, target branch, full commit SHA, tag and PR list |
| Validation | exact-SHA check runs, conclusion, workflow/run URL, skipped checks and rationale |
| Backend | deployment environment, API origin, deployed backend SHA, migration batch and health response |
| Web | Pages URL, deployed frontend SHA, cache/version result and browser smoke test |
| Native artifacts | platform, artifact URL, version, signing identity, checksum and clean-install result |
| Data safety | backup ID/time, restore drill result, retention and rollback target |
| Integrations | OAuth client/origin/redirect verification, Google account test result, VAPID delivery result |
| Operations | scheduler/worker state, monitoring/alerts, owner and incident contact |

Do not combine evidence from different SHAs into one pass claim. If the deployed frontend and backend are intentionally different revisions, record and test the compatibility pair.

## 2. Pre-deployment gates

1. Freeze the candidate SHA and enumerate every included PR.
2. Inspect the complete diff for accidental data deletion, schema/API incompatibility, secrets, debug output and generated-file drift.
3. Require every applicable check on the exact candidate SHA to finish successfully. A skipped, cancelled, neutral, queued, in-progress, missing or unknown check is not a pass unless the workflow contract explicitly marks it non-applicable and the reason is recorded.
4. Review migration forward and rollback behavior against a production-like database snapshot. Never run destructive rollback against production merely to test it.
5. Confirm API/client compatibility, tenant authorization and secret redaction.
6. Verify backup completion and a recent successful restore drill before a schema or data migration.
7. Obtain owner-controlled approval for production endpoints, credentials, signing identities and any paid resources.

## 3. Laravel deployment sequence

1. Provision the owner-selected PHP runtime, database, HTTPS ingress and secret manager. Do not invent an endpoint or put placeholder URLs into CI.
2. Configure `APP_ENV=production`, `APP_DEBUG=false`, `APP_KEY`, database credentials, trusted proxy/host settings, allowed origins, Google server OAuth credentials and VAPID private key through the secret manager.
3. Restrict secrets to the backend. Never put database credentials, `APP_KEY`, OAuth client secrets or VAPID private keys into Flutter build variables, repository files, logs or downloadable artifacts.
4. Take and identify a pre-migration database backup. Record its checksum/location and retention expiry.
5. Deploy the exact backend artifact/SHA. Run reviewed migrations once using the deployment release process; record migration batch and output.
6. Start/verify queue workers and scheduler using the selected host's process manager. Confirm restart behavior, retry policy, dead-letter visibility and duplicate-delivery protection.
7. Verify health/readiness endpoints, database connectivity, storage permissions, queue connectivity and outbound provider connectivity.
8. Run authenticated smoke tests with separate ordinary-user and organization-admin accounts. Confirm tenant isolation and role denial.
9. If any gate fails, stop rollout, preserve logs with sensitive values redacted, and execute the documented rollback/forward-fix decision. Do not blindly roll back a migration that has accepted writes.

## 4. Flutter Web / Pages

1. For organization/shared-backend mode, require a real HTTPS `ORGANIZATION_API_BASE_URL` that points to the deployed Laravel service. A placeholder must never be used to open the workflow guard. Personal/local-only mode may publish only when the variable is empty and the app explicitly disables organization/shared-server features.
2. Configure the public `WEB_PUSH_VAPID_PUBLIC_KEY` and Google OAuth web/server client identifiers to match the backend project.
3. Verify OAuth authorized origins and redirect URIs against the final public URL.
4. Build from the recorded frontend SHA and publish only after exact-SHA checks pass.
5. Verify the published URL serves the expected version/SHA, service worker updates correctly, cache invalidation works, and install/update flows complete in a clean browser profile.
6. Exercise sign-in, roster import/review/save/reload, Calendar sync preview/commit, API error display and request correlation, notification permission/subscription and offline fallback.
7. Record the public URL, deployed frontend SHA, publication mode, browser/version, timestamp, test account class and result. Require HTTP smoke tests for both `/` and `/deployment.json` with an exact SHA match. A successful build without a published URL and deployment-SHA read-back is NOT DEPLOYED. A local-only publication is not a shared-backend production release.

## 5. Native platform distribution

- **Windows/Linux:** verify runtime prerequisites, package layout, install/upgrade/uninstall, writable data locations, backup preservation and supported authentication.
- **Android:** require release signing, package/version identity, checksum, clean-device installation, permission behavior and account sign-in.
- **iOS:** require Apple signing certificate, provisioning/distribution profile, bundle ID and real-device installation. An unsigned IPA is build evidence only.
- **macOS:** require a successful Xcode build on the exact SHA, signing/notarization decision, Gatekeeper behavior and clean-machine installation.
- For every artifact, retain provenance and checksum. Never label a debug or unsigned build as a public production release.

## 6. Live integration acceptance

### Google identity and Calendar/Drive
- Test first sign-in, returning sign-in, revoked consent, expired credentials, account switching and ordinary non-owner accounts.
- Verify least-privilege scopes and redirect URI configuration.
- Test incremental Calendar sync, expired sync token/full-resync recovery, time zones, duplicate retries, ETag conflicts, deleted events and ambiguous provider outcomes.
- Confirm given/received/canceled/user overrides survive resync.
- Confirm event synchronization and event verification do not by themselves mark a shift obligation fulfilled.

### Web Push
- Provision public/private VAPID values as a matched pair; private key stays server-side.
- Verify subscription create/update/delete, expired subscription handling, real browser/device delivery, deduplication, retry and dead-letter behavior.
- Confirm no notification is sent to a revoked or cross-tenant recipient.

### AI provider (optional)
- Verify explicit consent, authenticated server-side provider access, tenant isolation, retention controls, bounded context and prompt-injection defenses.
- Confirm deterministic roster workflows still work with provider access disabled or unavailable.

## 7. Backup, restore and rollback drill

1. Define database, uploaded-file, configuration and user-generated-data backup scope separately.
2. Record encryption, key custody, retention, off-site location, RPO and RTO.
3. Restore into an isolated environment using the documented procedure.
4. Verify schema/migration state, record counts, ownership/tenant boundaries, file hashes and application read paths.
5. Test interrupted restore and rollback without modifying the active production dataset.
6. Record evidence, operator, elapsed time, gaps and corrective actions.
7. Do not call Documentation Library backup a full application disaster-recovery solution.

## 8. Post-deployment acceptance

- Verify frontend and backend deployed SHAs, health/readiness and migration state.
- Run user journeys for roster import/review/save/restore, shift give/receive/exchange, shift-pay calculation/statement, organization authorization, Calendar sync and notifications where enabled.
- Inspect logs/metrics for error spikes, latency, queue backlog, provider throttling and authentication failures.
- Verify Request ID propagation from client through Laravel, queue and provider calls; ensure logs redact tokens, private roster data and provider secrets.
- Verify backup schedule, worker/scheduler restart and alert routing.
- Publish a release record with evidence and explicit limitations. If a live integration or platform was not tested, mark it NOT VERIFIED.

## 9. Rollback and incident handling

- Stop rollout and disable only the failing optional integration where safe; preserve local deterministic roster access.
- Prefer a forward fix for migrations that have accepted writes. Restore a backup only under the approved recovery procedure.
- Rotate compromised credentials through the secret manager and revoke affected OAuth/VAPID credentials where applicable.
- Record incident timeline, affected SHAs, data-integrity assessment, user impact, recovery action and follow-up tests.
- Re-run the full affected acceptance set on the recovery SHA before declaring recovery complete.

## 10. Current repository-specific blockers

The following are owner-controlled prerequisites, not values engineers may fabricate:

- HTTPS production Laravel API origin and hosting/database target.
- Production database credentials, Laravel `APP_KEY`, secret-manager ownership and deployment authorization.
- Google OAuth client configuration, authorized origins/redirect URIs and live test accounts.
- VAPID key pair and a real browser/device delivery target.
- Apple signing/provisioning, Android release signing and macOS signing/notarization decisions.
- Production backup destination, retention policy, monitoring destination and incident owner.

Until these are supplied and live acceptance is recorded, Laravel backend deployment, organization/shared mode and signed public distribution remain **BLOCKED / NOT VERIFIED**. The verified local-only Pages publication above does not change that status.

# Flutter ↔ Laravel Backend Integration Matrix

> Audit baseline: main at `0548457b675ad8d0bb77bc10b05981b2cd1df017` (2026-12-22; PR #492 merged, followed by DISKPATH manifest refresh).
> This matrix separates source-level wiring, automated test evidence, and owner-controlled production acceptance. A repository class or passing CI is not proof that a deployed backend is configured or that a real provider operation succeeded.

## Status definitions

- **Wired** — Flutter production composition has a backend adapter/client and Laravel exposes the corresponding API.
- **Conditional** — the adapter is selected only when the configured API origin and/or authenticated account is available; local fallback remains.
- **Local by design** — the feature intentionally remains on-device and must not upload data implicitly.
- **Partial** — only a subset of the user journey is backed by Laravel, or a client is not connected to every action.
- **External acceptance blocked** — requires owner-controlled deployment, secrets, provider, real account/device, or production database evidence.

## Feature matrix

| Feature / domain | Flutter integration evidence | Laravel/API evidence | Current integration status | Remaining work / acceptance |
|---|---|---|---|---|
| Google identity / account | Authenticated clients obtain the current Google ID token from the account session; AppDependencies uses the same account identity for protected repositories. | google.account middleware protects the v1 API group; /me resolves the verified account. | Wired in code; conditional on API origin and valid token. | Verify production OAuth audiences, owner and ordinary non-owner accounts, account switch/sign-out, token expiry/revocation, and live HTTPS deployment. |
| Schedule | backend_schedule_repository.dart; selected by app_dependencies.dart when ORGANIZATION_API_BASE_URL is non-empty. | /schedules/{scheduleId} GET/PUT/DELETE; import journal endpoints. | Conditional; local repository fallback exists. | Verify deployed persistence, multi-device read-back, MySQL concurrency/CAS, offline recovery, tombstones, and Give/Receive/Cancel overrides across reload/resync. |
| Employee directory | Backend personal and organization employee repositories are present in AppDependencies; organization scope is composed separately. | Organization membership and employee-related endpoints protected by Google identity and membership/role checks. | Conditional; local fallback and organization-specific scope. | Verify account/tenant isolation, membership revocation races, department authorization, account switching and real multi-user acceptance. |
| Shift templates | BackendShiftTemplateRepository is selected from AppDependencies when the organization API origin is configured. | Versioned configuration/document API supports personal and organization configuration resources. | Conditional. | Verify migration preview/approval, 409 conflict handling, offline restart, rollback and cross-device revision continuity. |
| Roster template catalog | BackendRosterTemplateCatalogRepository is created for authenticated workflow; local catalog is retained as fallback. | Configuration document API supports personal and organization documents. | Conditional; personal/organization scope only. | Clinic/unit/department scopes remain blocked until #425 route-level tenant authorization and membership policy acceptance. Preserve confirmed user templates; source data may suggest but never silently replace them. |
| Configuration documents / settings | ConfigurationDocumentApiClient and sync metadata store are composed in AppDependencies; local settings remain for legacy/device-only values. | Personal and organization configuration GET/PUT/revisions endpoints. | Partial/conditional. | Inventory each setting by ownership and sensitivity; migrate only explicitly supported records; exclude OAuth secrets; prove CAS, conflict UI, audit history and no destructive migration side effects. |
| Grid roster import (local Excel/PDF/image/text) | createGridRosterImportWorkflow() sets localOnly: true; local Schedule and local Journal are used. | No implicit upload is performed for this path. | Local by design. | Add a separate explicit-consent flow for authenticated cloud persistence. Show destination/account, data preview and exact records before upload; retain local-only as default; do not upload original source bytes unless separately authorized. |
| Grid roster import (authenticated Google Sheets) | createAuthenticatedGridRosterImportWorkflow() uses remote journal, roster analysis client and authenticated template catalog. | Roster analysis workbook/image endpoints and import-journal APIs are protected by Google identity. | Partial/conditional. | Verify consent, source ownership, large-file limits, cancellation, account changes, remote write/read-back, and end-to-end Schedule + Journal recovery on deployed API. |
| Shift transactions (give/receive/exchange/cancel) | ShiftTransactionApiClient is passed into ShiftExchangePage as historyApiClient; Calendar sync and verify callbacks also use it. | /shift-transactions lifecycle, confirm/reject/approve/cancel/fulfill and calendar-sync endpoints. | Wired in UI composition; conditional on API origin and account. | Verify every action's authorization, idempotency, revocation races, offline retry, recipient evidence and real two-account workflows. Confirm no action silently falls back to local-only transaction history. |
| Calendar synchronization | BackendCalendarSyncCoordinationGateway is composed in the calendar engine; provider adapter performs Google Calendar operations and uses durable server coordination. | /calendar-sync/runs, leases and operation journal endpoints. | Wired in code; provider and backend acceptance separate. | Real Google OAuth and Calendar insert/update/delete/read-back, non-owner account, multi-account/device, ETag conflicts and deployed ledger recovery remain external acceptance. |
| Shift Pay / compensation | ShiftPayBackendConfiguration resolves SHIFT_PAY_API_BASE_URL with organization API fallback; _shiftPayApiClient is passed into settings UI. | Personal profile, employment profiles, estimates, calculations/snapshots/corrections, organization rules, work confirmations and monthly statements. | Conditional; separate base URL may be supplied. | Verify every pay UI operation against API, personal/org ownership, immutable snapshots, correction history, approved evidence, transferred-shift recipient evidence and deployed DB concurrency. |
| Organization administration | HttpOrganizationAdminGateway and membership APIs are composed in Flutter; organization admin page receives API origin and ID token. | Organization, membership, department, join-request, policy and membership-audit routes. | Wired/conditional. | Verify each role/route, tenant IDOR, membership revocation races and production database transaction isolation. |
| Documentation Library | DocumentationApiClient is constructed in AppShell and passed to DocumentationLibraryPage. | Document/folder/revision/activity and backup/restore endpoints. | Wired/conditional. | Verify user/organization authorization, backup integrity, cross-record references, restore preview/CAS and deployed object/storage behavior. |
| Notifications / Web Push | WebPushSubscriptionClient is constructed in AppShell; preference/subscription APIs are available. | Notification preference/delivery and push-subscription routes. | Partial/conditional. | Verify VAPID configuration, worker/scheduler health, actual browser/device receipt, unsubscribe/revocation and delivery retry. API history is not proof of a displayed notification. |
| Roster analysis / AI | RosterAnalysisApiClient is supplied only to authenticated Grid workflow. | /roster-analysis/workbooks and /roster-analysis/images are protected endpoints. | Conditional; not part of local-only file workflow. | Verify production analyzer URL/token, request bounds, data retention, prompt-injection isolation, cancellation and semantic equivalence against human-reviewed source evidence. |
| Reports / PDF exports | Monthly report and shift-pay export services are local Flutter services. | No corresponding backend export path is established by this audit. | Local. | Decide whether server-side export is a product requirement; do not move exports server-side without explicit privacy and data-ownership requirements. |
| Database / persistence | Flutter backend adapters require a configured API origin; local SharedPreferences repositories remain fallback for several domains. | Laravel migrations and CI cover SQLite and MySQL 8.4 compatibility. | Automated database compatibility exists; production DB is not verified. | Owner must provide production DB engine/version, TLS/network, credentials/secret manager, migration/rollback evidence, backups, monitoring and concurrency acceptance. |
| Operational readiness | No full client-side readiness dashboard is established by this audit. | `/health` and `/ready` expose database readiness plus non-secret configuration-presence capabilities for Google identity, analyzer, Web Push and queue (PR #492 merged). | Backend endpoint and deployment verification are wired; no client dashboard or live-provider readiness proof. | Configuration presence does not prove provider reachability, worker liveness, push delivery or production deployment health. Verify post-merge workflows and owner-controlled deployment separately. |

## Cross-cutting integration requirements

1. **One canonical API origin per deployment.** Configure ORGANIZATION_API_BASE_URL for the Laravel API. Configure SHIFT_PAY_API_BASE_URL only when Shift Pay is intentionally hosted separately. Never silently route a protected operation to a different tenant or account.
2. **Authentication and ownership.** Obtain the current account token at request time. On sign-out/account switch, cancel or fence in-flight writes and clear account-scoped caches. Every tenant-scoped API must re-check current membership and role at the mutation boundary.
3. **CAS and idempotency.** Use server revisions/ETags and idempotency keys where defined. A timeout or ambiguous response must trigger read-back/reconciliation, not a blind duplicate write.
4. **Explicit user consent.** Local file imports remain local. Cloud persistence must be a separate, visible user action with account/destination preview and a confirm step.
5. **No silent configuration overwrite.** Confirmed templates, shift names, dates, times, pay rules and user overrides remain authoritative. New source evidence can be proposed for review only.
6. **Observability without secrets.** Request IDs and non-secret capability states may be returned. Never return OAuth client IDs, analyzer tokens, VAPID private keys, database credentials or raw source data in health responses.
7. **Evidence levels.** Record source wiring, unit/feature tests, CI, deployed API tests, real provider/device tests and production acceptance as separate evidence.

## Dependency-ordered next work

1. Verify PR #492 merge commit `d00cffcbe76ba9af9703c33c744fe5fb636676d1` on main and complete its post-merge push workflows; its five exact-head PR workflows all succeeded before merge.
2. Complete #425 route-by-route tenant IDOR, membership/role revocation and concurrent mutation acceptance. Existing feature tests cover substantial paths; add only missing cross-resource and race regressions. Do not enable clinic/unit/department catalog scopes before this gate.
3. Complete #422/#460 common workspace snapshot contract, per-record ownership/revision/CAS and restore preview.
4. Add explicit-consent authenticated persistence for local Grid import; preserve guest/local isolation and Journal provenance.
5. Finish #424 Shift Pay and transaction evidence acceptance; then live Calendar and Web Push provider acceptance.
6. Close #417–#420 source-derived import acceptance and #457 account-transition/repeat-import E2E.
7. Complete #426/#427 operational, AI, notification, accessibility, release and deployment acceptance.

## External blockers (not satisfiable by repository code alone)

- Owner-controlled HTTPS Laravel API origin and deployed commit SHA.
- Production database engine/version, credentials, migrations, backups, monitoring and rollback access.
- Google OAuth consent screen/client audiences and ordinary non-owner test accounts.
- Roster analyzer service URL/token and operational monitoring.
- VAPID public/private keys, subject, queue worker/scheduler and a real registered browser/device.
- Permissioned/de-identified original roster files and real installed-app acceptance.
- Signed release artifacts and clean-device installation/update/rollback evidence.


## Verified readiness merge — 2026-12-22

- PR #492 merged successfully as `d00cffcbe76ba9af9703c33c744fe5fb636676d1` after all five exact-head workflows succeeded: Dependency Security, Laravel Backend CI, Auto Detect CI, Cross-platform Runtime and Xcode retry helper. No unresolved review threads were reported.
- The merge commit triggered five post-merge push workflows. DISKPATH Maintainer Refresh, Laravel Backend CI and Dependency Security completed successfully. Cross-platform Runtime and Auto Detect CI were still in progress at the latest poll; treat them as pending until terminal results are read. The subsequent main HEAD is `0548457b675ad8d0bb77bc10b05981b2cd1df017` after the DISKPATH manifest refresh.
- The new `/api/v1/ready` capability map reports configuration presence only. It is not evidence of analyzer reachability, live Google OAuth, a running queue worker, push receipt or production readiness.
- Current remaining API/security acceptance is tracked by #425; do not treat PR #492 as completion of Flutter-to-Laravel feature integration.

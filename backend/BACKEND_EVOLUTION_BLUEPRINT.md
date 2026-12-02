# Backend Evolution Blueprint

**Status:** Draft for review  
**Baseline branch:** `main`  
**Baseline commit:** `2d2926ee1d286e6d01be3fd01366c838694d6359` (2 December 2026)  
**Scope:** Evolve the existing Laravel backend without replacing or losing existing application data.

## 1. Executive decision

The project already contains a Laravel API under `backend/`. This work is an incremental backend evolution, not a greenfield replacement and not a database reset.

The existing API remains the compatibility baseline. New capabilities must be added behind explicit contracts, additive schema changes, and tests. Existing Flutter behavior, Google Calendar integration, local roster persistence, organization membership, and shift-transaction history must continue to work.

## 2. Verified repository baseline

The inspected `main` tree contains:

- Laravel backend under `backend/`, with PHP requirement `^8.4.1` and Laravel `^13.8`.
- API routes and documentation under `backend/routes/api.php`, `backend/API_DOCUMENTATION.md`, and `backend/README.md`.
- Google ID-token verification and account resolution middleware.
- Organization, membership, join-request, and shift-policy endpoints.
- Shift transaction creation and lifecycle service with idempotency, request hashing, row locking, versioning, participants, transfers, and event history.
- Organization membership audit-event migration.
- Web Push subscription storage, notification outbox, delivery records, retry/dead-letter worker, and a scheduled `notifications:deliver` command.
- Schedule persistence and import journals, durable Calendar Sync Coordination, Shift Pay profiles/employment profiles/calculations/statements/corrections, work confirmations, and the documentation library/backup APIs.
- Request correlation middleware and bounded client diagnostics.
- Laravel feature tests covering these API modules, including database-specific behavior.
- A dedicated Laravel CI workflow using PHP 8.4, SQLite in-memory and MySQL 8.4 databases, Composer validation/audit, Pint, migration validation, and the full Laravel test suite. Both database jobs passed on this baseline commit.

The repository also has a Flutter client with existing local repositories and Google integrations. The backend must not silently take ownership of local data or external Google writes.

## 3. Non-negotiable data and compatibility guarantees

1. Never run `migrate:fresh`, `db:wipe`, destructive seeding, or production reset commands.
2. Never drop, truncate, rename, or repurpose an existing production table or column as part of routine rollout.
3. Existing `/api/v1` request and response contracts remain supported unless a separately reviewed deprecation plan is approved.
4. Existing user, organization, membership, join-request, shift-transaction, participant, transfer, event, audit, and push-subscription records must be preserved.
5. New migrations are additive by default. Any exceptional data transformation requires a backup, a dry-run report, reconciliation counts, an explicit rollback/forward-repair plan, and approval.
6. No production migration, data backfill, credential rotation, deployment, or external Google write is authorized by this blueprint.
7. No direct commit to `main`; implementation changes go through focused pull requests. No PR is merged without explicit approval.
8. `PASS`, `FAIL`, `SKIPPED`, and `UNKNOWN` remain distinct. Missing or skipped evidence is never a pass.

## 4. Target architecture

Keep Laravel as the server-side API and evolve it through bounded modules. Do not introduce a second backend framework or paid infrastructure without a measured requirement.

Suggested logical boundaries:

- **Identity:** Google token verification, account resolution, explicit account-linking workflow, authenticated principal.
- **Organizations & access:** tenant membership, roles, join requests, policy evaluation, audit history.
- **Roster references:** stable identifiers and metadata needed by server workflows; do not copy complete rosters unless required and approved.
- **Shift transactions:** transaction aggregate, participants, transfers, lifecycle state machine, idempotency, concurrency control, immutable event history.
- **Shift-pay rules:** personal, organization, and hybrid rule-source resolution; explicit precedence and missing-rule states; organization scope enforcement.
- **Calendar coordination:** durable intent and synchronization state only; actual Google Calendar writes remain client-confirmed until a separately reviewed server-side OAuth design exists.
- **Notifications:** subscription management, durable delivery intent, retry/dead-letter handling, and provider adapter. Subscription storage alone is not a delivery system.
- **Diagnostics & operations:** health/readiness, request correlation, bounded client diagnostics, structured redacted logs, metrics and operational audit.

Implementation should use Laravel controllers as thin HTTP adapters, request objects for validation, application services/use cases for orchestration, domain objects/policies for business rules, and infrastructure adapters for persistence/providers. Avoid a large rewrite or speculative abstraction layer.

## 5. API evolution policy

- Preserve `/api/v1` and its established semantics.
- Add endpoints to v1 only when they are strictly backward-compatible.
- Introduce `/api/v2` only when a contract cannot be evolved compatibly; run contract tests against both versions during transition.
- Publish OpenAPI or equivalent machine-readable schemas from the actual route/request/response implementation.
- Standardize error envelopes without changing existing v1 error shapes unexpectedly.
- Keep `X-Request-ID`, HTTPS requirements, exact CORS origin allowlists, and rate limits.
- Never log bearer tokens, OAuth credentials, raw roster contents, or sensitive personal data.

## 6. Data and migration strategy

### 6.1 Inventory before schema changes

Record the actual deployed database engine/version, migration table state, table/column/index/foreign-key inventory, row counts, data volumes, backup/restore process, and retention obligations. Repository migrations and SQLite/MySQL 8.4 CI do not identify the production database engine, prove PostgreSQL compatibility, or establish the schema state of a real production database.

### 6.2 Expand, migrate, contract

1. **Expand:** add nullable columns, new tables, or compatible indexes without changing existing reads/writes.
2. **Backfill:** use resumable, idempotent batches with checkpoints and before/after counts. Never infer missing business data.
3. **Verify:** compare source/target counts, uniqueness, referential integrity, and domain invariants.
4. **Switch:** enable new reads/writes behind a feature flag after verification.
5. **Observe:** monitor errors, latency, queue lag, and reconciliation.
6. **Contract:** remove obsolete schema only in a separately approved future change after all clients and rollback windows are proven safe. No contract step is part of the initial rollout.

For event history, preserve existing rows and IDs. Any future stronger append-only guarantee must be introduced without rewriting historical events and must be tested against the production database engine.

## 7. Reliability and consistency

- Keep idempotency scoped to the authenticated actor and operation. Reuse with a different canonical payload must conflict.
- Keep state transitions atomic and concurrency-safe.
- A transactional notification outbox, per-subscription delivery records, retry/dead-letter handling, and a scheduled delivery command are implemented. Production scheduler operation, provider credentials, delivery telemetry, and restore/replay procedures still require environment-level acceptance.
- Keep workers idempotent; use bounded retries, exponential backoff, dead-letter visibility, and controlled replay.
- Do not report a calendar operation as complete until the provider outcome is reconciled.
- Treat external provider timeouts as ambiguous outcomes; reconcile before retrying writes.
- Add pagination and stable ordering to growing history/audit endpoints.

## 8. Security and tenant isolation

- Verify Google ID tokens server-side; do not trust client-supplied user IDs, roles, employee IDs, or organization IDs.
- Resolve tenant access on every organization-scoped operation.
- Enforce least privilege and explicit account linking; do not merge accounts by email alone.
- Encrypt provider endpoints/secrets at rest where applicable and keep encryption keys outside source control.
- Validate and bound all metadata and diagnostics.
- Add authorization tests for cross-tenant reads/writes, role escalation, inactive memberships, and account conflicts.
- Review retention and deletion semantics before changing foreign-key behavior.

## 9. Phased delivery plan

| Phase | Deliverable | Exit evidence |
|---|---|---|
| 0. Baseline audit | Production configuration/schema inventory, API contract inventory, data classification, backup/restore proof | Signed-off inventory; unknowns explicitly listed |
| 1. Backend foundation | Module boundaries, consistent validation/error handling, API contract tests, health/readiness hardening | Existing v1 tests pass; new contract tests pass |
| 2. Identity & tenancy | Explicit account linking, tenant-scoped authorization matrix, membership audit API integration | Positive and negative authorization tests |
| 3. Shift-pay backend | Persisted personal/organization/hybrid rule profiles and deterministic source resolution | Mode isolation, precedence, missing-rule, tenant-scope tests |
| 4. Transaction reliability | Outbox, replay-safe workers, stronger event integrity and pagination | Concurrency, retry, duplicate delivery, and history tests |
| 5. Calendar coordination | Durable sync intents and reconciliation without implicit external writes | Provider-fake E2E and explicit-confirmation tests |
| 6. Notifications | Complete Web Push sender, encryption, queue, retry and opt-in lifecycle | Browser/provider integration tests and delivery telemetry |
| 7. Controlled rollout | Staging migration rehearsal, backup restore drill, canary, monitoring, rollback rehearsal | Reconciled data and explicit production approval |

Phases may be split into smaller PRs. Do not mark a phase complete based only on documentation or a successful test against one database engine; use the exact engine coverage and operational acceptance required by that phase.

## 10. Immediate implementation sequence

1. Finish the read-only audit of every existing migration, route, controller, service, model, and feature test.
2. Determine the real production database and deployment topology from verified deployment configuration; do not infer it from repository defaults.
3. Publish a route-by-route v1 contract inventory and authorization matrix.
4. Add missing characterization tests before changing existing behavior.
5. Reconcile the existing Shift Pay implementation before selecting any new slice: profile and employment-profile persistence, personal/organization rules, calculations, statements, corrections, and work confirmations are already present in the baseline tree. Trace each feature from Flutter client through API, authorization, persistence, and tests; implement only verified gaps.
6. Keep backend validation on hosted CI runners. Do not couple PHP/database validation to a desktop self-hosted runner unless a specific hardware-dependent test requires it.

## 11. Risks and unresolved facts

- SQLite and MySQL 8.4 migration/full-suite CI evidence is present, but the actual production database engine/version, schema drift, row counts, and backup/restore evidence are not established.
- Deployment host, scheduler invocation, queue-worker needs, provider configuration, monitoring, and secret-management configuration require verification. The repository defines an every-minute Laravel scheduler task for notification delivery, but the target host must actually invoke the Laravel scheduler.
- Notification outbox, Web Push transport, delivery records, retries, and a scheduled command are implemented and tested; production provider setup, scheduler execution, alerting, and real-browser delivery acceptance are not established.
- Membership audit storage, owner/admin API access, pagination, and the Flutter Admin audit view are implemented and covered by Laravel and Flutter tests. Production retention, alerting, and operational review procedures remain environment-level acceptance work.
- The current shift-transaction service and schema need a focused concurrency and authorization review before extending their lifecycle.
- Existing documentation snapshots may lag the current `main` SHA; source and exact-SHA CI evidence take precedence.

## 12. Definition of done

A backend evolution slice is complete only when:

- It preserves all existing data and v1 behavior.
- It adds a focused migration or explicitly documents why no schema change is needed.
- It includes positive, negative, authorization, concurrency, and regression tests appropriate to the change.
- Composer validation, dependency audit, Pint, and the full Laravel test suite pass on the exact PR head.
- API documentation and traceability are updated.
- The PR records changed files, migration safety, deployment prerequisites, evidence, and known unknowns.
- It remains unmerged until explicit approval.

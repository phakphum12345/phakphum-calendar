# Integration protocols and state-machine contracts

- Status: historical source-reconciled protocol snapshot; implementation evidence and target requirements are explicitly separated.
- Source snapshot reviewed: 2026-11-30.
- Code baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Scope: roster import, schedule persistence, shift transactions, shift pay, Google identity/Calendar, Flutter–Laravel API, retries/correlation, and recovery.
- Live status authority: [remaining work index](../REMAINING_WORK_INDEX.md) and [requirement traceability](../governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md). The source baseline below is historical; refresh source and tests before changing observed-status claims.
- Related: [API and integration contracts](../API_AND_INTEGRATION_CONTRACTS.md), [domain rules and lifecycles](../domain/DOMAIN_RULES_AND_LIFECYCLES.md), [roster parser reliability](../ROSTER_PARSER_RELIABILITY_SPEC.md), [Calendar preview and sync](../CALENDAR_PREVIEW_AND_SYNC.md), [shift transaction Calendar E2E](../SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md).

## 1. How to read this contract

This document records interoperability boundaries and required behavior. It does not add endpoints or claim that all target behavior is implemented.

Evidence labels:
- **Observed:** directly present in the inspected source at the code baseline.
- **Target:** required behavior that must be implemented or completed.
- **Acceptance pending:** needs tests or real-provider/device evidence beyond source inspection.

When this document conflicts with routes, controllers, services, migrations or tests, treat code as the current implementation and record a reconciliation issue. Do not silently change an API contract to match a proposal.

## 2. Roster import protocol

### 2.1 Pipeline

The intended import pipeline is:

1. Acquire the original file or a supported delimited document.
2. Identify source format, workbook/sheet identity and stable source fingerprint.
3. Scan the complete source structure, including date headers, merged-cell context and section boundaries where available.
4. Parse every date header before associating employee or shift values.
5. Produce section and assignment candidates with source coordinates and diagnostics.
6. Let the user review include/exclude decisions and unresolved mappings.
7. Convert only accepted candidates to the canonical schedule model.
8. Persist an import journal before applying the canonical schedule write.
9. Write against the revision loaded for review; record accepted fingerprint and outcome.
10. Recover an interrupted committed journal through an explicit read-only assessment before any recovery write.

**Observed:** `GridRosterImportWorkflow` separates workbook scanning, review, canonical conversion, journal commit and canonical repository save. XLSX is required to use the workbook reader so merged-cell and cell-style provenance is not lost through a row-only snapshot. Delimited documents use a fingerprinted scan path. Import provenance is a separate versioned evidence model and is not embedded in Schedule schema v1.

**Target invariants:**
- Preserve original workbook/sheet/row/column/cell references and raw source evidence for the lifetime required by the import audit policy.
- A blank date column remains a source position; never invent a date or shift adjacent cell values.
- Duplicate, missing, malformed, out-of-order or ambiguous date headers are diagnosed at their source coordinates.
- Resolve all date columns before assigning workers or shifts.
- Isolate a malformed section when boundaries are reliable. A malformed X-OPD section must not disable unrelated valid sections such as PORTABLE.
- Require explicit review for unresolved or ambiguous mappings; do not silently coerce them.
- Re-import must preserve approved overrides and transaction state according to the precedence policy.

**Acceptance pending:** original X-OPD workbook (not a Markdown transcription), multiple departments, six-month-plus workbooks, merged/blank/formula-empty cells, partial section failure, interrupted journal recovery and override-preserving re-import.

## 3. Canonical schedule persistence and revision protocol

### 3.1 Observed API

Authenticated v1 route family:
- `GET /api/v1/schedules/{scheduleId}`
- `PUT /api/v1/schedules/{scheduleId}`
- `DELETE /api/v1/schedules/{scheduleId}`
- import-journal discovery and per-schedule journal routes.

The current payload envelope is:
- `format: "shift-tools.canonical-schedule"`
- `version: 1`
- `schedule: { id, name, departments?, employees?, shiftTypes?, months? }`

A write requires `expected_revision`. The backend scopes records to the authenticated owner and returns explicit `live`, `deleted` or `absent` state. The canonical record is not proof of lossless source workbook retention.

### 3.2 Required write algorithm

1. Read the current record and revision (including the explicit absent-revision token for a new schedule).
2. Build a candidate without mutating the current record.
3. Validate schema version, schedule identity, domain invariants and authorization.
4. Submit the candidate with the exact `expected_revision` observed during review.
5. On success, persist the returned revision/fingerprint and update local state.
6. On conflict, retain the candidate and current local data; fetch the latest record and present a three-way comparison.
7. Never retry a stale write by replacing its expected revision with the latest value without user review.

The expected revision is a concurrency precondition, not an idempotency key. A schedule fingerprint identifies content; it does not establish actor intent or authorization.

**Acceptance pending:** cross-device conflict UX, offline queue semantics, restore/ownership transfer, schema migration and crash recovery across local and remote stores.

## 4. Shift transaction protocol

### 4.1 Observed API surface

The v1 authenticated route family exposes transaction listing/creation/read and explicit actions for confirm, reject, approve, approver rejection, cancel, sync start, sync completion and Calendar-event verification. Creation accepts:
- mode: `personal` or `organization`;
- type: `give_up`, `exchange`, `exchange_and_return`;
- exactly two participants with requester/recipient roles;
- one or two transfer legs;
- an `Idempotency-Key` header (1–128 characters).

The service binds requester identity to the authenticated actor. Personal recipients must resolve to a registered account with verified identity. Organization participants must be active members and their employee identities must match membership records. Organization approval defaults to required when no workflow policy exists.

### 4.2 State dimensions must remain separate

Do not collapse these into one status:
- transaction decision/status;
- each participant's confirmation;
- organization approval;
- Calendar synchronization progress;
- per-transfer Calendar event verification;
- actual-work fulfillment.

A successful Calendar API write is not equivalent to participant confirmation, organization approval or fulfillment. A transaction must not be marked fulfilled merely because an event ID was submitted.

### 4.3 Source-reconciled state transition contract

The exact observed transition and authorization matrix is maintained in [Shift transaction lifecycle and transition matrix](../domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md). It was extracted from `ShiftTransactionService`, the API controller, transaction migrations, Calendar event verifier and feature tests at the code baseline stated in that document.

The observed decision statuses are `pending_response`, `partially_accepted`, `pending_approval`, `approved`, `rejected`, `cancelled` and `completed`. The independent sync statuses are `not_started`, `pending`, `synced` and `failed`. Participant confirmations, per-transfer verification and per-transfer fulfillment remain separate evidence.

Key observed boundaries:
- Personal requests become approved after both participants confirm; organization requests may require a separate owner/admin approval, defaulting to required when no workflow policy exists.
- Participant rejection is limited to the response phase. Cancellation is requester-only and blocked while Calendar sync is pending or synced.
- Sync requires approved status and explicit preview confirmation. Completion must map every transfer exactly once.
- Google event verification is an independent provider-backed operation; fulfillment requires a verified event, the receiving employee and the scheduled shift end to have passed.
- Multi-leg exchanges complete only after every transfer leg is fulfilled.

**Acceptance pending:** exhaustive transition/authorization tests, concurrent duplicate and stale-version races, live two-account Google verification, provider failure recovery, and schedule-change/re-import evidence. The source matrix records current implementation, not complete production acceptance.

## 5. Shift-pay calculation protocol

### 5.1 Observed request contract

The v1 calculation endpoint accepts a date, employment type, shift type, hours and optional department/location/work point/purpose, approved work-confirmation ID, selected source, date overrides and weekly days off. It requires an `Idempotency-Key` of 1–128 characters.

The controller reads the user's configured shift-pay mode and organization scope. Organization-backed calculation requires active membership. When bound to an organization work confirmation, the confirmation must be approved and independently reviewed; date, shift type and location must match. The controller also checks the linked canonical schedule generation and fingerprint.

### 5.2 Deterministic calculation contract
The current employment relationship/term fields, compensation basis and payment frequency, rule classification, Personal/Organization/Hybrid source precedence, specificity/conflict behavior, amount treatment, snapshot binding and known three-option contractor taxonomy gap are detailed in [Work-day classification and shift-pay rules](../SHIFT_PAY_RULES.md). Do not equate the source mode with employment type or compensation basis.


A calculation result must be reproducible from:
- normalized work date and timezone context;
- employment profile and version;
- shift type and hours;
- classification/day category and applicable specificity dimensions;
- selected rule source and exact rule/version;
- source precedence policy;
- rounding policy and engine version;
- work-confirmation/schedule identity when applicable.

Resolve exactly one applicable rule source. Hybrid is a source-selection policy, not permission to add personal and organization amounts together. If the configured precedence requires a user choice, stop and request it. Missing rules are unconfigured, not zero/unpaid.

Persist an immutable calculation snapshot with the resolved inputs, selected rule/source, result, version identifiers and idempotency identity. Correct issued statements through linked correction records; do not rewrite historical evidence.

**Acceptance pending:** exact backend/Dart decimal parity, rounding and boundary cases, employment/compensation combinations, timezone and holiday cases, duplicate-key replay, period closing and export/print totals.

## 6. Google identity and Calendar protocol

### 6.1 Identity boundary

Google Sign-In establishes an account identity. It does not establish organization membership, role, schedule ownership or permission to mutate data.

Observed application architecture uses a shared Google auth gateway; the compatibility authentication adapter delegates to it and does not create a second sign-in client or request Calendar data scopes during basic sign-in.

Required rules:
- keep client secrets out of Flutter assets and source control;
- do not log raw identity/access/refresh tokens;
- request data scopes only for a user-selected provider operation;
- distinguish sign-in from provider authorization/consent;
- server authorization must independently enforce account ownership and organization membership.

**Acceptance pending:** ordinary-user OAuth client configuration, redirect/platform matrix, consent and revocation, token expiry, denied scopes, account switching and production verification. Never claim Google OAuth is production-ready from a successful local sign-in test alone.

### 6.2 Calendar projection and retry

Observed Flutter sync uses a plan/preview and a resilient executor. The executor can persist local history, coordinate shared runs with a backend lease, record operation keys and payload hashes, retry bounded failures and retain failed operations. Shared coordination requires a stable schedule ID. Google event operations use deterministic managed IDs and private sync metadata; conditional updates/deletes use provider ETags and expected managed identity. The gateway paginates event reads using `nextPageToken` over a bounded `timeMin`/`timeMax` window and applies request timeouts. It currently does not persist or send Calendar `syncToken` values; this is bounded window relisting, not incremental inbound sync. It currently uses an `Asia/Bangkok` wall-time conversion in the engine gateway.

Required protocol:
1. Build a diff from canonical/effective schedule and managed provider events.
2. Show additions, updates, deletions and conflicts before writes.
3. Require explicit confirmation of the preview.
4. Acquire a coordination lease for shared runs; reject competing active runs.
5. Persist each operation identity and payload hash before provider mutation.
6. Use stable managed event identity; after an ambiguous insert timeout, read by deterministic event ID and verify the sync identity before deciding whether to retry.
7. Use ETag/managed-identity preconditions for update/delete; on mismatch, stop and refresh preview.
8. Record each operation result and retry only bounded, classified failures.
9. Release/expire the lease and retain history for resume/reconciliation.
10. Preserve unmanaged events and user overrides; never delete an event that is not proven to be managed by this application.

Google's official [incremental sync protocol](https://developers.google.com/workspace/calendar/api/guides/sync) requires an initial full sync, persisted `nextSyncToken`, consistent query parameters across paginated incremental requests, and a controlled full resync after HTTP 410 invalidates a sync token. The current `GoogleCalendarSyncGateway` does not implement that cursor: it re-lists the selected time window with `nextPageToken`. Do not describe current behavior as incremental token-based sync. If sync tokens are added, persist the token only after the complete page sequence and local commit; on 410, invalidate the cursor and perform a full reconciliation without wiping unrelated history.

**Acceptance pending:** live provider tests for partial failures, 412 ETag conflicts, ambiguous insert, expired lease, competing clients, cancellation, unmanaged events, and token invalidation/full sync.

## 7. Flutter ↔ Laravel API contract
### 7.1 Authentication and authorization evidence

The observed route grouping, Google ID-token verification, account-resolution behavior, organization membership/role guards, owner-scoped Schedule persistence and Shift Pay tenant checks are documented in [API identity, authorization and tenant-isolation matrix](../domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md). The matrix distinguishes implemented checks from OAuth, IDOR, cross-tenant and production-security acceptance that remains pending.


- Flutter presentation calls feature/application use cases, not raw provider SDKs or arbitrary HTTP endpoints.
- Domain interfaces isolate repositories/gateways from provider payloads.
- Laravel routes define transport; request validation/controllers map to domain services; services enforce business rules; migrations define persistence.
- All authenticated v1 routes must be checked for middleware and per-resource authorization; do not assume every route has identical scope.
- Client-supplied user IDs, organization IDs, employee IDs and role strings are claims to validate, never authority.
- Keep date-only roster values distinct from offset-aware instants.
- Additive response fields are preferred where backward compatible. Breaking changes require an explicit API version/migration strategy.
- Update route/API docs, schema docs, Flutter DTOs and both server/client contract tests together.

## 8. Error, idempotency and request correlation
The observed request-ID middleware, transaction-client behavior, unauthenticated diagnostics route, current error-shape differences and target normalized envelope are documented in [API error and request-correlation contract](API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md). The current implementation has useful correlation plumbing but is not yet a unified cross-feature error contract.


### 8.1 Stable error classes

| Class | Typical HTTP outcome | Client action |
|---|---:|---|
| Validation | 422 | Show field diagnostics; do not retry unchanged input |
| Authentication | 401 | Re-authenticate; preserve draft |
| Authorization | 403 | Stop; do not broaden scopes or switch tenant silently |
| Not found | 404 | Respect resource privacy; do not infer existence |
| Conflict/precondition | 409 / 412 | Refresh, compare and request review |
| Rate limit | 429 | Bounded backoff; honor provider/server guidance |
| Transient dependency | 5xx / network | Retry only if operation is safe and bounded |
| Ambiguous external outcome | timeout | Reconcile by stable operation identity before retry |
| Internal/unexpected | 5xx | Show safe correlation reference; keep secrets/payloads out of response |

The table is a target cross-service taxonomy, not a claim that every endpoint currently emits this exact shape. Preserve existing stable error codes while adding normalized mappings.

### 8.2 Idempotency

For every write that may be retried:
- define the key scope (principal, operation and resource);
- bind the key to a canonical request hash;
- replay the original outcome for an identical request where supported;
- reject same-key/different-payload reuse with conflict;
- define retention and cleanup;
- never treat a timeout as proof that the server/provider did not commit.

Observed: shift transaction and shift-pay calculation controllers require 1–128 character Idempotency-Key values. Calendar coordination records per-operation keys and payload hashes. These implementations are not interchangeable; document their distinct replay semantics and test them independently.

### 8.3 Request correlation and logging

**Observed:**
- Laravel API middleware accepts a valid `X-Request-ID` (8–128 characters matching the configured safe character set), generates a UUID when absent/invalid, stores it on the request and returns it in the response header.
- The Flutter Shift Transaction API client generates a fresh 22-character Base64URL request ID for each GET/POST, sends `X-Request-ID`, and preserves the server response ID in typed API exceptions.
- The public client-error diagnostics endpoint returns the request ID in its response body and header, logs only allowlisted metadata plus message length, and excludes message content, tokens and roster/schedule fields.
- Feature tests cover response correlation, per-request uniqueness, client error redaction and prohibited fields.

**Acceptance pending:**
- verify that every Flutter API client uses the same request-ID behavior;
- propagate the ID into application/service logs, queued work and provider reconciliation where required;
- include the same ID in normalized API error body metadata as well as the response header;
- standardize error codes and bounded field details across framework validation, auth, authorization, conflict, rate-limit and provider failures;
- verify redaction across all logging/observability paths.

A request ID is a diagnostic reference only. It is not an authorization token, idempotency key, transaction version or proof that an operation committed. See [API error and request-correlation contract](API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md) for the source-level inventory and target response shape.

## 9. Backup, restore and recovery protocol
The evidence boundary between local Timeline archive, Drive revision reading, reviewed roster restore, monthly original-file copies and canonical Schedule persistence is documented in [Backup, restore and recovery evidence matrix](../domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md). Complete cross-device backup and full application restore remain unimplemented.


A canonical schedule API record, import journal, local file and provider Calendar are distinct recovery assets. None alone proves a complete backup.

Target workflow:
1. Define backup scope and ownership; include schema/version metadata and integrity checksum.
2. Encrypt sensitive backup content at rest and protect transport.
3. Verify the backup before advertising success.
4. Restore into a staging candidate; never overwrite live data during parsing.
5. Resolve identity mappings, duplicates, stale revisions and tenant scope.
6. Preview changes and require explicit confirmation.
7. Commit with revision/CAS checks and an auditable restore record.
8. Verify the restored schedule and linked references; report partial failures honestly.
9. Retain rollback/recovery evidence until acceptance is complete.

**Acceptance pending:** documented backup format, export/import implementation, cross-device restore, key recovery, retention/deletion policy, restore drills and interrupted restore tests.

## 10. Contract acceptance matrix

| Area | Existing evidence at audited baseline | Required next proof | Status |
|---|---|---|---|
| Roster import | Scanner/review/converter/journal/provenance code and tests | Original workbook, mixed sections, six-month, recovery/re-import | Partial |
| Schedule persistence | Owner-scoped v1 API, encrypted payload, revision/fingerprint | Offline conflict UX, restore and migration drills | Partial |
| Shift transactions | Routes, service, migrations and feature tests | Exact transition matrix and live two-party/provider acceptance | Partial |
| Shift pay | Calculation/profile/snapshot/statement foundation and tests | Decimal parity, policy matrix, full statement acceptance | Partial |
| Google identity | Shared auth gateway and adapter tests | Production OAuth/platform/consent acceptance | Partial |
| Calendar sync | Preview, deterministic identity, conditional writes, retry/history/lease | Live provider failure and recovery matrix | Partial |
| API contract | Versioned Laravel routes and Flutter adapters | Unified schema/error/correlation and compatibility tests | Partial |
| Backup/restore | Schedule persistence and import journal foundations | Complete export/restore and recovery drills | Target |

## 11. Change control

Any change to one of these protocols must include:
1. source route/controller/service/model/migration audit;
2. compatibility and data migration impact;
3. authorization, privacy and threat review;
4. deterministic unit and contract tests;
5. failure/retry/idempotency tests;
6. user-facing documentation and recovery behavior;
7. exact-head CI evidence;
8. manual provider/device evidence where required.

A green documentation PR validates the documentation change only. It does not turn any Partial or Target row above into production acceptance.

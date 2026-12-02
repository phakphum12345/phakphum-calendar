# ADR: Organization-Scoped Schedule Sharing and Safe Migration

**Status:** Proposed — implementation must not be treated as enabled  
**Baseline:** `main` `2d2926ee1d286e6d01be3fd01366c838694d6359`  
**Scope:** Separate organization-owned roster records from existing personal Schedule persistence, with safe copy/migration and cross-device revision control.

## 1. Context and verified current behavior

The repository already has two distinct concepts that must not be conflated:

1. **Personal Schedule persistence**
   - Flutter selects `SharedPreferencesScheduleRepository` when `ORGANIZATION_API_BASE_URL` is empty.
   - When the origin is configured, `AppDependencies` selects `BackendScheduleRepository`.
   - Laravel stores these records in `schedule_records`, keyed by `owner_user_id` and `schedule_id`.
   - `ScheduleController` scopes every read/write/delete to the authenticated Google account.
   - `ScheduleApiTest::test_schedule_records_are_isolated_between_authenticated_accounts` verifies that one account cannot read another account's record.
   - The backend implementation provides conditional create/update, revision conflicts, encrypted payload storage and tombstone deletion.

2. **Organization membership and administration**
   - Laravel has organizations, active memberships, owner/admin checks, join requests, workflow policies and membership audit events.
   - `OrganizationController::requireMembership` requires an active membership.
   - `OrganizationController::requireManager` currently means role `owner` or `admin`; it does not grant this permission to the separately assignable `manager` or `incharge` role.
   - Flutter has an organization administration gateway, but the production Schedule repository does not accept an organization scope.

There is currently no organization-owned Schedule table or organization Schedule API. Setting `ORGANIZATION_API_BASE_URL` configures the API origin; it does not turn personal Schedule rows into organization-owned rows and does not migrate SharedPreferences data. The current client composition root switches the repository implementation globally rather than providing simultaneous personal and organization scopes. The recovery features already in the repository are not a complete canonical Schedule backup: Timeline archive protects source-sheet revision snapshots, Drive archive copies monthly source files, Grid recovery restores reviewed imports, and documentation backup covers documentation data. None proves a versioned export/restore of all local canonical Schedule records.

## 2. Non-negotiable invariants

- Preserve the existing `/api/v1/schedules/{scheduleId}` contract and its `owner_user_id` isolation.
- Do not convert, reassign, expose, or delete any existing personal Schedule record as part of organization feature rollout.
- Add organization-owned storage separately and scope every query by the organization identifier from the route plus a verified active membership.
- Never trust a client-supplied user ID, role, employee ID, or organization membership claim.
- Enforce membership and role authorization on every request, including reads, writes, deletes, imports and recovery.
- Keep revision compare-and-write at the database boundary. A read followed by an unconditional write is not a concurrency guarantee.
- Keep existing local SharedPreferences records intact. Local fallback guarantees remain weaker than server-enforced cross-device CAS.
- Do not report a Schedule or Calendar operation as synchronized until the relevant persistence and provider outcomes are independently confirmed.
- No production backfill, copy, cleanup, destructive migration, or external Google Calendar write is authorized by this ADR.

## 3. Recommended data model

Create a new additive table; do not repurpose `schedule_records`.

### 3.1 `organization_schedule_records`

| Column | Purpose |
|---|---|
| `id` | Surrogate primary key |
| `organization_id` | Foreign key to `organizations.id`, indexed |
| `schedule_id` | Canonical Schedule identity within the organization |
| `generation` | Monotonically increasing revision generation |
| `state` | `live` or `deleted` |
| `schedule_payload` | Encrypted canonical Schedule payload; nullable for tombstones |
| `fingerprint` | SHA-256 fingerprint of canonical payload and scope metadata; nullable for tombstones |
| `deleted_from_revision` | Source revision retained for idempotent delete retry |
| timestamps | Created and last updated times |

Required constraints:

- Unique `(organization_id, schedule_id)`.
- Foreign key uses a deletion policy that prevents accidental organization deletion from silently erasing roster history; organization archival/deletion policy must be explicit.
- Index `(organization_id, state)`.
- Use an index name within MySQL's supported identifier length.
- Use encrypted payloads with the existing Laravel encryption boundary and protect `APP_KEY`; never log canonical roster contents.
- The revision token must be bound to the organization and Schedule identity as well as generation and fingerprint, so a token from one organization cannot be replayed in another organization.

### 3.2 Organization import journals

Grid import must not silently use the personal account journal for an organization-owned Schedule. Add organization-scoped journal storage (or a rigorously scoped polymorphic journal contract) with:

- `organization_id`, `schedule_id`, `import_run_id`, lifecycle, base revision, source fingerprint, accepted Schedule fingerprint, encrypted provenance and optional encrypted accepted Schedule.
- Unique `(organization_id, import_run_id, lifecycle)`.
- The same PREPARED → COMMITTED validation rules as the personal journal.
- Discovery and reads scoped to active membership, with writes subject to the same organization Schedule write authorization.
- No automatic replay. Recovery remains a user-reviewed action bound to the exact organization, Schedule, run, base revision and accepted payload.

Prefer a separate table in the first release if it keeps organization and personal authorization boundaries easy to audit. Do not rely on a nullable `owner_user_id` / `organization_id` pair unless database constraints prove that exactly one scope is set for every row.

## 4. API contract

Proposed endpoints:

| Method | Path | Purpose |
|---|---|---|
| GET | `/organizations/{organizationId}/schedules` | List Schedule identifiers and safe metadata for the active organization member |
| GET | `/organizations/{organizationId}/schedules/{scheduleId}` | Read live, deleted or absent state plus scoped revision |
| PUT | `/organizations/{organizationId}/schedules/{scheduleId}` | Conditional create/update using `expected_revision` |
| DELETE | `/organizations/{organizationId}/schedules/{scheduleId}` | Conditional tombstone delete |
| GET | `/organizations/{organizationId}/schedules/{scheduleId}/import-journals` | Read organization-scoped import journal history |
| POST | `/organizations/{organizationId}/schedules/{scheduleId}/import-journals` | Append PREPARED or COMMITTED journal stage |

Every endpoint requires a verified Google ID token. The server must load the membership by both `organization_id` and authenticated `user_id` and require `status = active` before returning any organization data.

### 4.1 Initial least-privilege authorization proposal

The first release should use the existing authorization behavior rather than silently expanding the role model:

| Active membership role | List/read Schedule | Create/update/delete Schedule | Manage members/policies |
|---|---:|---:|---:|
| `owner` | Yes | Yes | Yes |
| `admin` | Yes | Yes | Yes |
| `manager` | Yes | No, until a separate policy is approved | No under current `requireManager` implementation |
| `incharge` | Yes | No, until a separate policy is approved | No under current `requireManager` implementation |
| `staff` | Yes | No | No |
| Inactive / non-member | No | No | No |

This table is a conservative proposal, not a claim that the product has already approved these rights. Before the write API is enabled, the owner must explicitly accept or replace this matrix. Implement it in a dedicated Schedule authorization policy, not by reusing the misleadingly named `requireManager` method without tests.

### 4.2 Revision and concurrency semantics

- The absent-state revision is scoped to the organization and Schedule ID.
- Create compares the exact absent revision and inserts generation 1.
- Update compares exact generation, scoped fingerprint and live state, then increments generation in the same conditional SQL operation.
- Delete compares the exact live revision and writes a tombstone at the next generation.
- Two clients holding the same base revision must produce exactly one successful write and one HTTP 409 conflict.
- An A → B → A payload sequence must not make an old token valid again.
- Same-content saves still advance generation.
- A retry of the same delete may be idempotent only for the original source revision or current tombstone revision; stale tokens cannot resurrect data.
- Never return another organization's current revision, payload, member list or import journal in a conflict response.

## 5. Flutter client architecture

Do not use one global environment switch as the user-data ownership selector.

Introduce an explicit Schedule scope, conceptually:

- `PersonalScheduleScope(accountId)`
- `OrganizationScheduleScope(organizationId)`

Resolve the repository from the selected scope:

- Personal scope: existing local or owner-scoped backend repository, preserving current semantics.
- Organization scope: a new organization Schedule repository that calls the organization endpoints with the selected organization ID and the signed-in Google ID token.

The active scope must be explicit in navigation and visible to the user. Personal and organization Schedule records with the same `schedule_id` must remain distinct. No fallback from a failed organization request to personal data is allowed; doing so could make a failed shared read look like a valid local roster.

The app must load organization memberships before enabling organization scope. Membership revocation or account change clears the active organization context and blocks further access. A cached Schedule must not remain writable after membership is inactive.

The Grid import workflow needs an organization-aware journal gateway. The generation preview/approval path, Schedule editor, AppController compatibility writers, reports, and Calendar coordination must receive the selected Schedule scope explicitly. Do not patch only the main screen while leaving legacy or import writers able to write to a different scope.

## 6. Safe personal-to-organization copy

This is a **copy/share** workflow, not ownership reassignment.

- It is explicit and user-initiated. Never run it automatically because an API origin was configured or because a user selected Organization edition.
- Show the source account and Schedule identity, the destination organization, and the destination's current state before writing.
- Create a versioned canonical Schedule export artifact for the exact source snapshot, including schema version, Schedule identity, source revision, SHA-256 fingerprint and export timestamp. Decode/read it back and verify the fingerprint before upload. Existing Timeline/Drive/Grid/documentation recovery features are not substitutes for this artifact.
- Authenticate as the source account and require active destination organization membership plus the approved write role.
- If the destination Schedule is absent, conditionally create it using the exact absent revision.
- If the destination exists, do not overwrite, merge or rebase automatically. Show a conflict and require a separate reviewed resolution flow.
- Read the destination back and compare the canonical Schedule fingerprint and identity.
- Record an auditable copy result (source account, source Schedule ID/revision/fingerprint, destination organization/Schedule ID/revision/fingerprint, actor, outcome, timestamp and request ID). Do not store secrets or unnecessary roster copies in the audit event.
- Keep the original SharedPreferences record and personal backend record untouched. There must be no "move" or source cleanup action in the first release.
- Support safe retry after interruption by using a stable copy operation ID and idempotent destination semantics.
- A failed or ambiguous upload must never be interpreted as a successful migration.

## 7. Delivery phases

| Phase | Deliverable | Exit evidence |
|---|---|---|
| A. Contract and security | Accept ownership model, authorization matrix, route names, data retention and conflict behavior | Reviewed contract and authorization tests |
| B. Laravel persistence | Add organization Schedule + journal schema and controllers/services | SQLite + MySQL 8.4 migration/full-suite pass; tenant-isolation, role, revision, tombstone and independent-client concurrency tests |
| C. Flutter scope | Add explicit Personal/Organization selection and scoped repository composition | UI, controller, editor, import and report tests prove no cross-scope fallback |
| D. Safe copy/share | Add explicit copy workflow and audit evidence | Backup, idempotency, conflict, retry, read-back and no-source-delete tests |
| E. Operational acceptance | Test selected production database, backups, restore, monitoring and membership revocation | Exact backend/client SHAs, restore drill and authenticated multi-device acceptance |

Every phase is a separate reviewable PR. No phase is complete solely because the preceding phase's documentation was merged.

## 8. Required acceptance tests

### Tenant and identity isolation
- User A in Organization A cannot read, list, mutate, delete or discover import journals in Organization B.
- A user with no membership receives 403 (or a deliberately documented non-disclosing 404) for every route.
- Inactive membership is denied immediately, including requests after a previously valid read.
- A client cannot substitute a user ID or role in a payload to gain access.
- The same Schedule ID can exist independently in two organizations and for a personal account without collision or data leakage.

### Authorization
- Test every role for read and write.
- Only the accepted write roles can create, update and tombstone.
- A manager/incharge role cannot gain write access merely because its label sounds privileged.
- Owner protection and membership revocation remain intact.

### Reliability
- Exactly one of two independent writers using the same revision succeeds.
- Stale revision never overwrites a current record.
- ABA and same-content generation cases are covered.
- Tombstone deletion and idempotent retries are covered.
- MySQL 8.4 tests exercise real database concurrency; SQLite tests remain useful but do not substitute for MySQL contention tests.

### Personal data preservation and copy
- Configuring the backend URL does not delete or copy local schedules.
- Existing personal endpoint behavior and isolation tests remain unchanged.
- Copying a personal Schedule creates a separate organization record.
- Destination conflict, interrupted request, retry, read-back mismatch and backup failure are covered.
- No failure path deletes or mutates the source.

### Client scope
- Switching Personal ↔ Organization changes only the selected repository/scope, not the underlying records.
- An organization API failure never falls back to a personal Schedule.
- Sign-out, account change, membership removal and organization switch invalidate stale editing sessions.
- Editor, AppController, generation approval, imports, reports and recovery all use the same explicit scope.

## 9. Current release boundary

Until these phases pass:

- The existing Laravel Schedule API remains personal/account-scoped.
- Organization memberships and shift workflow endpoints do not imply shared roster persistence.
- The current web publication remains local-only until an HTTPS backend is configured, but configuring that origin alone must not be treated as safe migration of existing users.
- Personal SharedPreferences data and personal backend data remain authoritative in their own scopes.
- No production organization-wide Schedule feature, automatic migration or multi-device shared roster claim is authorized by this ADR.

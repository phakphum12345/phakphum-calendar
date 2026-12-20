# Domain rules and lifecycle contract

> **Current source cross-check addendum — 2026-12-20:** the original body below records a 2026-11-30 evidence snapshot. The source cross-check in this addendum was performed against `main@885a750755c52f284d15427a8ace277149c0dc5e`; it supplements, but does not silently refresh, older per-section implementation claims.

## Current shift-rule and data-model evidence

- `BUSINESS_RULES.md` explicitly labels category/time/color tables as profile-specific observations, not universal defaults.
- `assets/data/shift_code_registry.json` declares `status: curated-seed-not-universal`; its normalization policy prohibits deriving a canonical meaning from a code alone.
- `ShiftCodeRegistryEntry.timeExample` is descriptive evidence only; the code comments prohibit using it to create shift start/end times.
- Registry lookup returns `unknown`, `ambiguous`, `confirmationRequired` or `resolved`; contextual or locally-confirmed entries require review.
- `test/features/shift_parser/shift_code_registry_test.dart` covers valid source references, ambiguous `L`, source-scoped narrowing that still requires confirmation, case/Thai-code behavior and malformed source references.
- `lib/domain/entities/ShiftAssignment` contains employee, shift, remark and location; `ShiftType` contains code/name/color/start/end/working hours. Neither alone represents all proposed source provenance, transaction, pay or synchronization fields.
- `DATA_MODEL.md` is a legacy ShiftRecord sketch, not a competing canonical schedule table. The canonical Schedule aggregate and its versioned persistence envelope, transaction lifecycle and shift-pay snapshots are separate contracts.

**Status boundary:** these source/test findings establish a non-universal, confirmation-aware design foundation. They do not prove every source workbook, organization mapping, color/time rule, schedule persistence path or installed-app journey is accepted. User-confirmed local configuration remains authoritative and must not be overwritten by registry suggestions.


- Status: canonical domain-rule contract with a historical source-evidence snapshot; distinguishes implementation evidence from target behavior.
- Source snapshot reviewed against main `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Live implementation status: see [remaining work index](../REMAINING_WORK_INDEX.md) and [requirement traceability](../governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md); this domain contract is not a live CI/deployment report.
- Evidence sources: Laravel migrations/services/controllers, Dart domain models, route declarations and automated tests.
- Related: [Product scope](../product/PRODUCT_SCOPE_AND_USER_MODES.md), [Parser reliability](../ROSTER_PARSER_RELIABILITY_SPEC.md), [Provenance](../ROSTER_PROVENANCE_AND_RECONCILIATION.md), [Shift pay](../SHIFT_PAY_RULES.md), [Transaction E2E](../SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md), [API contracts](../API_AND_INTEGRATION_CONTRACTS.md).

## 1. Evidence labels

**Implemented foundation** means code/schema/tests exist, not that production acceptance is complete. **Partially implemented** means lifecycle stages or platforms remain missing. **Target requirement** is not proven complete. **Manual acceptance required** means real provider/device/user evidence is needed. **Unverified** must not be treated as PASS.

A route, widget, model, migration or test fixture alone is not end-to-end acceptance.

## 2. Schedule and roster domain

### 2.1 Four separate schedule representations

- **Source schedule:** imported source facts and provenance.
- **Effective schedule:** source facts plus approved transfers and explicit overrides.
- **Calendar projection:** external events derived from effective schedule.
- **Work confirmation:** evidence of work actually performed, potentially different from the plan.

Do not mutate the source workbook to apply a transfer. Do not treat a calendar event as the source schedule or proof of fulfillment.

### 2.2 Persistence evidence

The backend `ScheduleController` stores a versioned `shift-tools.canonical-schedule` envelope (version 1), with owner, schedule ID, generation, live/deleted state, fingerprint and optimistic `expected_revision`. Its schedule payload includes name, departments, employees, shift types and months. Stored payloads are encrypted and reads/writes are scoped to the authenticated owner.

**Implemented foundation:** owner-scoped persistence, revision conflict detection, deleted state and organization schedule linking exist in the inspected source.

**Not established:** general cross-device backup/restore UX, arbitrary offline merge, organization ownership transfer, or lossless retention of every source workbook cell/formula/style in the canonical schedule record. Parser provenance and canonical schedule persistence are distinct evidence layers.

### 2.3 Assignment model limits

Dart `ShiftAssignment` currently contains employee, shift, optional remark and location. `ShiftType` contains ID, code, name, color, start/end duration and working hours. These models do not alone prove that original owner, actual worker, transfer parties, source cell, department, fulfillment and pay state are persisted on every assignment. Rich lifecycle facts must be linked explicitly; do not claim they are all fields on `ShiftAssignment`.

### 2.4 Parser invariants

The [Roster Parser Reliability Specification](../ROSTER_PARSER_RELIABILITY_SPEC.md) is normative: validate all date headers before assigning people/shifts; preserve source coordinates/raw values; distinguish blank, formula-empty, merged continuation and missing evidence where possible; never shift adjacent values; isolate section-local errors where boundaries are reliable; allow unrelated valid sections to preview. Reject the whole workbook only if safe section isolation is impossible. A malformed X-OPD section is not a global roster lock. Original X-OPD workbook acceptance remains outstanding; a transcription fixture is not equivalent.

### 2.5 Shift labels and colors

The mappings in `BUSINESS_RULES.md` are source-profile observations, not universal defaults. Validate time mappings and color IDs against the active workbook/provider and tests. Color is presentation metadata, never the sole source of worker identity, transaction state, cancellation or payment status.

## 3. Shift transaction lifecycle

The migration creates `shift_transactions` (scope/type/status/sync status/version/idempotency/hash), `shift_transaction_participants` (user/employee/role/confirmation), `shift_transaction_transfers` (shift/from/to/time/purpose) and append-only `shift_transaction_events` (actor/type/version/data/time).

The service supports `give_up`, `exchange`, `exchange_and_return`. API creation requires exactly two distinct participants (requester and recipient), one or two transfers, valid transfer times and a 1–128 character Idempotency-Key. Requester identity is bound to the authenticated actor. Personal recipients must resolve to a registered verified identity; organization participants must both be active members and their employee IDs must match membership records. Organization approval is controlled by workflow policy; when no policy exists the service defaults to requiring approval.

Lifecycle invariants:
- Participant confirmations, approval, sync and fulfillment are separate states/events.
- Reusing an idempotency key with a different request hash is a conflict.
- Every transition is authorized against the current actor and transaction scope.
- Calendar sync status is not transaction approval or fulfillment.
- Fulfillment is recipient-bound and time-gated; it cannot occur before shift end or required successful calendar sync/read-back.
- Event mappings must be verified and linked to each transfer leg.
- Failed sync requires a fresh preview/retry and must not mutate the source roster.

Give-up is not completed transfer. Receive is not inferred from cell color. Exchange has linked legs. Exchange-and-return has linked initial and return obligations, each with identity and outcome. Rejection, cancellation, conflict, approval, sync, provider verification and fulfillment are distinct facts.

The exact observed status, sync, authorization, event-verification and fulfillment guards are documented in [Shift transaction lifecycle and transition matrix](SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md). The matrix is source-reconciled, but exhaustive transition/concurrency tests and live two-account/provider acceptance remain pending.

**Manual acceptance:** live Google account/provider behavior, notifications and real participant workflow are not established by automated fake-provider tests alone. No separate transaction `expired` status is implemented by the inspected transition switch; do not present expiry as an existing status.

## 4. Shift-pay lifecycle

### 4.1 Independent dimensions

Keep engagement relationship, employment term, compensation basis, payment frequency, shift-pay rule-source mode and shift-pay treatment separate. The employment-profile API carries relationship, term, compensation basis, shift-pay classification, payment frequency, currency, base amount and effective date. Do not compress these into an employee/contractor switch.

### 4.2 Rule-source resolution

Dart `ShiftPayProfile` and backend `ShiftPayCalculationService` implement:
- Personal selects personal rules.
- Organization selects organization rules and requires organization context/active membership.
- Hybrid applies organization-first, personal-first or require-selection.
- If both sources match under require-selection, return `source_selection_required`.
- Ambiguous matching rules return `invalid_rule` / `ambiguous_rule`.
- Exactly one source is selected; amounts are never implicitly added.
- No matching rule is `no_matching_rule`, not zero pay or proof of unpaid work.

Rule matching may scope by employment classification, day category, shift type, department, location, work point and assignment purpose. Conflicting equally applicable rules must be surfaced. Organization rules/currency/precision must remain tied to the selected authorized organization.

### 4.3 Work confirmation and calculation

A planned roster is not actual-work evidence. Organization work confirmation links a live canonical schedule owned by a manager, records schedule generation/fingerprint, matches assignments and requires confirmation/approval evidence. Assignment-bound calculations must validate the confirmation's organization, employee, schedule/assignment and period.

Calculation snapshots retain input/rule/result snapshots, engine version, selected source, profile versions, idempotency key/hash and calculation time. Later rule edits must not silently rewrite prior calculations.

### 4.4 Statements and corrections

Personal estimates/statements are separate from organization monthly statements. Issuance is idempotent and duplicate issue is rejected. Corrections create linked correction/replacement records with reason and idempotency; never silently overwrite an issued snapshot.

**Implemented foundation:** personal estimates/statements, organization monthly statements, work confirmations, calculation snapshots and correction schema/controllers/tests exist in the inspected main tree.

**Remaining acceptance:** Flutter/backend decimal parity, all employment/payment combinations, rounding, exports/printing, period close, correction UX and production authorization require exact-head tests/manual acceptance.

## 5. API and security invariants

See the [API identity, authorization and tenant-isolation matrix](API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md), [API error and request-correlation contract](../protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md), and [backup/restore evidence matrix](BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md) for source-level detail and explicit acceptance gaps.

- Routes live in `backend/routes/api.php`; account routes use the declared authentication middleware.
- Google identity authenticates an account; it does not prove organization membership, employee identity or role.
- Every organization read/write checks active membership and required role at mutation time.
- Never trust client-supplied organization ID, employee ID, owner flag or role without resolving it against authenticated records.
- Schedule writes use expected revision; pay profile writes use expected version; transaction/calculation/statement writes use idempotency keys where specified.
- Same idempotency key with a different payload is a conflict.
- Preserve 401/403/404/409/422 distinctions and stable error codes.
- Never log raw tokens, credentials or full sensitive roster/pay payloads.

## 6. Calendar projection

Build a stable diff; preview inserts/updates/deletes; require explicit confirmation; coordinate runs/leases where configured; execute idempotently; persist operation outcomes; read back provider state; verify managed-event mappings; retain failures for safe retry; preserve overrides and transaction history across re-sync. Incremental sync tokens, pagination and invalid-token recovery belong to the provider adapter. An adapter's existence does not establish live OAuth/provider acceptance.

## 7. Notifications and AI

Outbox/queue state is not provider delivery. Distinguish queued, attempted, delivered where verifiable, transient failure, expired and suppressed. Avoid sensitive lock-screen payloads unless user preference permits them. AI can explain/propose but cannot bypass parser validation, tenant authorization, schedule approval, work confirmation, pay rules or external-write confirmation. External AI data transfer requires an explicit provider/privacy decision; deterministic local analysis is not proof of production AI runtime.

## 8. Documentation mismatches to resolve

| Existing artifact | Mismatch | Required treatment |
|---|---|---|
| `DATA_MODEL.md` | Proposed ShiftRecord sketch is not current persisted canonical schema | Retain as historical sketch; link canonical schedule envelope and relational lifecycle tables |
| `BUSINESS_RULES.md` | Historical time/color mapping can read as universal | Mark profile-specific; require source validation |
| Dart `ShiftAssignment` | Does not carry all proposed provenance/transaction/pay fields | Do not claim those fields exist on the entity |
| Transaction tables/service | Lifecycle is stored separately from schedule assignment | Link source/effective/transaction identities |
| ShiftPayMode | Rule-source selector, not app/workspace mode | Keep dimensions separate |
| Traceability snapshot | Repository SHA and statuses are stale | Refresh only against exact audited commit with test/CI evidence |

## 9. Required engineering and acceptance

1. Maintain the source-reconciled transaction transition matrix and add exhaustive legal/illegal, concurrent and stale-version tests for every documented transition.
2. Map assignments to stable source lineage/effective identity without creating competing IDs.
3. Validate original X-OPD and PORTABLE workbooks, including blank date columns and mixed-section isolation.
4. Verify Flutter/backend shift-pay parity with shared fixtures.
5. Test tenant/role denial across all organization-scoped routes.
6. Run real Google OAuth/Calendar preview-write-readback and invalid-token recovery.
7. Test interruption/restart/retry for import journals, schedule revisions, transaction sync and notification outbox.
8. Record clean-install, local-first, export/restore and per-platform release evidence.

No item is PASS without exact source SHA, assertion-bearing test or recorded manual evidence.

# Shift transaction lifecycle and transition matrix

- Status: historical source-reconciled implementation contract snapshot; not a claim of current-head or complete production acceptance.
- Source snapshot reviewed: 2026-11-30.
- Code baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Source inspected: `backend/app/Services/ShiftTransactions/ShiftTransactionService.php`, `backend/app/Http/Controllers/Api/V1/ShiftTransactionController.php`, `backend/app/Services/ShiftTransactions/ShiftTransactionCalendarEventVerifier.php`, `backend/database/migrations/2026_11_16_000001_create_shift_transactions.php`, later transaction/calendar/pay migrations, and `backend/tests/Feature/ShiftTransactionApiTest.php`.
- Related: [integration protocols](../protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md), [domain lifecycle rules](DOMAIN_RULES_AND_LIFECYCLES.md), [Calendar sync E2E](../SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md).

## 1. Contract boundaries

The implementation has separate state dimensions. They must not be collapsed into one status:

1. Transaction decision status.
2. Per-participant account confirmation (`confirmed_at`).
3. Organization approval decision.
4. Calendar synchronization status and individual sync attempts.
5. Per-transfer provider event verification.
6. Per-transfer actual-work fulfillment.

A successful Calendar write does not mean an event was independently verified, and neither event write nor verification alone proves that the recipient completed the shift.

This document describes observed Laravel behavior at the historical baseline above. It is not a replacement for route/controller validation, migrations, or tests. For live main/PR status, use `docs/REMAINING_WORK_INDEX.md` and `docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md`; re-audit source before changing a transition claim.

## 2. Creation invariants

The create operation currently enforces:

- Transaction mode is `personal` or `organization`; personal requests cannot carry an organization ID.
- Type is `give_up`, `exchange`, or `exchange_and_return`.
- Exactly two distinct user accounts and two distinct employee identities participate: one `requester`, one `recipient`.
- The requester account is always the authenticated actor; a caller-supplied requester identity cannot override it.
- A personal recipient must resolve to a registered account with verified email or a registered Google subject.
- For organization mode, both accounts must have active membership in the selected organization and each employee ID must match the membership record.
- Organization approval defaults to required when no workflow policy exists for the transaction type.
- There must be one or two transfer legs, and the legs must match the selected transaction type (see §3).
- The `Idempotency-Key` is 1–128 characters and is unique within the creating user. The request hash binds the key to the submitted request. Repeating the same key and same request replays the existing transaction; reusing it with a different request conflicts.
- Creation persists status `pending_response`, sync status `not_started`, version 1, participant records, transfer records and an initial `created` timeline event.

## 3. Transfer-leg shape

| Type | Required transfer legs | Direction and purpose |
|---|---|---|
| `give_up` | Exactly 1 | `give_up`: requester employee → recipient employee |
| `exchange` | Exactly 2 | Both `exchange`; the two employee directions must be reciprocal |
| `exchange_and_return` | Exactly 2 | One `primary`: requester → recipient; one `return_shift`: recipient → requester |

Every leg must move between the two participating employee identities (never from an employee to themselves), and `ends_at` must be later than `starts_at`. Transfer legs are separate obligations: an exchange-and-return transaction is not fulfilled when only its first leg is fulfilled.

## 4. Transaction decision state machine

### 4.1 Status definitions and transitions

| Current status | Action / actor | Guard | Result |
|---|---|---|---|
| (new) | create / authenticated requester | Creation invariants pass | `pending_response` |
| `pending_response` | confirm / either participant | Participant has not confirmed | `partially_accepted` if one confirmation remains; otherwise continue to final-confirmation rule below |
| `partially_accepted` | confirm / remaining participant | Both participant records now have `confirmed_at` | `approved`, or `pending_approval` when organization approval is required |
| `pending_response` or `partially_accepted` | reject / either participant | Actor is a participant | `rejected` |
| `pending_approval` | approve / organization owner or admin | Active membership and role is `owner` or `admin` | `approved` |
| `pending_approval` | reject_by_approver / organization owner or admin | Same manager authorization | `rejected` |
| `pending_response`, `partially_accepted`, `pending_approval`, or `approved` | cancel / transaction creator | Not terminal; sync is neither `pending` nor `synced` | `cancelled` |
| `approved` | fulfill / recipient of a transfer | Sync is `synced`; that transfer has verified event evidence; scheduled end has passed | Remains `approved` until all transfer legs are fulfilled; then `completed` |

The table above is the positive path. The implementation has additional guards:

- `confirm` is accepted only in `pending_response` or `partially_accepted`. A participant who already confirmed while the transaction is still awaiting the other participant receives the current transaction without a second confirmation write.
- If both participants confirm and the organization policy says approval is not required, the status becomes `approved` directly.
- If the organization policy requires approval (including when no policy record exists), both confirmations lead to `pending_approval`.
- `reject` is not available after the transaction has left the participant-response phase.
- `approve` and `reject_by_approver` are not available for personal transactions and require an active organization owner/admin.
- `cancel` is requester-only. It is blocked for `completed`, `cancelled`, or `rejected` transactions and while sync is `pending` or `synced`. A failed sync does not itself prevent cancellation.
- Every accepted state transition increments the transaction version with a compare-and-set update and appends a timeline event. A stale version fails with conflict rather than overwriting a newer state.
- Repeated fulfillment for a transfer already marked fulfilled returns the current transaction. Fulfillment is not allowed before the transfer end time.

### 4.2 Terminal and non-terminal interpretation

- `completed`: all transfer legs have fulfillment timestamps.
- `cancelled` and `rejected`: terminal decision outcomes in the current action implementation.
- `approved`: approved for the next operational stage; it is not proof of Calendar sync or actual work.
- `pending_response`, `partially_accepted`, and `pending_approval`: decision workflow is still open.

The service does not define a separate `expired` or `withdrawn` status in this transition switch. Do not invent one in clients or reports.

## 5. Calendar synchronization state machine

Sync state is independent of transaction decision status.

| Current sync status | Action | Guard | Result |
|---|---|---|---|
| `not_started` or `failed` | `sync_start` / participant | Transaction is `approved`, and `preview_confirmed === true` | `pending`; a new numbered attempt is recorded |
| `pending` | `sync_complete` / participant | Active started attempt exists; exactly one unique event mapping is supplied for every transfer | `synced`; attempt becomes completed |
| `pending` | `sync_fail` / participant | Active started attempt exists | `failed`; attempt records failure reason |
| `synced` | repeat `sync_complete` / participant | Normalized mappings exactly match stored mappings | Idempotent read; no new sync completion |
| `synced` | repeat `sync_complete` / participant | Any mapping differs | Conflict |

Additional rules:

- Only approved transactions may start sync.
- Starting sync requires explicit preview confirmation; a request without the boolean value `true` is rejected.
- A new attempt is created after a previous attempt failed; attempt history is retained.
- Completion must map every transfer leg exactly once. Duplicate transfer IDs, missing legs, extra legs, or duplicate provider event references are rejected.
- The legacy `calendar_event_ids` input is normalized to legacy provider mappings. It does not satisfy the independent Google verification requirements below.
- Sync start is an internal provider-operation step; the service intentionally does not enqueue a participant notification for that action.
- Sync failure does not automatically reject or cancel the underlying transaction.

## 6. Independent Google Calendar event verification

Verification is a separate operation after transaction approval and successful sync. The verifier currently requires:

1. Actor is the transaction creator/sync initiator. For an organization transaction, that actor must still have active organization membership.
2. Transaction status is `approved` and sync status is `synced`.
3. Creator has a linked Google subject.
4. Metadata contains the source schedule ID; the creator-owned canonical schedule record exists and is live.
5. An authoritative roster timezone is available and valid.
6. Every transfer has exactly one stored Google event mapping, including calendar ID, deterministic sync ID and event ID.
7. The transfer resolves to exactly one source assignment in the canonical schedule.
8. The mapping sync ID matches the recipient assignment in the effective schedule, and the event ID equals the deterministic ID derived from that sync ID.
9. Google token-info validation confirms the expected subject, an allowed configured client audience, positive expiry and one of the required Calendar read/event scopes.
10. A live Google Calendar GET returns the expected event ID, status `confirmed`, managed private sync ID and an unchanged ETag (when a stored ETag exists).
11. Provider start/end timestamps include an explicit offset and match the persisted transfer instants.

On success, each mapping is marked `verified` with verification fingerprint, Google subject, ETag, schedule fingerprint and timestamp. The transaction version increments and a `calendar_events_verified` timeline event is appended. This does not change transaction status to `completed` and does not set a transfer's fulfillment timestamp.

The verifier does not store or return the raw access token. Provider/network/authorization failures stop verification; they must not be treated as successful fulfillment.

## 7. Actual-work fulfillment

The current `fulfill` action requires all of the following:

- transaction remains `approved`;
- transaction sync status is `synced`;
- actor is a transaction participant;
- requested transfer key exists;
- actor's participant employee ID equals that transfer's `to_employee_id` (the receiving employee);
- the transfer has a corresponding Calendar event mapping with `verification_status = verified` and a verification timestamp;
- current time is not before the transfer's scheduled end.

The service stamps only that transfer's `fulfilled_at`. It sets transaction status to `completed` only when no transfer legs remain unfulfilled. Therefore:
- Calendar sync is not verification;
- verification is not actual-work fulfillment;
- one fulfilled leg does not complete a multi-leg exchange.

## 8. Authorization summary

| Operation | Personal transaction | Organization transaction |
|---|---|---|
| Read/list | Only the two participants | Active organization member; list filters are scoped to active memberships |
| Create | Authenticated requester; recipient must resolve to verified registered identity | Authenticated requester; both participants must be active members with matching employee IDs |
| Confirm/reject | Either participant, during response phase | Either participant, during response phase |
| Approve/reject by approver | Not applicable | Active owner/admin, only while `pending_approval` |
| Cancel | Creator only, subject to state/sync guards | Creator only, subject to state/sync guards |
| Start/complete/fail sync | Participant | Participant |
| Verify Google events | Creator/sync initiator | Creator/sync initiator with active membership |
| Fulfill a transfer | Receiving participant for that transfer | Receiving participant for that transfer |

The matrix records current service checks, not a blanket authorization guarantee for every route. Route middleware, authentication token verification, organization scoping and controller validation must be audited whenever an endpoint changes.

## 9. Evidence and acceptance gaps

Observed source evidence at the stated baseline:

- `ShiftTransactionService::create`, `validateTransferShape`, `transition`, `normalizeCalendarEvents`, `authorizeRead`, `requireOrganizationMember` and `requireOrganizationManager`.
- `ShiftTransactionController` validates create/action payloads and delegates transitions to the service.
- `ShiftTransactionCalendarEventVerifier::verify` performs provider-backed event verification and persists verification evidence.
- `shift_transactions`, participant, transfer, event, sync-attempt and Calendar-event migrations persist decision, confirmation, transfer, event and sync dimensions separately.
- `backend/tests/Feature/ShiftTransactionApiTest.php` covers personal give-up creation/confirmation, append-only timeline/versioning, participant visibility, idempotent replay, effective-shift-month filtering, recipient identity resolution and access restrictions. Related feature tests cover sync reconciliation and work confirmation.

Still required before declaring the workflow fully accepted:

- A complete test table for every legal and illegal transition, including all cancellation source states and policy combinations.
- Concurrent duplicate confirm/reject/approve/cancel/fulfill requests and stale-version races.
- Explicit tests for partial fulfillment of exchange and exchange-and-return and retries after provider failure.
- Live two-account Google authorization and event verification, including expired/revoked token, wrong audience/subject/scope, changed ETag, deleted event and ambiguous provider outcome.
- Proof that verification and fulfillment evidence remain correct across schedule edits/re-imports, account revocation and organization membership changes.
- Client/backend parity for all state names, error codes and retry semantics.

Until those gaps are closed, transaction workflow status remains **implemented foundation / acceptance partial**, not complete production acceptance.

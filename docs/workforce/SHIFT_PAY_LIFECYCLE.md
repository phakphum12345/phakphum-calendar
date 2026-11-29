# Shift-pay lifecycle

Define shift types/effective dates; create versioned rule under Personal or Organization; validate dimensions/rate/currency/treatment/interval; resolve source; match one rule for confirmed assignment; calculate from actual inputs; persist immutable snapshot; aggregate monthly statement.

Rule identity includes owner/source, stable ID, version, effective dates, currency, treatment, dimensions, formula and audit metadata. Editing creates a new version and never rewrites historical calculations. Distinguish additional pay, salary-included, compensatory, not configured, invalid/ambiguous and not eligible.

## Evidence gates

A calculation snapshot created by `POST /api/v1/shift-pay/calculations` is a rule/input preview. It is not proof that a shift was assigned or worked and must not be used as a payable monthly statement.

Transferred-shift evidence must pass independent server-side checks before it can enter a verified statement:

1. The transaction belongs to the authenticated recipient through its recipient participant record; the transfer's `to_employee_id` must match that participant's employee identity.
2. The transaction must be approved or completed, its Calendar sync status must be `synced`, and a persisted provider event mapping must exist for the exact transfer key.
3. The transfer must have a non-null `fulfilled_at`, and the fulfillment timestamp must not precede `ends_at`.
4. The transaction's `metadata.schedule_id` must resolve to the source schedule owned by the transaction creator. Deleted, absent, undecodable, or mismatched schedule records fail closed.
5. The transfer must resolve to exactly one source assignment using the canonical assignment identity:
   `SHA-256(schedule_id|YYYY-MM-DD|from_employee_id|shift_type_id)`.
   Shift type, shift code, location, roster-local date, exact start instant, and exact end instant must also match. The matcher requires an explicit IANA roster timezone; it must come from an authoritative user or organization setting, never the server's ambient timezone. Missing legacy context, duplicate matches, or any mismatch produces no evidence.

## Source-assignment matcher

`ShiftPayFulfillmentScheduleMatcher` implements the pure, fail-closed canonical-payload matching primitive and has unit coverage for exact identity, employee-code identity, schedule mismatch, location mismatch, exact timestamp mismatch, duplicate assignments, missing legacy context, and unsupported schema versions.

This matcher is not yet a statement endpoint and does not calculate money. The API integration must still apply the transaction, participant, Calendar-event, fulfillment-time, schedule-owner, authoritative roster timezone, and organization authorization gates above. Until that integration and end-to-end tests are complete, no client-side evidence list or calculation snapshot may be represented as a verified monthly statement.

### Ordinary assignment identity foundation

`ShiftPayAssignmentScheduleMatcher` now resolves a non-transferred roster assignment against the encrypted, owner-scoped canonical schedule payload after it has been decoded by the server. It requires the exact schedule ID, ISO calendar date, employee identity (or a unique employee-code/display-name alias), shift type, and location; it rejects unsupported payloads, duplicate shift definitions, missing matches, and ambiguous duplicate assignments. The stable assignment key is `SHA-256(schedule_id|YYYY-MM-DD|employee_id|shift_type_id)`.

This is deliberately an identity resolver, not a work-attendance record. It does not accept client-supplied proof, authorize a submitter or approver, persist a confirmation, or make an assignment payable. The next API layer must add organization-to-schedule ownership, active employee membership, employee self-attestation, independent manager approval/rejection, immutable audit events, and idempotent requests before this resolver can feed a statement.

## Monthly statement acceptance

A verified monthly statement is generated server-side from authoritative schedule and fulfillment records, never from client-submitted totals. It must preserve the exact source assignment, recipient, local roster date, shift type, location, transaction/event references, fulfillment time, rule source/version, calculation engine version, currency, and result. It must expose coverage gaps and unresolved evidence rather than silently treating missing records as zero.

Statement creation is idempotent. Once issued, the statement and its line items are immutable; corrections create a new version linked to the superseded statement with actor, timestamp, reason, and before/after evidence. Reads are owner-scoped and organization-scoped with active membership/role checks. No statement is payable while evidence is incomplete, ambiguous, stale, or unauthorized.

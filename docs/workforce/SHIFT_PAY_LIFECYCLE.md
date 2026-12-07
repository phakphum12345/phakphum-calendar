# Shift-pay lifecycle

Define shift types/effective dates; create versioned rule under Personal or Organization; validate dimensions/rate/currency/treatment/interval; resolve source; match one rule for confirmed assignment; calculate from actual inputs; persist immutable snapshot; aggregate monthly statement.

Rule identity includes owner/source, stable ID, version, effective dates, currency, treatment, dimensions, formula and audit metadata. Editing creates a new version and never rewrites historical calculations. Distinguish additional pay, salary-included, compensatory, not configured, invalid/ambiguous and not eligible.

## Evidence gates

A calculation snapshot created by `POST /api/v1/shift-pay/calculations` without `work_confirmation_id` remains a rule/input preview and is not proof that a shift was assigned or worked. When `work_confirmation_id` is supplied, the API binds the immutable snapshot to the submitter's independently reviewed, approved organization work confirmation and copies its canonical assignment ID, Schedule ID/generation/fingerprint, employee and roster date. The API rejects pending/rejected confirmations, cross-user or cross-organization references, mismatched date/shift/location, and stale Schedule links or fingerprints. Even an assignment-bound calculation snapshot is not itself a payable monthly statement; the monthly statement service remains the authoritative aggregation and evidence gate.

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

The organization monthly statement API now calls this matcher during recipient-transfer reconciliation. It additionally checks the authenticated recipient participant and active organization membership, completed transaction state, every transfer leg fulfilled, recipient-specific fulfillment audit chronology, persisted verified Google Calendar mapping, source Schedule ownership and live generation/fingerprint, and the organization's authoritative IANA roster timezone. The resulting evidence is included in the server-owned immutable statement snapshot only after every gate succeeds. The matcher remains an identity primitive; it is not itself proof of fulfillment or a money calculator. Exact-head feature tests exercise the negative evidence and concurrency paths.

### Ordinary assignment identity foundation

`ShiftPayAssignmentScheduleMatcher` now resolves a non-transferred roster assignment against the encrypted, owner-scoped canonical schedule payload after it has been decoded by the server. It requires the exact schedule ID, ISO calendar date, employee identity (or a unique employee-code/display-name alias), shift type, and location; it rejects unsupported payloads, duplicate shift definitions, missing matches, and ambiguous duplicate assignments. The stable assignment key is `SHA-256(schedule_id|YYYY-MM-DD|employee_id|shift_type_id|location)`.

This is deliberately an identity resolver, not a work-attendance record. The separate organization work-confirmation API below supplies the authorization, employee self-attestation, independent review, immutable audit events, idempotency and schedule-revision fencing before evidence can enter a statement.

### Organization work-confirmation API

The backend now persists an organization-scoped work-confirmation lifecycle:

- An active owner/admin links a live canonical Schedule they own through `PUT /api/v1/organizations/{organizationId}/schedules/{scheduleId}/link`. The link stores the exact Schedule generation and fingerprint. A changed or deleted Schedule is stale until a manager explicitly relinks it.
- An active organization member submits `POST /api/v1/organizations/{organizationId}/work-confirmations`. The employee identity is taken from the authenticated membership, never from the request body. The server resolves the exact date/employee/shift/location against the linked canonical payload, rejects missing or ambiguous matches, and requires the organization roster timezone.
- A submission is accepted only after the scheduled shift end in the authoritative organization timezone. A future or not-yet-ended shift is rejected.
- Owner/admin review is available through the organization work-confirmations queue and the `approve` / `reject` actions. The reviewer must be a different account from the submitter. A changed Schedule blocks review until the source has been reconciled and a new confirmation submitted.
- Idempotency keys are scoped to the submitting account and organization. A pending or approved confirmation blocks duplicate submissions for the same assignment; a rejected confirmation may be resubmitted. Submitted/approved/rejected transitions append audit events in the same database transaction.

The Settings screen now exposes this workflow through `ShiftWorkConfirmationCard`: it loads the signed-in account's organization memberships, filters the local roster choices to the membership employee identity, lets an owner/admin link the current Schedule, lets a member submit a matching assignment, and gives owner/admin users a pending review queue with approve and reason-required reject actions. The server rechecks every identity and permission; the client-side filtering is only a usability aid.

These records are employee self-attestations reviewed by a separate organization manager. They are stronger than a calendar event or roster row, but are not biometric or third-party attendance verification. Approved ordinary confirmations are included in the organization monthly statement API only after the server rechecks the independent-review timeline and current Schedule generation/fingerprint. The statement remains fail-closed when compensation evidence is missing or unsupported. Personal-scope confirmation remains gated until the app has a reliable employee identity binding and independent reviewer model.

## Monthly statement acceptance

A verified monthly statement is generated server-side from authoritative schedule and fulfillment records, never from client-submitted totals. It must preserve the exact source assignment, recipient, local roster date, shift type, location, transaction/event references, fulfillment time, rule source/version, calculation engine version, currency, and result. It must expose coverage gaps and unresolved evidence rather than silently treating missing records as zero.

Statement creation is idempotent. Once issued, the statement and its line items are immutable; corrections create a new version linked to the superseded statement with actor, timestamp, reason, and before/after evidence. Reads are owner-scoped and organization-scoped with active membership/role checks. No statement is payable while evidence is incomplete, ambiguous, stale, or unauthorized.


## Monthly statement API (merged implementation; not production-accepted)

The backend now exposes organization-scoped statement list, issue, detail, and
correction endpoints. Initial issuance is manager-only and stores an immutable
snapshot based on approved ordinary work confirmations, current linked Schedule
generation/fingerprint, independent submitter/reviewer, and effective-dated
organization compensation profiles. A correction creates a new version linked
to the prior version with a required reason; it never updates the old snapshot.

The current calculation implementation supports per-shift profile rates,
full-month monthly salary, manager-approved actual hours, manager-approved
workday units, and manager-accepted per-task units. Per-task evidence records
the employee's task description and reported quantity separately from the
manager's accepted quantity; statement lines calculate only the accepted
quantity at the effective per-task rate and preserve the evidence in the
immutable snapshot. Transfers with hourly, daily, or per-task compensation
remain fail-closed until matching post-transfer work evidence is designed.
Monthly salary is still full-month only; partial-month proration is not yet
implemented. Break/overtime policy and deployed-backend acceptance remain open.
A month with approved/completed recipient transfers is blocked until
recipient-side Calendar event verification and fulfillment evidence are
reconciled. The API and Settings card are merged, but production database/provider/deployed-backend acceptance remains open. Personal-only calculations are currently separate estimates, not formal personal payroll statements; see [Personal Shift Pay estimates](PERSONAL_SHIFT_PAY_ESTIMATES.md). See
[Monthly Statement API](MONTHLY_STATEMENT_API.md).

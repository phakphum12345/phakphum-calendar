# Organization monthly statement API

- Status: working-branch implementation; not merged or production-accepted
- Scope: immutable organization-scoped monthly statement issuance, read-back and correction versions
- API owner: authenticated organization owner/admin
- Evidence policy: approved work confirmations only; planned roster rows and Calendar sync alone are not payable evidence

## Routes

- `GET /api/v1/organizations/{organizationId}/shift-pay/statements`
- `POST /api/v1/organizations/{organizationId}/shift-pay/statements`
- `GET /api/v1/organizations/{organizationId}/shift-pay/statements/{statementId}`
- `POST /api/v1/organizations/{organizationId}/shift-pay/statements/{statementId}/corrections`

All routes require an active owner/admin membership in the requested organization. Reads and writes are organization-scoped. Issuance and correction requests require an `Idempotency-Key` (1–128 characters).

## Issuance contract

The initial issue request contains only an employee ID and a `YYYY-MM` period. The server resolves all monetary inputs from persisted records; client-supplied rates, totals, work hours, or assignment evidence are not accepted.

Before issuance the server:

1. Requires the employee to be an active member of the organization.
2. Reads only approved organization work confirmations for that employee and period.
3. Requires a distinct submitter and reviewer and a valid submitted/reviewed timeline after the scheduled end.
4. Rechecks the organization Schedule link and live Schedule record against the exact generation and SHA-256 fingerprint stored with each confirmation. Stale or unavailable roster evidence blocks issuance.
5. Resolves the organization employee compensation profile effective on each eligible date.
6. Uses exact decimal integer arithmetic at four decimal places, requires one currency per statement, and reconciles the stored total to the line items.
7. Persists a JSON snapshot and immutable statement row under an organization/employee/period/version key.

The statement is not recalculated when profiles, rules, or the roster later change. A new correction version is required. The Settings card reads only the persisted snapshot and supports copy-to-clipboard CSV plus downloadable UTF-8 CSV and Thai-capable PDF exports. CSV cells are quoted and formula-prefixed values are neutralized. The PDF identifies the statement ID/version and explicitly states that it is not proof of bank transfer or a receipt. These exports are representations of the immutable statement, not signed payroll documents.

## Supported calculation bases in this first API version

- `per_shift`: one line per approved ordinary work confirmation or fully fulfilled, independently verified recipient transfer, using the effective-dated employee profile amount. A transfer and ordinary confirmation for the same schedule assignment are deduplicated; the verified transfer evidence takes precedence.
- `monthly_salary`: one base-salary line when the profile covers the entire month. Mid-month proration is deliberately rejected until a policy is defined.
- `hourly`, `daily`, and `per_task`: issuance fails closed because this confirmation schema does not yet contain approved actual hours, an accepted workday record, or accepted task quantity. Scheduled shift duration is not substituted for actual hours.
- Zero-work month: a zero-value statement is permitted for an effective per-shift profile. A monthly salary profile covering the full month emits the salary line even when no shifts were confirmed.
- Mixed currencies in one employee/month are rejected.

This is not yet the full duty-type rule engine. The profile amount is currently a general per-shift rate, not a per-shift-type rate. The existing rule engine and legacy `employment_type` remain unchanged.

## Transfer safety boundary

Recipient transfers are included only after the transaction is completed, every transfer leg is fulfilled, the recipient is an active organization member linked to the exact recipient participant identity, and an append-only `fulfill` event from that recipient records the exact transfer after the scheduled end. The server also requires a verified Google Calendar event mapping (provider, calendar, event ID, Sync ID, ETag, verification fingerprint and verified Google identity) and the same live source Schedule fingerprint that was verified before fulfillment. A changed or unavailable Schedule, missing pay classification, missing event proof, or incomplete transfer blocks issuance. The statement snapshot records the transfer ID, assignment, schedule generation/fingerprint, Calendar event ID/ETag, verification fingerprint, and fulfillment timestamp. A matching ordinary work confirmation is deduplicated so the same assignment cannot be paid twice. Legacy or incomplete transfer mappings remain blocked.

## Immutability and corrections

- Initial issuance creates version 1.
- Reissuing the same employee/month with a new idempotency key is rejected; retrying the same request with the same key returns the same row.
- A correction requires a non-empty reason and references the latest statement version.
- Correction creates a new row with version + 1, `supersedes_statement_id`, and `correction_reason`. The original row and snapshot are never updated or deleted.
- A stale parent version cannot be used to branch a correction history.
- The correction's own idempotency key is bound to the parent statement and reason.

## Remaining acceptance

- Complete live Google-account verification and deployed-backend acceptance for recipient-side transfer statements; unit/API tests use controlled fixtures and do not prove live Google or production behavior.
- Extend actual-work evidence for hourly, daily, task, overtime, break, and salary-proration policies.
- Resolve per-shift-type rules, day categories, department/location/work-point dimensions, source mode (Personal / Organization / Hybrid), and rule-version precedence into each statement line.
- Complete signed/auditable delivery where required, locale-specific policy review, and deployed-backend export acceptance across supported platforms.
- Run full migrations, tenant isolation, concurrency, correction-history, and live deployed backend acceptance.
- Do not call this statutory payroll, tax calculation, or legal employment-status determination.

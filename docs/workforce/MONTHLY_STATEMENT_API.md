# Organization monthly statement API

- Status: merged implementation on `main` after PR #242; not production-accepted
- Scope: immutable organization-scoped monthly statement issuance, read-back and correction versions
- API owner: authenticated organization owner/admin
- Evidence policy: approved work confirmations only; planned roster rows and Calendar sync alone are not payable evidence

## Routes

- `GET /api/v1/organizations/{organizationId}/shift-pay/my-statements` — authenticated employee's own statements; derives `employee_id` from the active membership and ignores client-supplied employee scope.
- `GET /api/v1/organizations/{organizationId}/shift-pay/statements`
- `POST /api/v1/organizations/{organizationId}/shift-pay/statements`
- `GET /api/v1/organizations/{organizationId}/shift-pay/statements/{statementId}`
- `POST /api/v1/organizations/{organizationId}/shift-pay/statements/{statementId}/corrections`

Manager routes require an active owner/admin membership in the requested organization. The `my-statements` route requires an active membership with a non-empty employee ID and returns only that membership's employee ID; it accepts an optional `period=YYYY-MM` and `limit` (1–100), and never accepts employee ID as an authorization selector. Reads and writes are organization-scoped. Issuance and correction requests require an `Idempotency-Key` (1–128 characters).

## Issuance contract

The initial issue request contains only an employee ID and a `YYYY-MM` period. The server resolves rates, totals, assignment identity, and approval state from persisted records. An employee may self-attest `actual_hours` when submitting a work confirmation; that value is immutable for the request, included in the audit event, visible to the reviewer, and cannot become payable until an independent organization manager approves the confirmation.

Before issuance the server:

1. Requires the employee to be an active member of the organization.
2. Reads only approved organization work confirmations for that employee and period.
3. Requires a distinct submitter and reviewer and a valid submitted/reviewed timeline after the scheduled end.
4. Rechecks the organization Schedule link and live Schedule record against the exact generation and SHA-256 fingerprint stored with each confirmation. Stale or unavailable roster evidence blocks issuance.
5. Resolves the organization employee compensation profile effective on each eligible date.
6. Uses exact decimal integer arithmetic at four decimal places, requires one currency per statement, and reconciles the stored total to the line items.
7. Persists a JSON snapshot and immutable statement row under an organization/employee/period/version key.

The statement is not recalculated when profiles, rules, or the roster later change. A new correction version is required. The Settings card reads only the persisted snapshot and supports copy-to-clipboard CSV plus downloadable UTF-8 CSV and Thai-capable PDF exports. CSV cells are quoted and formula-prefixed values are neutralized. The PDF identifies the statement ID/version and explicitly states that it is not proof of bank transfer or a receipt. These exports are representations of the immutable statement, not signed payroll documents.

## Employee self-service read access

`GET /api/v1/organizations/{organizationId}/shift-pay/my-statements` is a read-only employee route. It resolves the authenticated user's active organization membership on the server, scopes every row by both organization ID and the membership's employee ID, and rejects users without an active employee membership. A supplied `employee_id` query parameter is not used for authorization or filtering. The Flutter Settings card lists the signed-in employee's issued statement history and offers read-only CSV/PDF exports of the persisted snapshots.

## Supported calculation bases in this first API version

- `per_shift`: one line per approved ordinary work confirmation or fully fulfilled, independently verified recipient transfer. The server resolves matching duty-type, day-category, assignment-purpose, department, location, and work-point rules using Personal / Organization / Hybrid source precedence; the effective-dated profile amount is the fallback when no rule profile is configured. A transfer and ordinary confirmation for the same schedule assignment are deduplicated; verified transfer evidence takes precedence.
- `hourly`: one line per approved ordinary work confirmation with employee-submitted `actual_hours` (0.01–24.00, at most two decimal places). The effective-dated profile amount is the base hourly rate; explicitly matched additional rules may add premiums. The value is not inferred from scheduled shift duration. A transfer without independently approved actual-hours evidence is not eligible for hourly payment.
- `daily`: one line per employee/profile/date, aggregating manager-approved `workday_units` from 0.01 to 1.00 across approved ordinary work confirmations. Multiple shifts may contribute fractional units to one day, but the aggregate cannot exceed 1.00. The effective-dated profile amount is the daily rate multiplied by the approved aggregate; matching additional rules are itemized separately. Recipient transfers are not eligible for daily payment until recipient-side workday units can be independently approved.
- `monthly_salary`: one base-salary line when the profile covers the entire month. Mid-month proration is deliberately rejected until a policy is defined.
- `per_task`: an employee submits a task description and reported quantity with the work confirmation; an independent owner/admin must explicitly accept a quantity no greater than the reported quantity. Statement lines multiply the accepted quantity by the effective-dated per-task profile rate, preserve both reported and accepted quantities plus reviewer evidence in the immutable snapshot, and include task details in CSV/PDF exports. Transfers with per-task profiles remain fail-closed until task evidence can be independently linked to the recipient transfer. Project fees and commission remain unavailable until their evidence sources and reconciliation policies exist.
- Zero-work month: a zero-value statement is permitted for an effective per-shift profile. A monthly salary profile covering the full month emits the salary line even when no shifts were confirmed.
- Mixed currencies in one employee/month are rejected.

The statement snapshot records the exact selected rule, source, profile versions, effective-date context, actual-hours input where applicable, and supporting work evidence. Separately, `POST /api/v1/shift-pay/calculations` can now bind an immutable calculation snapshot to an independently approved work confirmation by supplying `work_confirmation_id`; the bound record preserves canonical assignment identity and the current Schedule generation/fingerprint. This calculation-history binding does not replace monthly statement issuance. The legacy `employment_type` selector remains unchanged. Personal / Organization / Hybrid rule resolution is exercised through monthly statement issuance and immutable correction versions.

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
- Define break/overtime and mid-month salary-proration policies before enabling those calculations.
- Complete personal-only statement issuance; current monthly statements are organization-scoped.
- Validate hourly/daily transfer policy separately; transfers remain blocked for those bases until recipient actual-hour/workday evidence can be independently approved.
- Complete signed/auditable delivery where required, locale-specific policy review, and deployed-backend export acceptance across supported platforms.
- Run full migrations, tenant isolation, concurrency, correction-history, and live deployed backend acceptance.
- Do not call this statutory payroll, tax calculation, or legal employment-status determination.

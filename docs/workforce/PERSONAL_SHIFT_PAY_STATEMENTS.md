# Personal-only Shift Pay statements

## Purpose and boundary

A Personal-only statement is a private, immutable document created by the signed-in user from one saved Personal Shift Pay estimate. It is separate from an organization monthly statement and is never represented as approved payroll.

The source estimate is self-reported. Issuing this document does not verify attendance, approve work, create an organization liability, instruct a payment, or prove that money was paid. The statement snapshot preserves the exact source estimate and its limitations; it does not recalculate or mutate the estimate.

## API

All routes require the normal authenticated API middleware and are scoped by the server to the current user:

- GET /api/v1/shift-pay/personal-statements?period=YYYY-MM&limit=50 lists only the caller's personal statements.
- POST /api/v1/shift-pay/personal-statements accepts estimate_id and an Idempotency-Key header to issue a statement from one saved personal estimate.
- GET /api/v1/shift-pay/personal-statements/{statementId} reads one owned statement; another account receives 404.
- POST /api/v1/shift-pay/personal-statements/{statementId}/corrections accepts a new estimate_id, a non-empty reason, and an Idempotency-Key.

The API never accepts a user ID, employee ID, organization ID, amount, currency, or statement snapshot from the client. The server loads the estimate by both its ID and the authenticated owner ID, and copies the stored immutable estimate snapshot.

## Issuance and correction rules

- One source estimate can be used by at most one personal statement.
- Only one initial statement may be issued per user, personal profile, and calendar month. A user may maintain separate statements for distinct Personal profiles in the same month.
- Issuance is idempotent. Replaying the same key and request returns the original statement; reusing a key for another request returns 409.
- A statement records the source estimate ID, source profile ID, period, currency, total, line count, and immutable snapshot.
- A correction appends a new version and requires a new estimate for the same month and same personal profile, plus a reason.
- Only the latest version can be corrected. Older versions remain readable and unchanged.
- User-row locking and database uniqueness constraints serialize concurrent issuance/correction attempts. A conflicting duplicate returns 409 rather than creating a second statement.

## Document semantics

Every personal statement snapshot includes:

- kind: personal_shift_pay_statement
- document_type: personal_only
- not_payroll_statement: true
- organization_approval: false
- work_evidence: self_reported_unverified
- the source estimate ID and the complete source estimate snapshot
- explicit limitations stating that the document is not organization-approved payroll, independently verified attendance, a payment instruction, or proof of payment

Do not label this document statutory payroll, a payslip issued by an employer, or an amount payable by an organization.

## Flutter workflow and exports

The Personal estimate Settings card supports issuing a private statement, listing its immutable versions, exporting CSV and PDF, and appending a correction from a new saved estimate for the same profile and month. The correction UI requires a reason, uses an idempotency key, offers only unused same-period estimates, and is shown only for the latest version. The prior version remains visible and unchanged.

Exports read line items from the immutable personal statement snapshot's nested `estimate_snapshot.lines`; they do not reconstruct or recalculate values from editable profile state. CSV includes the personal-only / not-payroll flags, self-reported evidence, units, basis, and rate fields, and neutralizes spreadsheet formulas. PDF labels the document as personal-only and explicitly states that it is not organization-approved payroll, verified attendance, a payment instruction, or proof of payment.

## Remaining acceptance

- PDF currently downloads the Thai font from Google Fonts at export time; offline PDF export and a bundled/licensed local Thai font remain open. CSV export does not require network access after the statement is loaded.
- Deployed-backend acceptance, real-user workflow acceptance, and production-database concurrency acceptance remain separate gates.
- No claim of production payroll acceptance is made.

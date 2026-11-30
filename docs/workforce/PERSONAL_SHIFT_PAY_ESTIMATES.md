# Personal Shift Pay estimates

## Purpose and boundary

Personal mode can calculate and retain a private estimate without requiring an organization or an organization membership. These records are estimates, not monthly payroll statements, approved compensation, payment instructions, or proof of payment.

The endpoint accepts only a personal compensation profile owned by the authenticated account (owner_user_id = current user, organization_id IS NULL). An organization-owned profile is not accepted. The API never uses organization work confirmations or claims that self-reported work was independently verified.

## API

- GET /api/v1/shift-pay/personal-estimates?period=YYYY-MM&limit=50 lists only the signed-in account's estimates.
- POST /api/v1/shift-pay/personal-estimates creates an immutable estimate using profile_id, period, and optional work_items; require Idempotency-Key.

Each estimate records the selected profile ID/version, effective dates, period, currency, calculation engine version, line inputs, exact four-decimal totals, and explicit limitations. Reusing a key with the same body returns the original estimate; reusing it with a different body returns HTTP 409. A later recalculation requires a new key and creates another estimate; it never mutates an earlier snapshot.

## Supported estimate inputs

- per_shift: one unit per work item by default; optional units can represent multiple shifts.
- hourly: requires actual_hours for each work item. These hours are self-reported and are not substituted from scheduled duration.
- daily: requires explicit self-reported units (workday units).
- per_task: requires explicit self-reported units and task_description.
- monthly_salary: uses the configured full-month base amount only when the profile covers the entire calendar month. Partial-month proration is rejected because no proration policy is configured.

Every work-item date must be in the selected month and inside the selected profile's effective interval. Decimal amounts are calculated using fixed-point integer arithmetic; no floating-point currency totals are used. Supported amount precision is four decimal places and the persisted amount must fit the database decimal range.

## What this does not do

Personal estimates do not approve work, validate attendance, verify a transferred shift, create an organization payroll statement, mark compensation payable, initiate a transfer, or prove that money was paid. Editing or correcting a personal estimate by recalculating creates a new immutable record; the original remains unchanged.

Overtime, break deductions, partial-month salary proration, tax/statutory deductions, and legal payroll interpretations remain separate policy work and are not inferred by this endpoint.

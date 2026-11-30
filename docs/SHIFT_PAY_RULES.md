# Work-day classification and shift-pay rules

The shift-pay calculator is a configurable domain component. It calculates **additional shift pay only**; it does not calculate base salary, statutory overtime, deductions, or a complete payroll.

## Work-day classification

```dart
const policy = WorkDayPolicy(weeklyDaysOff: {6, 7}); // Saturday and Sunday
```

Date overrides use `YYYY-MM-DD` keys and take precedence over recurring weekly days off. Use `officialHoliday` for an official holiday and `festival` for a festival or special local event. Without an override, dates are classified as a recurring day off or a regular weekday.

This is intentionally not a built-in national holiday calendar: organizations must configure the dates relevant to their location and year.

## Rules

Each `ShiftPayRule` is specific to:
- employment type: `salaried` or `dailyPaid`;
- day category: regular weekday, official holiday, weekly day off, or festival;
- organization-defined shift type (for example morning, night, 12-hour, on-call, or a local shift); the type ID is not limited to a fixed enum.

A rule can optionally scope to a department and/or location. More specific scopes override general rules. Rules can also be scoped to a specific work point (such as a ward, counter, or relief station) and assignment purpose (`regularCoverage`, `breakRelief`, `premiumDuty`, `replacement`, or `other`). This supports cases where a person covers another point while its usual worker takes a break, and where one location pays a fixed premium or differential but another does not. `ShiftPayComponent` labels the configured amount as a shift allowance, premium, differential, break-relief payment, or other component; the amount still comes only from the configured fixed amount or hourly rate. Rules must be configured separately where the policy differs. A scheduled shift and an entitlement to extra pay are separate concepts.

- Set `salaryIncluded: true` or `treatment: ShiftPayTreatment.includedInSalary` when the shift is covered by normal salary and has no additional shift payment. The calculated additional amount is zero.
- Use `treatment: ShiftPayTreatment.compensatoryTime` when a shift (for example, a night shift) substitutes for another shift such as the morning shift instead of generating extra cash pay. Set `compensatesShiftTypeId` and explicitly configure `compensatoryWeekdays` using Monday = 1 through Sunday = 7. The rule applies only on those configured weekdays; it does not assume that every night shift is compensatory or that weekdays always follow the same schedule.
- Use `fixedAmount` for a fixed additional amount per shift, or `hourlyRate` with the actual shift hours. `multiplier` applies to the selected amount.
- If no rule matches, the result has `hasRule == false` and `amount == null`. This means the rule is not configured, not that the shift is unpaid.

## Important payroll boundary

Do not treat this calculator as legal or statutory payroll guidance. Actual rates, eligibility, holiday definitions, overtime, salary inclusion, and rounding must be reviewed and configured by the responsible organization. The engine deliberately does not invent rates or assume one policy fits every department.


## Configurable shift types

Use `ShiftTypeDefinition` to describe the shift types the organization actually uses. Each definition has an organization-defined ID and name, start/end minutes, an overnight flag, and an active flag. The IDs referenced by pay rules are strings, not a closed morning/afternoon/night enum, so new shift types can be added without changing the calculator. For example, a one-hour shift from 12:00–13:00 can be configured as its own shift type. The domain model is present. The current Settings editor selects shift types already present in the canonical roster; it does not yet provide an independent create/edit/persistence workflow for arbitrary `ShiftTypeDefinition` records.


## Lunch break and break-relief defaults

For a brand-new installation with no saved shift templates, the editable template
catalog uses `shift:day` as a **ช่วงพักกลางวัน (lunch break)** from 12:00 to
13:00 with zero working hours and no default rate. The historical ID is retained
to make the default's identity stable. This is a template default, not a payroll
rule and not proof that the break is unpaid under any employment policy.

Users can edit the time and template for each location. If someone covers a work
point while another worker takes a break, record that assignment separately using
`ShiftAssignmentPurpose.breakRelief`, the actual hours, work point, location,
and an explicitly configured `ShiftPayRule` if the organization provides a
break-relief payment. A missing pay rule means “not configured,” not “unpaid.”

The initial catalog is seeded only when the template repository is empty. Existing
saved templates are deliberately not rewritten automatically, because they may
contain user-customized times, rates, locations, or IDs. Existing installations
must review/edit their saved `shift:day` template explicitly; importing or syncing
a roster must not silently change historical assignments.

Shift names such as morning, afternoon, night, and on-call describe scheduling
patterns; they do not independently imply an allowance. Organization-defined
workday, location, employment type, assignment purpose, and pay rules determine
whether additional compensation is configured. Night duty may be configured as
regular coverage or as compensatory time replacing a morning duty.


## Current API and Settings integration (merged implementation; production acceptance open)

- The Settings editor exposes Personal, Organization, and Hybrid source modes; Hybrid priority; currency/precision; and rules scoped by employment classification, work-day category, roster shift type, department, location, work point, and assignment purpose.
- Personal rules are writable by the signed-in user. Organization rules are readable by active members and writable only by owner/admin roles. Server authorization remains authoritative.
- `PUT /api/v1/shift-pay/profile` and `PUT /api/v1/organizations/{organizationId}/shift-pay-rules` require `expected_version`. The server serializes profile creation/update and returns HTTP 409 for stale versions; clients must reload before retrying.
- A compensatory-time rule requires both `compensates_shift_type_id` and at least one explicit `compensatory_weekdays` value (Monday = 1 through Sunday = 7).
- The Settings rule editor configures the calculation engine and immutable calculation snapshots. Organization monthly statements resolve effective-dated employment/compensation profiles and the applicable per-shift rule source under Personal / Organization / Hybrid precedence, preserving selected source and rule versions in the statement snapshot. A calculation preview or private Personal estimate is not an issued or payable organization payroll statement.
- Hourly statement lines require manager-approved actual-hours evidence; daily lines require manager-approved workday units; and per-task lines use manager-accepted task quantities. Transferred hourly, daily, and per-task work remains fail-closed until recipient-side work evidence can be linked and independently verified. Personal estimates use self-reported inputs and are never organization approval.


## Source-reconciled employment, source selection, and calculation behavior (2026-11-30)

This section records the current backend/Dart implementation and separates it from requirements that still need product decisions.

### Employment and compensation are separate dimensions

The current compensation-profile API stores these fields independently:

- `employment_relationship`: required non-empty string (maximum 64 characters); the current API does not constrain it to a closed enum.
- `employment_term`: required non-empty string (maximum 64 characters); the current API does not constrain it to a closed enum.
- `compensation_basis`: one of `monthly_salary`, `hourly`, `daily`, `per_shift`, or `per_task`.
- `payment_frequency`: one of `weekly`, `biweekly`, `twice_monthly`, `monthly`, `per_milestone`, or `custom`.
- `shift_pay_rule_classification`: `salaried` or `dailyPaid`; when omitted, current backend defaults to `salaried` for `monthly_salary` and `dailyPaid` for the other compensation bases.

These dimensions must not be collapsed. For example, a profile may be an independent contractor with a project term and monthly-salary compensation basis; the test suite explicitly verifies that the employment relationship remains `independent_contractor` while rule classification becomes `salaried`.

**Known distinction:** the workforce contract defines three user-facing compensation setup presets: Monthly salary; Hourly/Daily; Per shift/Task. These are not employment relationship types and do not create a contractor-only taxonomy. The current API accepts free-form non-empty `employment_relationship` and `employment_term` strings (maximum 64 characters) and five compensation bases. If a separate three-option contractor-specific relationship/condition selector is required, its exact values and mapping still need an explicit product decision; do not infer them from the three compensation presets.

### Source modes and hybrid resolution

The user's Shift Pay profile mode selects a rule source, not an employment relationship or global application mode:

| Mode | Observed resolution |
|---|---|
| `personal` | Resolve only the signed-in user's personal rules |
| `organization` | Resolve only rules from the selected organization |
| `hybrid` | Resolve one source using explicit selection or configured precedence |

Hybrid priority values are `organizationFirst`, `personalFirst`, and `requireSelection`.

- With `requireSelection`, if both sources have a matching rule, the result is `source_selection_required`, with null source/rule/amount; no candidate amount is exposed.
- If only one source matches and there is no selected-source conflict, that source is selected automatically.
- With `personalFirst` or `organizationFirst`, the first source that matches (or has a top-specificity conflict) is authoritative. A conflict in that selected source is returned as `invalid_rule`; the engine does not silently fall back to the other source.
- An explicit `selected_source` in Hybrid evaluates only that source. It never adds the personal and organization amounts.
- No matching rule returns `no_matching_rule` and `amount: null`; this is unconfigured, not zero/unpaid.

### Rule matching and ambiguity

A rule must match the effective date interval (inclusive), active flag, rule employment classification, day category, shift type and assignment purpose. Optional department, location and work-point dimensions must match when configured.

Specificity score is currently department 4 + location 2 + work point 1. The unique highest-specificity rule is selected. Two or more equally specific highest candidates produce `invalid_rule / ambiguous_rule` and null amount; the engine must not pick the first rule based on insertion order.

Day classification currently applies an explicit date override first, then weekly day-off configuration, then `regularWeekday`. Holiday/festival classifications require configured date overrides; there is no universal national-holiday calendar.

### Amount and snapshot behavior

For a selected rule:
- fixed amount is used when present; otherwise the base is actual hours × hourly rate;
- multiplier defaults to 1;
- PHP rounds to the selected source's configured decimal places using `PHP_ROUND_HALF_UP`;
- currency and decimal precision come from the selected source (organization values for organization rules; personal values for personal rules);
- `includedInSalary` / `salary_included` and `compensatoryTime` can legitimately yield zero cash amount, but they are configured rule treatments and are not the same as `no_matching_rule`.

The backend persists an immutable calculation snapshot with input, selected rule and result snapshots, source/mode, engine version, personal/organization profile versions, idempotency identity and calculation time. When linked to approved assignment evidence, it also binds the work-confirmation, assignment, Schedule ID/generation/fingerprint, employee and roster date. Corrections append links to replacement snapshots; they do not rewrite the original calculation snapshot.

### Versioning and authorization

Personal Shift Pay profile updates require the caller's expected version. Organization rule updates require active owner/admin authorization and the expected organization profile version. Organization compensation terms are also owner/admin-managed and require the employee to be an active organization member. Compensation profiles are effective-dated and versioned; the effective lookup selects the most recent applicable effective date/version.

### Acceptance still required

- Prove exact backend/Dart parity for source selection, conflict precedence, decimal rounding boundaries, floating-point edge cases, date/timezone boundaries and every treatment.
- Add a canonical, product-approved three-option contractor relationship/term taxonomy if that remains a requirement; migrate existing free-form values without data loss.
- Verify issued organization statements, per-shift/per-task/hourly/daily evidence and correction chains end-to-end.
- Verify cross-tenant reads/writes, membership revocation and assignment-bound calculations against live data.

The current implementation is a configurable additional-shift-pay engine and compensation-profile foundation. It is not a statutory payroll engine or a complete employment-contract management system.

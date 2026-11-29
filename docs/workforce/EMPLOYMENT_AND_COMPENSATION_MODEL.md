# Employment relationship and compensation model

- Status: current domain contract; organization work-to-payroll implementation is integrated, while policy and production acceptance remain open
- Baseline: `main` `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1` (2026-11-29)
- Scope: distinguish how a person is engaged, how their compensation is calculated, and when it is paid.
- Compatibility: existing `employment_type` values (`salaried`, `dailyPaid`) remain valid legacy rule selectors until an explicit, tested migration is designed. Do not silently reinterpret historical rules or snapshots.

## 1. Keep three independent dimensions

The product must not combine these concepts into one enum.

### A. Employment relationship / engagement

Describes the legal or operational relationship, not the pay formula. The initial configurable catalogue may include:

- employee;
- independent contractor / freelancer;
- dependent contractor (where the local legal framework recognizes it);
- agency or outsourced worker;
- apprentice / trainee / intern;
- self-employed / business owner.

Employment term describes duration and may include permanent/open-ended, fixed-term, temporary, seasonal, project, apprenticeship, or internship. Work-time arrangement is a separate dimension: full-time, part-time, casual, on-call, variable hours, or job-share. These labels are configurable descriptors, not a legal determination. The real working relationship and applicable local law may override the label in a contract.

### B. Compensation basis

Describes how an amount is earned. Support an extensible catalogue rather than a closed employment-type enum:

| Basis | Meaning | Calculation evidence |
|---|---|---|
| `monthly_salary` | Fixed monthly base salary | Salary period and effective-dated salary terms; not derived from a shift count |
| `hourly` | Amount per eligible hour | Approved actual hours and hourly rate |
| `daily` | Amount per eligible workday | Approved workday and daily rate |
| `per_shift` | Amount for each eligible completed shift | One confirmed assignment / completed shift |
| `per_task` | Amount per accepted task or unit | Accepted task identity and quantity |
| `project_fee` | Fixed or milestone-based project amount | Project/milestone acceptance |
| `commission` | Amount or percentage tied to an agreed base | Verified transaction/sales basis |
| `mixed` | More than one separately itemized basis | Explicit components; no implicit double counting |

The first three user-facing setup presets should be:

1. **Monthly salary** — configure base salary separately; add optional night/holiday/shift premiums only when explicitly configured. A shift being scheduled does not create another base-salary payment.
2. **Hourly / daily** — choose hourly or daily rate, with approved actual hours or workdays as the calculation basis.
3. **Per shift / task** — configure a fixed amount per completed shift or accepted task. Project fees and commission can be enabled as additional components when their evidence and reconciliation rules are implemented.

These are setup presets, not employment classifications. A contractor may be paid hourly, daily, per shift, per task, by project, or by commission. An employee may also have a salary plus separately configured allowances.

### C. Payment frequency

When money is settled is independent of how it is earned:

- weekly;
- every two weeks;
- twice monthly;
- monthly;
- per accepted milestone / deliverable;
- custom period.

Do not infer the pay frequency from employment relationship or compensation basis.

## 2. Keep the existing Shift Pay source modes separate

The existing `personal`, `organization`, and `hybrid` modes describe ownership and precedence of rules. They are not employment types and are not compensation bases.

- Personal: a user owns private rates and rules.
- Organization: authorized organization roles own shared rules.
- Hybrid: the user chooses one applicable source according to the configured precedence; do not add personal and organization amounts for the same assignment.

The three axes must coexist without overloading one another:

`source_mode` + `employment_relationship` + `employment_term` + `work_time_arrangement` + `compensation_basis` + `payment_frequency`.

## 3. Historical implementation boundary (before the organization statement integration)

At this baseline:

- Shift Pay profiles support Personal / Organization / Hybrid rule sources.
- Rules and calculation input currently use the legacy `employment_type` values `salaried` and `dailyPaid`.
- The calculation engine supports a fixed amount per shift or an hourly rate multiplied by supplied hours, with explicit salary-included and compensatory-time treatments.
- Calculation snapshots are immutable calculation records, but are not proof that a shift was worked and are not a payable monthly statement.
- There is not yet a complete server-owned ordinary-assignment confirmation and approval lifecycle for all roster assignments.

Important: `employment_type=salaried` currently acts as a legacy rule-matching category. It must not be mechanically renamed to `monthly_salary` or interpreted as the complete base-salary record. Likewise, `dailyPaid` must not be silently treated as a complete daily-pay implementation without defining actual-work evidence and period rules.

## 3A. Historical working-branch implementation notes (superseded)

The E2E work branch introduces an initial server-owned, append-only employment/compensation profile API:

- Personal profiles are private to the authenticated owner.
- Organization profiles require an active owner/admin membership; staff and outsiders cannot read or write compensation terms.
- Organization employee IDs must belong to an active member in that organization.
- Relationship and employment-term labels remain descriptive, extensible strings; the initial supported calculation-basis catalogue is monthly salary, hourly, daily, per shift, and per task.
- Payment frequency is stored independently from compensation basis.
- Effective dates, immutable version numbers, request hashes, and idempotency keys are persisted. Revisions append a new version instead of overwriting history.
- Legacy employment_type, existing rules, and calculation snapshots are not changed.

The API also exposes an effective-date resolver for a specific employee and date. It scopes personal results to the authenticated owner and organization results to active owner/admin membership, returning the latest effective version or `null` when no terms apply. Feature tests cover latest-version selection and dates before the first effective period.

The working branch now includes an authenticated Flutter settings card for both personal and organization profile creation/history, backed by the shared transaction API client. It exposes separate relationship, employment-term, compensation-basis, and payment-frequency fields, plus currency, amount, and effective date. Organization mode only lists organizations where the authenticated user is an owner/admin, loads active members from the selected organization, and submits the selected organization/member IDs; the server remains authoritative for tenant and role checks. Widget tests cover personal profile creation, manager-scoped organization profile creation, authenticated requests, profile history, and the unconfigured-backend state.

The working branch now also adds a manager-only monthly statement journey in Settings. The server can issue, list, and read immutable organization statements from approved ordinary work confirmations and effective-dated compensation profiles. A correction creates a new linked version with a required reason; the prior statement snapshot remains unchanged. The client displays statement lines, supports the reason-required correction workflow, and copies a CSV representation from the immutable stored snapshot with formula-injection-safe text cells.

The working branch now resolves existing duty-type and assignment dimensions into organization monthly statement lines. The server applies day category, shift type, assignment purpose, department, location, and work point, then resolves Personal / Organization / Hybrid source precedence. If both sources match while priority is `requireSelection`, issuance fails closed; explicit Personal-first and Organization-first priorities are recorded in the immutable line snapshot. Correction versions re-evaluate current evidence and rules without modifying the original statement.

Hourly ordinary-work statements are now supported from employee-submitted actual hours (0.01–24.00, two decimal places) only after independent manager approval. The value is persisted on the confirmation and in its submission audit event, shown in the manager queue, and included in the issued statement. The effective-dated profile amount is the base hourly rate; matched additional rules may contribute premiums. Scheduled shift duration is never substituted for actual hours. Transfers remain fail-closed for hourly compensation until actual-hour evidence can be independently approved for the recipient.

Daily statements are supported using employee-submitted workday units (0.01–1.00) on ordinary work confirmations, independently approved by a manager, and aggregated by employee, effective profile, and date. The daily base amount is multiplied by the approved aggregate; more than one full workday for a date is rejected. Daily recipient transfers remain blocked because recipient-side workday units are not yet independently attested and approved. Per-task statements remain blocked pending accepted task identities and quantities. Break/overtime policy and mid-month salary proration are not configured. The statement API remains organization-only and is not production-accepted or merged.

Therefore Shift Pay E2E remains incomplete. First-run source-mode onboarding, personal-only statement issuance, per-task evidence, break/overtime and salary-proration policies, hourly/daily recipient-transfer policy, offline/sync behavior, live provider acceptance, and deployed-runtime acceptance remain open.

## 3B. Current implementation on main — 2026-11-29

The organization work-to-payroll path is integrated on main. The current data model persists these independent dimensions on versioned compensation profiles:

- `employment_relationship`: extensible descriptive relationship (employee, independent/dependent contractor, agency/platform worker, self-employed, employer/owner-operator, contributing family worker, apprentice/intern, other).
- `employment_term`: duration/engagement term (permanent, fixed-term, temporary, seasonal, project, apprenticeship, internship, other).
- `work_time_arrangement`: full-time, part-time, casual, on-call, variable-hours, job-share, or unspecified. This is not an employment relationship or a contract duration.
- `compensation_basis`: monthly salary, hourly, daily, per shift, or per task in the current statement calculation contract.
- `payment_frequency`: weekly, biweekly, twice monthly, monthly, per milestone, or custom.

The additive `work_time_arrangement` migration defaults existing profiles to `unspecified`; it does not rewrite historical employment terms, rules, or statements. The Flutter Settings form now exposes this dimension separately from relationship and term.

The server issues immutable organization monthly statements from approved ordinary work confirmations and fully verified recipient transfers. It applies effective-dated compensation profiles and Personal / Organization / Hybrid duty-type rule precedence; supports per-shift, hourly actual-hours, daily approved workday units, and manager-accepted task units; and creates reason-required immutable correction versions. CSV/PDF exports are generated from the stored snapshot.

### Remaining policy and acceptance gaps

- Break/overtime and partial-month salary proration require explicit employer-configured policy and evidence. No statutory rate or unpaid break is inferred.
- Personal-only statements remain gated until employee-to-roster identity and independent review are reliable.
- Project fees, commission, revenue/profit share and mixed components remain unavailable until their evidence and reconciliation contracts are implemented.
- Production database locking/concurrency, migration/rollback, backups, deployed-backend exports, live Google-account E2E, and jurisdiction review remain unverified.
- Do not add a new legacy `employment_type` enum for contractor or work-time arrangements; keep the dimensions independent.

## 4. Compatibility and migration rules

1. Preserve every existing profile, rule, schedule, transaction, and calculation snapshot.
2. Keep reading legacy `employment_type` while clients and stored rules are migrated.
3. Introduce explicit, versioned `employment_relationship`, `employment_term`, `work_time_arrangement`, `compensation_basis`, and `payment_frequency` fields only with validation and documented defaults.
4. Do not infer a person's legal status from the selected payment basis.
5. Do not map legacy `salaried` or `dailyPaid` automatically to a new relationship category.
6. If a legacy record cannot be mapped without guessing, retain its legacy value and request an explicit user/admin mapping.
7. New snapshots must record the exact relationship/basis/rule versions used; historical snapshots must remain unchanged.
8. Organization-scoped terms and rates require server-side tenant and role authorization. Personal terms remain private.
9. Use effective dates and immutable versions; editing current terms must not rewrite closed periods.

## 5. Calculation and evidence contract

Only calculate payable amounts from the evidence appropriate to the basis:

- Hourly: approved actual start/end or approved actual hours, timezone, break treatment, and rounding policy.
- Daily: an accepted workday with explicit eligibility and no duplicate day claim.
- Per shift: one unique confirmed/completed assignment; transferred shifts additionally pass the existing recipient-side transaction, event, schedule, and fulfillment checks.
- Per task: one accepted task identity and accepted quantity.
- Project / commission: verified milestone or transaction evidence and a separately defined formula.
- Monthly salary: a salary-period record with effective dates; shift records may add only separately configured premiums.

Keep planned/forecast, self-confirmed, manager-approved, calculated, issued, adjusted, and paid states distinct. A calendar event or scheduled roster row alone is not proof of work. A calculation preview is not an issued statement.

## 6. Statement requirements

A monthly statement must:

- include only eligible, verified work evidence;
- show relationship and compensation basis as descriptive context, not as a legal ruling;
- itemize base salary, per-hour/day/shift/task amounts, allowances, premiums, deductions, and adjustments as separate components when those features are supported;
- show rate source, rule/version, actual inputs, evidence reference, currency, rounding, and result for each line;
- distinguish zero, included-in-salary, compensatory time, not configured, rejected, and unresolved states;
- reconcile totals exactly to eligible line items;
- be idempotent and immutable after issue; corrections create linked adjustment versions with actor, time, and reason;
- enforce owner, organization, and role authorization on reads and writes.

Do not describe this feature as statutory payroll, tax calculation, or a legal employment-status determination.

## 7. Delivery sequence

1. **Domain compatibility:** define versioned value objects/enums and a legacy adapter; add tests proving old payloads and snapshots are unchanged.
2. **Profile and rule persistence:** add relationship, terms, compensation basis, payment frequency, effective dates, and explicit rate/formula fields with safe migrations and tenant tests.
3. **Actual-work evidence:** implement server-owned confirmation/approval for ordinary roster assignments, alongside the existing transferred-shift evidence gate.
4. **Basis-specific calculation:** implement hourly, daily, per-shift, and per-task formulas only when each has authoritative evidence and idempotency.
5. **Statement API:** issue immutable server-owned period statements with line-level evidence, corrections, authorization, and reconciliation.
6. **Flutter journeys:** configure the three starter presets, show missing setup/evidence states, review and approve work, inspect monthly statements, and export the same server-issued data.
7. **Acceptance:** run migration-preservation, legacy compatibility, cross-user/tenant isolation, duplicate prevention, timezone/overnight, historical immutability, and end-to-end tests.

No step may claim the feature complete until the server API, Flutter journey, and evidence-based acceptance tests all pass.

# Three-Mode Shift Pay — Implementation Specification

- Status: organization Shift Pay implementation is integrated on current main; production and policy acceptance remain open
- Related foundations: #181 (Flutter source resolution), #183 (backend persistence), #186 (calculation snapshots), #239 (recipient-side Calendar identity verification), and the subsequent Shift Pay work-to-payroll integration
- Current main: `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1`. Main contains organization work confirmation, verified recipient transfer evidence, effective-dated compensation profiles, Personal / Organization / Hybrid rule resolution in statement lines, immutable monthly statements, correction versions, and CSV/PDF exports.
- Exact-head branch commit `9bb37d3876dffff9134338baef65964fc7dc58b2` (same source tree as main) passed 28/28 checks. Follow-up tenant-isolation and partial-month fail-closed tests passed Laravel CI on `2e925051bc2cfb58e134edeb3f49bd2ab48f90b0`: 180 tests / 1,484 assertions. Follow-up cross-platform checks remain separate and pending.
- Remaining gaps: employer-configurable break/overtime and partial-month salary policy, personal-scope statement identity/reviewer model, and live/deployed production acceptance.
- Existing foundation: `ShiftPayCalculator`, `ShiftPayRule`, `ShiftTypeDefinition`, shift templates

## 1. Product modes

### Personal

- A user owns and edits their own pay profile and shift types.
- Organization membership is not required.
- Personal data is scoped to the signed-in user (or local-only profile where the product's offline mode permits it).
- Personal mode must be available without organization creation, invitation, subscription, or organization API dependency.
- Personal rates are private to that user unless the user explicitly exports/shares them.

### Organization

- An organization owns shared shift-pay rules and shift-type definitions.
- Only authorized roles may create, edit, approve, or publish rules.
- Members may view/use only rules permitted by their organization role.
- Organization identifiers must be enforced at repository/API boundaries; a client-provided ID alone is not authorization.
- A user who is not in an organization cannot enter Organization mode until they join or are invited.

### Hybrid

- A user can maintain personal rules and use an organization rule set.
- The active organization must be selected when the user belongs to more than one.
- The user selects one policy:
  - `organizationFirst`
  - `personalFirst`
  - `requireSelection`
- When both sources match and policy is `requireSelection`, the app must stop and ask the user to choose; it must not calculate a combined total.
- The selected source and matched rule must be visible on every calculation row.
- Never add Personal + Organization pay for the same assignment unless a future, separately specified and explicitly approved component model is introduced.

## 2. Rule definition

Each rule should have:

- stable rule ID and schema version;
- owner/source: personal user ID or organization ID;
- name/description and active state;
- effective-from and optional effective-until dates;
- employment type;
- shift type ID;
- work-day category and date override policy;
- optional department, location, work point, and assignment purpose;
- rate method: fixed per shift, hourly, or multiplier applied to an explicitly defined base;
- amount/rate and currency code;
- decimal precision and rounding mode;
- salary-included or compensatory-time treatment where applicable;
- audit metadata and created/updated version.

The existing calculator's specific scope dimensions should be retained. More-specific rules must resolve deterministically; equal-specificity conflicts must be surfaced as configuration errors rather than resolved by arbitrary iteration order.

## 3. Shift type configuration

Users must be able to create and edit arbitrary shift types, not only fixed morning/afternoon/night enums.

Fields:
- stable ID and display name/code;
- start and end time;
- overnight indicator;
- paid/working hours and break duration;
- active/inactive state;
- optional color and display order.

Validation:
- permit shifts crossing midnight;
- reject invalid or ambiguous times;
- distinguish unpaid break from compensable working time;
- do not infer payment from the shift's name;
- do not rewrite saved templates or historical assignments when a definition changes.

## 4. Calculation lifecycle

1. Identify an assignment and its lifecycle state.
2. Exclude draft/planned assignments from actual-pay totals; forecast may be shown separately.
3. Resolve the selected profile/mode and organization context.
4. Determine the applicable rule set and date-specific work-day classification.
5. Match exactly one rule using deterministic specificity and effective-date logic.
6. Resolve Hybrid precedence/source selection.
7. Calculate from actual hours and configured formula.
8. Apply the selected source's configured decimal precision using the backend's half-up rounding contract.
9. Store an immutable snapshot with all inputs, source, rule version, formula, result, and timestamp.
10. Link the snapshot to the assignment and include it once in the monthly statement.

If no rule matches, return a distinct `notConfigured` state. Do not treat null as zero or as proof that no payment is due.

## 5. Required result states

| State | Meaning | Display |
|---|---|---|
| `calculated` | One rule matched and calculation completed | Amount and source/rule |
| `notConfigured` | No applicable rule | Needs rule setup |
| `sourceSelectionRequired` | Both Hybrid sources match under require-selection | Ask user to select one |
| `includedInSalary` | Shift is covered by base salary | No additional shift pay |
| `compensatoryTime` | Rule grants time off instead of extra cash | Show compensatory entitlement |
| `notActual` | Assignment is planned/draft | Forecast only; exclude from actual total |
| `invalidRule` | Rule configuration conflicts or is invalid | Block calculation and explain |

## 6. Persistence and historical integrity

- Use a versioned serialization format and explicit migrations.
- Store profile mode, organization context, Hybrid policy, rules, shift types, and assignment-level source selection.
- Preserve legacy template rate fields during migration; do not reinterpret or delete them without an explicit migration contract.
- Keep historical calculation snapshots immutable.
- Rule edits affect future calculations by effective date; historical statements remain reproducible.
- Use idempotency keys based on assignment/version/profile/rule context to prevent duplicate totals after retries or sync.
- Define offline conflict resolution and sync behavior before enabling cross-device editing.

## 7. Authorization

- Personal rules: owner-only access by default.
- Organization rules: role-based read/write/approve/export.
- Hybrid: personal source remains private; organization source follows organization permissions.
- Enforce access in the backend/repository layer and test cross-user/cross-organization denial.
- Audit sensitive changes with actor, timestamp, old/new values, and approval state.

## 8. Monthly statement

Every statement must provide:
- period, profile/mode, currency, and generation timestamp;
- assignment-level rows with date, shift, actual hours, department/location/work point;
- selected source, matched rule ID/version, formula inputs, rounding, and amount;
- distinct zero, included-in-salary, compensatory, not-configured, and forecast states;
- totals by shift type and other authorized groupings;
- a reconciliation showing that the statement total equals the sum of eligible assignment rows.

Do not mix forecast assignments with actual totals. Do not claim statutory payroll, tax, or legal overtime compliance.

## 10. Equal-specificity conflict handling — PR #201

- If multiple active rules match the same assignment at the same highest specificity, return a non-payable configuration conflict.
- Do not choose the first rule by list order or database iteration order.
- Return `invalid_rule` / `ambiguous_rule`, sorted conflicting rule IDs and per-source conflict detail.
- Personal and Organization modes block when their selected source conflicts.
- Hybrid `personalFirst` / `organizationFirst` block when the priority source conflicts rather than silently falling through to a lower-priority source.
- Hybrid `requireSelection` reports a rule conflict before source selection; selecting a source must not hide a conflict inside that source.
- No amount is emitted and no rule snapshot is selected for an ambiguous result.

## 9. Acceptance gates

- Personal mode can be configured and used with no organization membership.
- Organization rules are tenant-isolated and role-protected.
- Hybrid precedence works for all three policies and never double-counts.
- Rule matching is deterministic and conflicts are surfaced.
- Overnight, breaks, day categories, holidays, location, department, and work point are tested.
- Missing rule and non-cash treatments are distinct.
- Persistence survives restart and migration without historical data loss.
- Reprocessing the same assignment does not duplicate pay.
- Monthly report totals reconcile exactly to immutable detail rows.

## 11. Monthly statement calculation core — PR #203

- Adds an immutable monthly-period statement builder over canonical Schedule assignments.
- Requires an explicit assignment-confirmation predicate; unconfirmed assignments are listed as non-payable and never enter totals.
- Requires an explicit employment-type resolver; missing employment type is reported and never inferred from employee name or position.
- Records the exact Schedule revision and a deterministic fingerprint of the complete Shift Pay profile/rule set.
- Rejects ambiguous equal-specificity rules, missing rules, missing employment type, unresolved hybrid source selection and duplicate assignment identities from payable totals.
- Uses integer minor units for statement totals after per-line configured rounding.
- Historical statement objects retain their calculated line amounts and profile fingerprint when later profile versions change.

## 12. Historical transfer-to-assignment evidence contract — PR #231 work

> Historical acceptance notes in this section were superseded by the integrated organization work-confirmation and monthly-statement lifecycle in section 13.

- Shift transaction transfer requests can carry optional canonical `shift_type_id` and `location` context, alongside the existing stable `shift_id` and transaction `metadata.schedule_id`.
- The backend persists and returns these fields; the migration is additive and nullable so older clients and historical transactions remain compatible.
- Missing context remains missing. The adapter must not derive a shift type from a display code or guess a location.
- The Flutter shift-transaction composer now sends the roster shift type ID and exact assignment location; the transaction API snapshot exposes schedule metadata.
- `ShiftPayFulfillmentEvidenceMapper` converts only approved/completed, Calendar-synced, actually fulfilled transfer rows with complete schedule/employee/shift/location context. Missing context, missing fulfillment time, unsynced state or unapproved state yields no evidence.
- The statement builder still performs the final exact assignment comparison and shift-end check. Persisted monthly statements, repository/API storage and statement UI remain open.

Acceptance still open:

- The builder is not yet connected to a persisted statement repository, backend API or monthly statement UI.
- The repository does not yet contain a confirmed-assignment lifecycle contract that this builder can consume; callers must supply the confirmation predicate.
- Employee currently exposes no persisted employment/payment mode. The existing calculator enum has salaried and dailyPaid; the previously discussed third contractor mode has no retrievable exact definition and must not be guessed.
- Backend authorization, organization ownership, statement retention/export and read-back verification remain unimplemented.


## 13. Current acceptance checkpoint — 2026-11-29

The organization Shift Pay work-to-payroll lifecycle is integrated on main at `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1`. This section supersedes the earlier working-branch and PR #231 acceptance notes above; they remain as historical traceability only.

### Implemented on current main
- The Settings rule editor now configures Personal / Organization / Hybrid source modes, Hybrid priority, currency/precision, and per-shift/day/dimension rules using current roster shift types. Personal and organization rule writes require `expected_version`; organization writes additionally serialize on the organization row and re-check owner/admin membership in the same transaction. Stale writes return 409 rather than silently overwriting newer rules.

- Employment relationship, employment term, work-time arrangement, compensation basis, payment frequency, and legacy employment classification are persisted separately in versioned Personal / Organization profiles. Work-time arrangement supports full-time, part-time, casual, on-call, variable-hours, job-share, and unspecified without overloading the employment-term field.
- Settings UI supports personal profile management and owner/admin-authorized organization profile management, with active organization-member selection and idempotent writes.
- The organization work-confirmation API resolves a member's assignment against the live canonical Schedule, accepts submissions only after shift end, and requires independent owner/admin review. Approval, rejection, and audit events are persisted.
- The monthly statement API issues organization-scoped immutable snapshots from approved work confirmations and eligible full-month salary profiles. Corrections create new immutable versions with a required reason and idempotency protection.
- Recipient-side transferred shifts are included only when all transaction legs are completed, the exact recipient account recorded fulfillment after shift end, the recipient remains an active organization member, the Google Calendar event has verified identity/Sync ID/ETag/fingerprint, and the creator-owned source Schedule fingerprint is still current. A matching ordinary confirmation is deduplicated.
- Statement exports include formula-safe UTF-8 CSV and Thai-capable PDF generated from the stored snapshot. These files are informational payroll summaries, not signed payroll documents or proof of bank transfer.
- Statement issuance now takes transaction/transfer, source Schedule, participant/membership, event and mapping row locks while reconciling transferred evidence, so concurrent fulfillment, verification, membership changes, or Schedule writes cannot silently race the snapshot. Production database concurrency acceptance is still required.

### Remaining acceptance — do not infer completion from green CI

- Break/overtime policy and partial-month salary proration are not implemented. Define configurable employer-owned policy fields and evidence first; do not assume statutory rates or infer breaks from scheduled shift duration.
- Personal-scope work confirmation and monthly statements remain gated until an authenticated employee-to-roster identity binding and independent reviewer model exist.
- Production database locking/concurrency, migration/rollback, backups/restore, deployed-backend statement issuance, real Google-account verification, export behavior on supported production platforms, and locale/legal policy review remain unverified.
- The existing legacy employment classification contract remains `salaried` / `dailyPaid`. Do not invent a third enum value; employment relationship and compensation basis remain separate extensible dimensions.
- Exact-head CI and post-merge main CI must be re-fetched independently. A green branch does not prove production readiness.

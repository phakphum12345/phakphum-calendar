# Domain rules and data-model reconciliation — 2026-11-30

**Repository:** `phakphum12345/phakphum-calendar`  
**Compared source baseline:** `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`  
**Purpose:** reconcile root business/data documents against current Flutter domain models and detailed roster, transaction and shift-pay contracts.  
**Status:** audit and conflict register; not a claim that every domain rule has been accepted or implemented.

## 1. Executive findings

1. Root `BUSINESS_RULES.md` contains useful legacy examples, but its category/time/color tables are not a safe universal catalog. The app must support organization-defined shift types and location-specific profiles; unknown mappings remain unresolved.
2. Root `DATA_MODEL.md` labels `ShiftRecord` as proposed, while a class with the listed core identity/relationship fields already exists. It is still not the canonical schedule aggregate: the current schedule aggregate uses `Employee`, `ShiftType` and `ShiftAssignment` separately.
3. The repository has two representations with different responsibilities: imported roster evidence (`ShiftRecord` and parser provenance models) and canonical editable schedule assignments. Their mapping and persistence boundary must be explicit; do not flatten or replace either prematurely.
4. Color is source/display metadata and can be ambiguous. Lavender is explicitly shared by “major exchange” and “give shift away” in the root business rules; therefore color alone cannot determine transaction type, ownership, actual worker, pay or Calendar action.
5. A direct conflict exists around night-shift rest: root business rules describe OFF/restricted morning as a warning unless confirmed, while README user guidance describes automatic OFF event creation for 00:00–08:00 shifts. The product contract must remain configurable and the conflict must be resolved against actual code and tests before either behavior is called canonical.
6. Shift transaction projection is separate from source schedule mutation. The projector applies only approved/completed transactions to an effective schedule and leaves the imported source unchanged. A transaction's Calendar sync is not proof of work fulfillment.
7. Shift pay is additional shift pay, not complete payroll. Missing matching rules mean “not configured” (amount null), not automatically zero or unpaid. Work confirmation and statement evidence are separate gates.

## 2. Evidence reviewed

| Evidence | Observed contract | Consequence |
|---|---|---|
| `lib/core/models/shift_record.dart` | Contains spreadsheetId, sheetId, sourceCell, date, category, period, start/end, originalOwner, actualWorker, optional transfer endpoints, relationship type, status, color, rawValue, syncId and warnings. | Root DATA_MODEL overlaps this legacy/interchange shape; it is not merely hypothetical. |
| `lib/domain/entities/employee.dart` | Employee has stable ID/code, names/aliases, department, position and active flag. | Identity resolution must use stable identity/aliases with ambiguity review; display name is not a unique key. |
| `lib/domain/entities/shift_type.dart` | ShiftType has ID/code/name/color, start/end Duration and workingHours; isNightShift is derived from start/end. | Shift type is configurable data; do not assume one universal category/time enum. |
| `lib/domain/entities/shift_assignment.dart` | Assignment references Employee and ShiftType, with optional remark and location. | Canonical assignment entity does not itself carry all source provenance or transaction lifecycle fields. |
| `lib/features/shift_exchange/application/shift_transaction_schedule_projector.dart` | Projects approved/completed transaction transfers onto an effective schedule; source remains unchanged; projection is idempotent and warns on unresolved identity/slot conflicts. | Keep imported source schedule and effective schedule distinct. |
| `lib/features/shift_exchange/infrastructure/shift_transaction_api_client.dart` | Transaction snapshot contains mode/type/status/syncStatus/version/participants/transfers/timeline/calendar mappings. | Transaction is a first-class lifecycle record, not a color or calendar event. |
| `backend/app/Services/ShiftTransactions/ShiftTransactionService.php` | Supports personal/organization transaction modes and give_up/exchange/exchange_and_return; requires two participants and one or two transfer legs. | Transaction mode is not ShiftPayMode; do not conflate the two. |
| `lib/domain/services/shift_pay_profile.dart` | Defines personal/organization/hybrid pay-rule source, organization ID, precedence and exact-one-source resolution. | Hybrid applies to pay-rule source only. |
| `docs/SHIFT_PAY_RULES.md` | Calculator covers additional shift pay only; rules are configurable; no match means amount null/hasRule false. | No invented zero/unpaid default; not a full payroll engine. |
| `docs/workforce/SHIFT_PAY_LIFECYCLE.md` | Planned calculation is not work proof; approved work confirmation, canonical assignment matching, fulfillment evidence and issued statement gates are distinct. | Preserve evidence chain and immutable statement/correction history. |
| `docs/ROSTER_PARSER_RELIABILITY_SPEC.md` | Section-level parsing and failure isolation; original coordinates immutable; valid sections may proceed if another is blocked. | No worksheet-wide/global lock for a section-local defect. |

## 3. Rule-by-rule disposition

### 3.1 Shift categories and time mappings

The root table contains Portable, IPD, CT-IPD, CT-ER, ER, GEN and 14th-floor examples. Treat these as a **legacy example profile only**.

- A new organization/workbook must not inherit these mappings without explicit configuration or confirmed profile selection.
- Shift definitions need stable IDs, user-facing code/name, local start/end, overnight semantics, working-hours/break treatment, effective dates and optional department/location scope.
- Unknown or conflicting time mappings must remain unresolved and block only the unsafe assignment/section affected by that ambiguity.
- Overnight behavior must use a declared roster timezone and explicit local-date semantics; ambient device/server timezone is not an authoritative roster policy.
- The README and root business table must not be treated as a universal legal/payroll standard.

**Disposition:** retain legacy values as examples; move universal policy to configurable shift definitions and profile-specific acceptance fixtures.

### 3.2 Colors and relationships

The root color table is not a normalized color standard. It describes workbook-specific semantic hints and even records a collision: Lavender is used for both major exchange and give-away. A source cell's color may be preserved as evidence and shown to reviewers, but it is not sufficient authority for:

- original owner or actual worker;
- give-up/receive/exchange transaction type;
- whether a shift was accepted, approved or fulfilled;
- whether an assignment is payable;
- whether a Calendar event should be created/deleted.

Use explicit relationship/transaction records and user-confirmed mappings. If a color rule is profile-specific, store its source/profile/version and retain the raw color value.

**Disposition:** color = metadata/evidence + optional profile hint; domain state = explicit structured data.

### 3.3 Relationship lifecycle

The legacy `ShiftRelationshipType` values are `own`, `other`, `received`, `givenAway`, `majorExchange`, `clinicExchange`, `borrowedFree`, `borrowedPaid`, `unknown`. The backend transaction service currently names transaction types `give_up`, `exchange`, `exchange_and_return`, and supports personal/organization transaction scope.

These are different dimensions:
- relationship classification describes the meaning of an imported roster cell;
- transaction type describes an action/request lifecycle;
- transaction status describes the state of that action;
- effective assignment describes the current worker after approved transfers;
- fulfillment evidence describes whether the agreed work was actually performed.

Do not collapse these into one enum or infer a backend transaction from a parsed cell alone.

**Disposition:** keep source relationship metadata separate from server-backed transaction records and effective schedule projection.

### 3.4 Night shift and OFF/rest behavior

**Conflict DOC-D01:** root `BUSINESS_RULES.md` says night-to-morning OFF is a validation warning in v1.0 unless a confirmed rule requires an OFF event. The README installation/user guide describes an OFF event automatically created for a 00:00–08:00 night shift from 08:00–16:00 on the same day.

Do not choose either behavior by documentation precedence alone. The correct product behavior depends on the configured shift profile, roster timezone, local labor/rest policy and current implementation/tests.

**Interim safe rule:** represent rest/restriction as a configurable validation/policy result; do not create a synthetic shift or Calendar event without an explicit rule and reviewable evidence. Do not label a rest interval as paid/unpaid without a configured compensation rule.

**Evidence required:** locate the exact implementation and tests for OFF generation, date boundary, overlap handling and profile scoping; then update both documents to one consistent contract.

### 3.5 Calendar identity and synchronization

The legacy `DATA_MODEL.md` suggests a deterministic sync identity composed from spreadsheet/sheet/sourceCell/date/category/period. The shift transaction projector uses a different canonical assignment identity based on schedule/date/employee/shift. These identifiers serve different purposes:

- source-cell identity identifies the imported evidence;
- canonical assignment identity identifies a normalized schedule slot;
- transaction transfer identity identifies a transfer leg;
- provider event identity identifies a managed external Calendar event.

Do not reuse one ID for all layers. Maintain explicit mappings and versioning between them. Calendar sync is a projection and does not fulfill a transaction.

### 3.6 Shift pay and employment

The calculator supports additional shift pay only. Rule matching is configurable by employment type, day category, shift type, and optional department/location/work point/assignment purpose/effective dates. Equal-ranked overlapping rules are conflicts, not “first match wins”.

- no matching rule = not configured (amount null), not unpaid;
- salary included and compensatory time are explicit treatments;
- personal/organization/hybrid are pay-rule source modes;
- employment relationship, compensation basis and payment frequency are independent dimensions;
- work confirmation, transaction fulfillment and statement issuance are separate evidence gates.

**Disposition:** use `docs/SHIFT_PAY_RULES.md`, `docs/workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md`, `docs/workforce/RULE_CONFLICT_AND_PRECEDENCE_POLICY.md` and `docs/workforce/SHIFT_PAY_LIFECYCLE.md` as detailed domain owners. Root `BUSINESS_RULES.md` must not define pay entitlements.

## 4. Data-model reconciliation

| Concept | Current representation observed | Root DATA_MODEL disposition |
|---|---|---|
| Imported roster record | `ShiftRecord` in `lib/core/models/shift_record.dart` | Existing legacy/interchange model; keep status accurate. |
| Person identity | `Employee` + `Department` | Separate canonical entity; aliases aid matching but ambiguous names require review. |
| Shift definition | `ShiftType` | Configurable domain object; root category strings are not a closed enum. |
| Schedule assignment | `ShiftAssignment` | Canonical editable schedule link; lacks full source and transaction provenance itself. |
| Import provenance | Grid/monthly section parser, provenance JSON codec and import journal models | Preserve separately and link by stable source/assignment IDs. |
| Effective schedule | Shift transaction projector | Derived projection from source schedule + approved/completed transaction ledger. |
| Transaction lifecycle | Backend transaction records, participants, transfer legs, append-only events, provider mappings | Separate aggregate with authorization/version/idempotency/fulfillment. |
| Pay calculation | ShiftPayProfile + calculator + immutable snapshots/work confirmation/statement | Separate compensation evidence chain. |

**Required modeling direction:** preserve the distinction between source evidence, canonical schedule, transaction ledger, effective schedule, pay calculation and provider projection. Any future unification must be additive, migration-safe and backed by a complete mapping table and round-trip tests. Do not delete either model merely because fields overlap.

## 5. Conflict register

| ID | Conflict | Safe resolution | Evidence still needed |
|---|---|---|---|
| DOC-D01 | OFF/rest behavior differs between root Business Rules and README. | Configurable profile policy; no silent synthetic OFF until implementation and policy verified. | Exact OFF-generation code/tests and timezone cases. |
| DOC-D02 | Root DATA_MODEL says proposed while matching ShiftRecord class exists. | Mark it legacy/interchange model; document canonical schedule aggregate separately. | Complete serialization/storage paths and migration inventory. |
| DOC-D03 | Root category/time examples look universal but are hospital/profile-specific. | Label as legacy examples; require profile or explicit user confirmation. | Original workbook and approved hospital profile. |
| DOC-D04 | Color semantics are ambiguous and collide. | Preserve raw color as metadata; use explicit transaction/relationship state. | Source profile/version and user-confirmed mapping. |
| DOC-D05 | Several IDs are needed for source cell, schedule assignment, transfer and Calendar event. | Maintain distinct IDs and explicit mapping contracts. | Cross-system identity contract and reconciliation tests. |
| DOC-D06 | Imported relationship and server transaction lifecycle are not the same state. | Keep imported classification separate from transaction aggregate/status. | End-to-end mapping and UI review evidence. |
| DOC-D07 | Shift-pay calculator is additional pay, not payroll. | Explicitly state scope; never infer base salary/statutory overtime. | Remaining policy and legal review for each deployment jurisdiction. |
| DOC-D08 | Three user-facing compensation setup presets can be confused with employment relationship types; relationship/term remain free-form strings. | Keep the presets (monthly salary; hourly/daily; per shift/task) separate from relationship, term, compensation basis and payment frequency. | Decide whether a separate contractor-specific three-option selector is required; if so, approve values, migration mapping and compatibility tests. |

## 6. Acceptance criteria for DOC-04

- [x] Inspect root business/data documents and core roster/pay/transaction models.
- [x] Identify the legacy ShiftRecord vs canonical schedule aggregate distinction.
- [x] Identify color ambiguity and mode-dimension conflation.
- [x] Record OFF/rest behavior conflict without guessing.
- [ ] Trace OFF/rest generation through implementation and focused tests.
- [ ] Verify original X-OPD and PORTABLE workbooks; Markdown transcription alone is not source acceptance.
- [ ] Verify source-cell → canonical assignment → transaction transfer → Calendar event identity mapping.
- [ ] Verify every shift-time/color rule against user-approved profile fixtures.
- [ ] Refresh requirement traceability after all above evidence exists.

## 7. Related canonical references

- [Business Rules](../../BUSINESS_RULES.md)
- [Data Model](../../DATA_MODEL.md)
- [Roster parser reliability](../ROSTER_PARSER_RELIABILITY_SPEC.md)
- [Roster provenance and reconciliation](../ROSTER_PROVENANCE_AND_RECONCILIATION.md)
- [Shift transactions and timeline](../ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md)
- [Shift pay rules](../SHIFT_PAY_RULES.md)
- [Employment and compensation model](../workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md)
- [Rule conflict and precedence](../workforce/RULE_CONFLICT_AND_PRECEDENCE_POLICY.md)
- [Shift-pay lifecycle](../workforce/SHIFT_PAY_LIFECYCLE.md)

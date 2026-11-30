# Product scope and operating modes

- Status: canonical product-scope contract; capability status below is an evidence snapshot, not a release claim.
- Reviewed: 2026-11-30
- Repository baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`
- Product name used by the current repository README: **Phakphum Calendar** (also titled “Shift Tools — Phakphum Calendar”).
- Audience: individuals managing personal rosters and organizations coordinating people, schedules, shift transactions and compensation.

## 1. Product mission

Help people import, understand, review, manage and reconcile real-world work rosters without forcing their source spreadsheets, department structures, shift vocabulary, employment arrangements or pay policies into a fixed template.

The product must prefer correct, explainable and recoverable roster outcomes over apparently successful automation. A partially imported result with precise diagnostics is safer than a plausible but incorrectly assigned roster.

## 2. Product boundaries

The product has five connected capability areas:

1. **Roster and calendar:** import source schedules; preserve source evidence; validate dates, people, departments and shifts; review and edit normalized assignments; maintain schedule history; optionally synchronize confirmed events to external calendars.
2. **Workforce and organization:** manage organization membership, roles, departments and shared policy within an explicitly authorized tenant.
3. **Shift transactions:** represent give-up, receive, exchange and exchange-and-return as domain transactions with lifecycle and fulfillment evidence. A calendar event alone is not proof that a transaction was fulfilled.
4. **Workforce compensation:** configure compensation basis, rule ownership, work confirmation, calculation evidence, statements and corrections without conflating these concepts.
5. **Assistance and operations:** provide explainable local/remote assistance, notifications, audit history, backup/recovery and platform-specific delivery only where each capability is implemented and verified.

The app is not the authoritative legal decision-maker for employment status, a payroll bank/payment processor, or a replacement for the source workbook. Legal labels and compensation rules must remain configurable and must not be inferred from a person's job title or contractor label.

## 3. Separate the three dimensions that were previously conflated

### 3.1 Workspace and data ownership

- **Personal workspace:** an individual's schedules, settings and private rules. It must remain useful without joining an organization or connecting an external provider for core local workflows.
- **Organization workspace:** schedules, workforce records and shared rules owned by an organization. Every read/write must be scoped to an organization and authorized role. Membership removal must revoke access without deleting historical business records.
- **Linked personal and organization context:** a user may work with both personal and organization-owned information, but every record and action must retain its owner and tenant context. The UI must make the active context visible and must not silently copy data between scopes.

These are product/workspace concepts. The existence of organization APIs and personal local workflows does not prove that a single global “Personal / Organization / Hybrid” application-mode selector is implemented. Do not describe such a selector as shipped until its UI, state persistence, authorization and end-to-end acceptance are verified.

### 3.2 Shift-pay rule source mode

The code defines `ShiftPayMode { personal, organization, hybrid }` in `lib/domain/services/shift_pay_profile.dart`. This enum describes **which source supplies shift-pay rules**, not employment type, payment frequency or a global workspace mode.

- **Personal:** use rules owned by the user.
- **Organization:** use rules belonging to the selected organization; an organization ID is required.
- **Hybrid:** resolve one applicable source using the configured precedence: organization-first, personal-first or require-selection.

For one assignment, resolve exactly one rule source. Never add personal and organization amounts together implicitly. A selected source must be visible in the calculation evidence. Organization rules must be tied to the exact authorized organization ID.

### 3.3 Employment and compensation

Keep these independent:

- **Engagement relationship:** employee, independent contractor/freelancer, agency/outsourced worker, trainee, self-employed or other configurable relationship descriptors.
- **Compensation basis:** monthly salary, hourly, daily, per shift, per task, project/milestone, commission or an explicitly itemized mix.
- **Payment frequency:** weekly, biweekly, twice monthly, monthly, milestone-based or custom.

The three user-facing setup presets in the employment contract (monthly salary; hourly/daily; per shift/task) are configuration conveniences, not legal employment classifications. They do not replace the independent rule-source modes above. See [Employment relationship and compensation model](../workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md).

## 4. Primary users and jobs to be done

| User | Job to be done | Required safeguards |
|---|---|---|
| Individual roster owner | Import or enter a roster, correct it, view calendar/history and configure private shift-pay rules | Private data isolation, source provenance, explicit review, export/backup |
| Organization owner/admin | Create organization context, manage membership/roles and shared policies | Tenant authorization, protected ownership, auditable membership changes |
| Organization member/staff | View and act only on records permitted by assigned role | Server-side authorization; no trust in client-side visibility |
| Roster reviewer/approver | Resolve parser diagnostics and approve proposed schedule changes | Source-linked evidence, localized correction, preview and explicit approval |
| Workforce/pay administrator | Confirm work, calculate pay and issue/correct statements | Confirmed work evidence, rule version, immutable issued snapshots and correction trail |
| User connecting Google services | Select source spreadsheets and synchronize approved calendar changes | Least-privilege OAuth, consent, preview, idempotency and recoverable sync |

A person may occupy more than one role, but role permissions must be evaluated for the current organization and action.

## 5. Core product journeys

### 5.1 Import and maintain a roster

1. Choose a local workbook/delimited file or an authorized Google source.
2. Select the relevant workbook/sheet/period when required.
3. Scan source structure and preserve workbook, sheet, row, column, cell, raw value, formatting and source fingerprint where available.
4. Discover date headers and validate the full relevant date structure before assigning people or shifts.
5. Show parse results, confidence, warnings, errors and unresolved mappings.
6. Allow correction of the smallest ambiguous scope; do not discard unrelated valid sections.
7. Review normalized assignments and conflicts.
8. Explicitly confirm the import or schedule change.
9. Persist with revision/concurrency protection and retain source/review evidence.
10. Reopen, compare, recover or export without silently overwriting user decisions.

A blank date column remains an explicit source column with provenance. It is not a date to infer, and it must not be silently dropped if doing so would shift adjacent data. A malformed X-OPD section must not globally lock the roster or prevent a valid PORTABLE/other section from being parsed and edited.

### 5.2 Review and synchronize calendar changes

1. Select the authorized calendar/account and source schedule.
2. Compute a diff against managed events and durable sync history.
3. Present additions, updates, deletions, unchanged items and conflicts.
4. Require explicit confirmation before external writes.
5. Use stable event identity and idempotent operations.
6. Record each operation outcome and recover partial failures.
7. Preserve schedule overrides and transaction state across later sync/re-import.

Google Calendar is a projection of confirmed schedule facts, not the source of truth for roster ownership or transaction fulfillment.

### 5.3 Manage organization and workforce

1. Authenticate the user.
2. Create an organization or submit/join through the supported membership workflow.
3. Assign an authorized role; never allow the client to grant itself access.
4. Select organization and department context explicitly.
5. Manage members and policy under tenant scope.
6. Retain membership and audit history when a member is deactivated.

A successful sign-in does not imply organization membership or admin permission.

### 5.4 Confirm work and manage compensation

1. Configure engagement relationship, compensation basis and payment frequency separately.
2. Configure personal and/or organization rule sources.
3. Resolve Hybrid precedence for each eligible assignment.
4. Confirm actual work with evidence; a planned roster alone is not proof of completed work.
5. Calculate from the applicable rule version and approved evidence.
6. Review and issue statements.
7. Correct issued results through append-only correction history; do not rewrite the historical calculation silently.

### 5.5 Use AI and automation

AI may explain, classify, compare or propose mappings and actions. It must label evidence versus inference, show uncertainty, respect privacy and tenant boundaries, and require normal user confirmation and authorization before mutation. AI must never bypass parser validation, schedule approval, pay confirmation or calendar preview.

## 6. Capability status at the reviewed baseline

The following statuses are intentionally conservative and summarize the repository's dated work index and inspected source paths. They are not a substitute for exact-head tests or real-provider acceptance.

| Capability | Evidence found | Product status | Acceptance still required |
|---|---|---|---|
| Personal roster workflow | Flutter import, schedule, parser and local repository modules; README describes local file and manual workflows | Implemented foundation; end-to-end acceptance partial | Real user workbooks, multi-department and 6+ month schedules, data recovery and usability |
| Organization membership | Laravel organization controller/routes, membership migrations and Flutter admin gateway/UI | Implemented foundation; production acceptance partial | Ordinary-user OAuth, tenant isolation, role-denial tests and live deployment |
| Personal/Organization/Hybrid shift-pay source modes | `ShiftPayProfile`, source ownership and precedence resolution | Domain implementation exists; complete user journey not established by this review | UI selection, persisted configuration, backend parity, audit evidence and end-to-end calculation tests |
| Flexible engagement and compensation basis | Workforce docs and employment-profile API/controller/migrations | Contract and partial implementation | Full configurable catalog, legacy compatibility, policy validation and all-mode acceptance |
| Schedule import provenance/review | XLSX/grid scanner, review workflow, provenance codecs and journal integration | Implemented foundation; source-workbook acceptance partial | Original X-OPD/PORTABLE workbooks, mixed-validity section tests and round-trip evidence |
| Calendar sync | Google services, sync workflow and durable history modules | Implemented foundation; live provider acceptance partial | Real OAuth, invalid-token recovery, partial failures, override preservation and deployed backend |
| Shift transactions | Give-up/exchange workflows and backend/API evidence | Domain foundation exists; lifecycle integrations partial | Receive/exchange edge cases, recipient-side fulfillment and persisted history |
| Shift-pay statements | Personal estimate/statement and organization statement APIs and UI modules | Partial implementation | CSV/PDF export, corrections UI, real operational period and concurrency acceptance |
| AI assistance | Local analyzer/topic-answer foundations and provider contracts | Partial; no claim of production AI runtime | Authenticated provider runtime, consent, privacy, prompt-injection controls and citations |
| Notifications | Web Push/outbox code and tests | Partial; operational delivery unverified | Real secrets, scheduler/worker, browser/device delivery and preferences |
| Production release | CI workflows and platform documentation | Build/deployment evidence must be checked per SHA; not a blanket release claim | Pages deployed SHA, clean install tests, signed platform packages and operational acceptance |

## 7. Non-negotiable product invariants

1. Source spreadsheets are read-only unless a separate, explicit write-back feature is designed and approved.
2. Preserve source workbook/sheet/row/column/cell/raw value and source revision/fingerprint evidence.
3. Validate date headers before assigning people or shifts.
4. Never guess ambiguous date, person, department, shift, owner, actual worker, payment status or transaction status.
5. A section-local import failure must not block unrelated valid sections.
6. Preserve user settings, overrides and confirmed transactions across re-import and re-sync.
7. Give-up, receive, exchange and exchange-and-return are distinct domain operations with explicit actors, counterparties, effective assignments and lifecycle states.
8. Calendar sync alone is not fulfillment of a shift transaction.
9. A planned assignment is not proof of completed work or payable compensation.
10. Resolve exactly one pay-rule source for an assignment unless a separately approved, itemized mixed-compensation rule explicitly says otherwise.
11. Missing configuration is unknown/unconfigured, not automatically zero, unpaid or free.
12. Every organization-owned read/write is tenant-scoped and server-authorized.
13. External writes require preview, explicit confirmation, idempotency and auditable outcomes.
14. AI suggestions never bypass normal validation, authorization or confirmation.
15. A visible UI control is not evidence that the capability works.
16. PASS, FAIL, PENDING, SKIPPED and UNKNOWN remain distinct; only verified required acceptance can establish completion.

## 8. Out of scope unless separately specified

- Legal classification of an individual's employment relationship.
- Automatic payroll disbursement or banking settlement.
- Silent editing of source workbooks or external calendars.
- Automatic acceptance of ambiguous parser/AI output.
- Global locking of all roster data because one section is malformed.
- Treating an unsigned artifact or successful build job as an installable production release.

## 9. Change control

Changes to product identity, workspace ownership, transaction semantics, compensation dimensions, privacy boundaries or external-write behavior require an update to this contract and, where architecture or compatibility changes, an accepted ADR. Update the requirement traceability and relevant tests in the same delivery.


# User-Configurable Platform — Product and Architecture Specification

**Repository:** `phakphum12345/phakphum-calendar`
**Baseline:** `main@c257b88a3dca9679aad6a4b366e669ae7f43bb60` (2026-12-14)
**Status:** Normative target specification; implementation and operational acceptance remain evidence-gated.

## 1. Product objective

Make the application configurable by its authorized users and deploying organizations without requiring source-code changes for ordinary policy, roster, shift, compensation, workflow, display, integration, and operational choices.

The application may provide editable starter defaults and detect source structure automatically. Defaults and inferred suggestions are never authoritative user policy. A user-confirmed configuration is durable and must not be silently changed by imports, analyzers, app upgrades, background jobs, or another configuration scope.

This specification extends existing application boundaries. It does not authorize a parallel schedule store, duplicate rules engine, duplicate Shift Pay engine, or public direct access to internal processing services.

## 2. Non-negotiable invariants

1. **User ownership:** authorized users own their confirmed configuration within a clearly defined scope.
2. **Durability:** confirmed settings survive restart, reinstall/re-authentication where server-backed, device changes, imports, and application upgrades.
3. **No silent mutation:** only an authorized, explicit user action may create a new effective configuration revision. Automated analysis can suggest changes but cannot overwrite confirmed values.
4. **Immutable history:** revisions are append-only; corrections create a new revision. Historical calculations and closed statements retain their original snapshots.
5. **Effective dating:** each revision has an effective interval/time zone and deterministic treatment of retroactive changes.
6. **Concurrency safety:** updates use expected-version/CAS semantics; stale writes return a conflict and require reload/review.
7. **Scope isolation:** personal, organization, site, department, team, source/profile, contract, and event scopes are distinct where supported. No cross-tenant leakage.
8. **Explainability:** every resolved value exposes its source, scope, revision, precedence, and evidence.
9. **Fail closed:** ambiguous or missing semantics, times, authorization, or calculation inputs are not guessed and cannot proceed to unsafe sync/payment.
10. **Compatibility:** migrations preserve existing local data, IDs, schedules, overrides, snapshots, and API contracts.
11. **Separation of concerns:** UI is a control surface; parsing, evaluation, calculation, reconciliation, sync and monitoring run in domain/application/backend services.
12. **Operational truth:** CI success is not proof of deployed Laravel, live Google Calendar, notifications, device install, or real user acceptance.

## 3. Configuration coverage

All configurable capabilities must be inventoried and mapped to a persisted schema, API, UI, permission, audit event, tests, and operational acceptance.

- Organization structure: organizations, sites, departments, units, work points, teams, memberships and role/permission assignments.
- People and employment: employee identity, position, employment type, contract, effective dates, availability and work restrictions.
- Roster sources: file/provider types, source identity, worksheets, regions, headers, date axes, employee axes, shift labels, source aliases, locale and date conventions.
- Shift definitions: user-defined codes, names, aliases, categories, start/end, overnight behavior, work hours, color, location, calendar mapping, reminders and active/archive state.
- Work policies: assignment constraints, staffing coverage, limits, rest periods, overlaps, holidays, exceptions, approvals, substitutions, give/receive/exchange and cancellation.
- Compensation: employment modes, fixed/per-shift/hourly rates, premiums, differentials, overtime, holiday treatment, salary inclusion, compensatory time, deductions, rounding, currency, eligibility and pay periods.
- Fulfillment: actual start/end, evidence requirements, attestation, reviewer/approver chain, correction and dispute handling.
- Calendar: provider/account/calendar selection, event format, colors, reminders, time zone, conflict policy, sync mode, delete/update rules and retry policy.
- Workflow and notifications: configurable stages, authorized actors, escalation, deadlines, channels, templates, quiet hours and delivery policy.
- UX: locale, date/time format, calendar view, columns, filters, sorting, density, accessibility and personal display preferences.
- Integration and operations: API/provider credentials in secret stores, endpoint capabilities, retention, backup, restore, monitoring and deployment health.

The list is extensible; it must not become a hard-coded taxonomy that blocks new user-defined values.

## 4. Scope and precedence

The effective configuration resolver must support only scopes that have a concrete owner, authorization boundary, persistence model and deterministic precedence. Target scopes:

1. safe built-in fallback defaults;
2. user preferences;
3. organization policy;
4. site/unit/department/team policy;
5. employment contract or individual agreement;
6. selected roster profile/source mapping;
7. per-assignment override.

Not every setting applies to every scope. Each setting declares its allowed scopes and precedence explicitly. Conflicting equally-specific rules produce a reviewable conflict; list order or last-write-wins is not an acceptable resolution strategy. The UI must show the winning rule and all relevant candidates.

## 5. Roster import and shift semantics

The source reader extracts evidence first: source text/value, source coordinates, sheet/region, merge/header structure, dates, people labels, shift labels, formats and confidence. It may propose starter shift labels and mappings to reduce manual work.

- The reader must not require a fixed template, clinic, department, code, date range, month, year, orientation, or number of shifts.
- A detected label is not automatically a canonical shift or a complete time definition.
- Users can define, rename, alias, combine, split, scope, archive and map shift labels.
- Mapping identity includes scope and source context. The same label may mean different shifts in different departments, sources, contracts or effective periods.
- Confirmed mappings are persisted and reused only when their scope/context and semantic fingerprint still match.
- Changed or conflicting source evidence creates a suggestion/review item, never a silent rewrite.
- Preserve original input, worksheet/page/region, coordinates and provenance through review, canonical conversion, journal, schedule and audit.
- Never infer missing dates, people, times, or shift semantics. Ambiguous entries remain blocked from canonical schedule commit and Calendar sync until resolved.

## 6. Shift and compensation as connected but separately versioned policies

A user may configure a shift and its default compensation together in the UI, but shift semantics and compensation rules remain separate versioned domain records with explicit references. This avoids changing shift times when pay rates change, or rewriting pay history when shift display details change.

Compensation rules must support personal, organization and hybrid modes already represented by the application. Extend existing Shift Pay services and APIs rather than introducing a second calculation engine. Rules include employment type, shift type, day category, purpose, department/location/work point, effective interval, treatment, amount/rate/multiplier, currency and precision where applicable.

- The calculation response identifies the selected source, rule ID, profile versions and conflict candidates.
- Calculation snapshots preserve input, selected rule and result.
- Work-confirmation and approval evidence gate payable statements according to existing lifecycle policy.
- A changed rate applies only to its declared effective period. Closed/paid statements remain immutable; corrections use explicit adjustment records and audit.
- Example values in UI or tests are demonstration data only, never employer defaults or legal advice.

## 7. Persistence, API and audit contract

Prefer Laravel as the authoritative shared store for organization-scoped and cross-device configuration. Local-only preferences must be explicitly labeled and must not masquerade as shared configuration.

For every persisted configuration aggregate, define:
- stable ID and tenant/owner scope;
- schema version and migration path;
- current revision/version and expected-version write;
- created/updated actor and timestamps;
- effective-from/effective-to and authoritative time zone where relevant;
- immutable revision/change event;
- read-after-write verification;
- export/import format and compatibility validation;
- archive/deactivation behavior that preserves historical references;
- permission checks and tenant-isolation tests.

Writes must be transactional and idempotent where retried. Do not hard-delete configuration referenced by schedules, snapshots or statements. A rollback is a new revision restoring prior values, not erasure of history.

## 8. UI requirements

Provide a conventional project control center, not a collection of parser internals or AI controls on the main calendar screen. Organize user-facing configuration by domain (organization, roster and shifts, employment and compensation, workflows, calendar and integrations, display, security and audit).

The control center must provide:
- search, filters, clear ownership/scope labels and effective status;
- create/edit/duplicate/archive actions subject to permissions;
- preview/simulation and affected-record analysis before applying a change;
- explicit confirmation for high-impact changes;
- revision history, comparison and rollback;
- clear states for local-only, backend-synced, pending, conflict, invalid and unavailable;
- responsive, accessible layouts and no inert controls.

The import review should present detected shift labels as a short initial setup step, then let the user define mappings without exposing unnecessary technical complexity.

## 9. Background engines

Configuration must be consumed consistently by:
- source/evidence extraction and roster parsing;
- shift/alias resolution and canonical schedule conversion;
- schedule generation and validation;
- give/receive/exchange transactions;
- work confirmation and approval;
- Shift Pay calculation, estimates, statements and reconciliation;
- Calendar preview, sync, recovery and read-back;
- notifications, reports, exports, audit and operational monitoring.

Each engine must accept an explicit resolved configuration snapshot, not read mutable UI state or silently consult unrelated global preferences during a long-running operation.

## 10. Required quality and acceptance

- Unit/property tests for schema validation, precedence, scope, aliases, conflicts, effective dates, versioning and deterministic resolution.
- Laravel feature tests for authorization, tenant isolation, transactional writes, stale-version conflicts, audit, read-back, migration and MySQL behavior.
- Flutter tests for configuration editor, source review, accessibility, offline/conflict states and account switching.
- E2E: define a new shift label from an imported source; save time and compensation; restart and sign in on another device; re-import a changed source; verify the confirmed mapping/rate remains unchanged; explicitly revise it; verify history and future-only effective date; confirm a shift; approve fulfillment; calculate and close a statement; verify the historical amount remains unchanged; preview and sync Calendar; verify provider read-back.
- Security tests: cross-tenant access, privilege escalation, stale writes, secrets exposure, audit tampering and unsafe export/import.
- Operational tests: clean installation, migrations, backups, restore drills, background worker recovery, monitoring and rollback.
- Separate CI evidence from authorized production acceptance for Laravel, Google OAuth/Calendar, notifications, deployed web, and clean-device installation.

## 11. Existing foundations observed on main (not yet a complete gap verdict)

- Shift templates already model code/name/short name, times, color, working hours, location, calendar ID, reminders, rate and active state. Their current Flutter repository uses SharedPreferences; cross-device authoritative persistence is not established by that repository.
- Roster template catalog has explicit personal/clinic/unit/department/organization scope concepts and source/semantic fingerprints, but its current infrastructure repository is device-local SharedPreferences.
- Laravel already has organization memberships and shift policies, personal/organization Shift Pay profiles with version fields, effective-dated compensation rules, calculation snapshots, corrections, work confirmations, statements and audit-related infrastructure.
- Shift Pay calculation already resolves personal/organization/hybrid sources and detects ambiguous matches. Reuse this foundation.
- Current source-label resolver still requires exact matching against configured template code/name/short name; source-aware, scope-aware alias semantics need a targeted gap audit and implementation.
- Existing import, schedule journal, Calendar sync ledger, organization and documentation backup/recovery code must be reviewed and extended rather than duplicated.
- A separate Python roster evidence service is proposed in Draft PR #378. It is an evidence extractor only; it must not own semantics, canonical schedules, configuration, approvals, compensation or Calendar writes.

These observations are a starting inventory, not a claim that the listed paths are complete or production-accepted.

## 12. Dependency-ordered work packages

| ID | Package | Required result | Dependencies |
|---|---|---|---|
| CFG-00 | Reconcile baseline | Current source/API/schema/test/PR inventory and requirement traceability | none |
| CFG-01 | Configuration domain contract | Shared schema, scope/precedence, immutable revision, effective date and conflict contract | CFG-00 |
| CFG-02 | Laravel configuration persistence | Authorized tenant-scoped APIs, migrations, CAS, audit, read-back and MySQL tests | CFG-01 |
| CFG-03 | Shift catalog and semantic aliases | Persistent user-defined shifts, source-aware aliases, context matching and review UX | CFG-02 |
| CFG-04 | Roster profile persistence | Move/bridge device-local roster catalogs to authorized shared persistence with migration and offline behavior | CFG-02 |
| CFG-05 | Unified policy resolver | Deterministic scope/precedence and explainable resolution consumed by existing engines | CFG-02 |
| CFG-06 | Compensation integration | Connect shift configuration workflow to existing Shift Pay profiles/snapshots without merging domain histories | CFG-02, CFG-05 |
| CFG-07 | Control center UX | User-facing configuration management, simulation, history and rollback | CFG-02 through CFG-06 |
| CFG-08 | Workflow and integration coverage | Extend policies for approvals, Calendar, notifications, reports and integration settings | CFG-05 |
| CFG-09 | Migration and compatibility | Preserve existing local profiles, templates, schedules, IDs, pay snapshots and statements | CFG-02 through CFG-08 |
| CFG-10 | Full operational acceptance | E2E, security, multi-user/MySQL, deployment, restore and live provider acceptance | CFG-03 through CFG-09 |

A package is not complete because its document exists or its CI is green. Completion requires source changes, exact-head tests, read-back and the relevant runtime acceptance evidence.

## 13. Delivery protocol

Use the project's continuous E2E failure loop: DETECT → COLLECT LOGS → ROOT CAUSE → DEPENDENCY/BLAST-RADIUS ANALYSIS → BATCH FIX → REGRESSION TEST → COMMIT → EXACT-SHA VALIDATION → REPEAT.

- Start each batch from the latest verified main and inspect open PRs for overlapping work.
- Keep related implementation slices in dependency order and make PRs reviewable.
- Never weaken tests to hide a product limitation.
- Never merge with failing, pending, missing or unknown required checks.
- Reconcile after merge and verify the actual main SHA and post-merge workflows.
- Keep production-only blockers explicit; do not invent secrets, organization policies or provider acceptance.

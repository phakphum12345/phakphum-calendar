# Documentation Reconciliation — Baseline Audit

**Audit date:** 2026-11-30  
**Repository:** `phakphum12345/phakphum-calendar`  
**Audited base:** `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8` (`main`)  
**Status:** BASELINE RECORDED — full reconciliation remains in progress.

## 1. Purpose

Establish a repository-backed starting point for reconciling product requirements, architecture, business rules, data contracts, protocols, tests, and release evidence before broad feature implementation continues.

This document is an audit checkpoint, not a claim that the project or its documentation is complete.

## 2. Repository inventory snapshot

The recursive Git tree at the audited main commit contained:

- 1,152 tracked file entries.
- 207 Markdown/MDX files.
- 30 top-level Markdown documents.
- Documentation spread across `docs/`, `docs/adr/`, product, platform, quality, operations, identity, Google integration, workforce, wiki, backend, workflow, and AI-support directories.

The authoritative tree is the audited commit above. Counts are a snapshot and must be refreshed when the base commit changes.

## 3. Findings requiring reconciliation

### 3.1 Status documents are not synchronized to the same repository snapshot

- `IMPLEMENTATION_STATUS.md` identifies its current snapshot as 2026-11-25 and records main SHA `aed2f1177bdfc85f6ff53bb200116812a51bd9e3`.
- The audited main SHA is 2026-11-30 `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- `REQUIREMENTS_TRACEABILITY.md` identifies its review date as 2026-11-27 and snapshot `68ef85361c2d08e2970160a36475592010d908f7`.

These files are useful historical evidence but must not be presented as the current repository status until refreshed against the exact audited main commit and its source/tests.

### 3.2 Multiple documents describe overlapping project-level authority

The repository contains several project-level sources with overlapping scopes, including:

- `PROJECT_CONSTITUTION.md`
- `MASTER_PLAN.md`
- `ROADMAP.md`
- `ARCHITECTURE.md`
- `SDD.md`
- `docs/wiki/ARCHITECTURE.md`
- `docs/SCE_3_0_SYSTEM_DESIGN.md`
- `docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md`

The existing `DOCUMENTATION_INDEX.md` already establishes a useful rule: update an existing canonical document instead of creating another overlapping document. The reconciliation must define the authority and scope of each existing source rather than create a competing master plan.

### 3.3 Product identity and architecture language needs a consistency pass

The root documents use names such as “Shift Tools”, “SCE”, and “Phakphum Calendar” in different contexts. Some documents describe an intended architecture or proposed model, while the live repository contains multiple application and backend components.

The documentation must distinguish:
- product name and internal codename;
- current implemented architecture;
- target architecture;
- legacy architecture and migration status;
- proposals that have not been accepted or implemented.

A proposal or diagram is not evidence of implementation.

### 3.4 Business rules and data model must be reconciled with current source

`BUSINESS_RULES.md` documents shift categories, time mappings, colors, and relationship rules. `DATA_MODEL.md` labels its fields as proposed. These documents must be checked against current domain models, persistence, serialization, API contracts, and tests before being treated as authoritative.

In particular, no documentation or implementation may infer a shift transaction state from color alone, invent a date for an ambiguous source column, or let one malformed roster section disable unrelated valid sections.

### 3.5 Existing safety principles should be preserved and expanded

`PROJECT_CONSTITUTION.md` already establishes accuracy, human confirmation, source protection, traceability, separation of concerns, stable identity, and safe failure. Reconciliation should preserve these principles and connect each one to concrete requirements, implementation boundaries, and acceptance tests.

## 4. Canonical documentation authority (proposed for review)

Until a more complete authority map is accepted, use this provisional hierarchy:

1. Current source code, migrations, and executable configuration establish what is implemented.
2. Tests establish verified behavior only for the cases they actually exercise.
3. Accepted ADRs establish architectural decisions and their rationale.
4. Product requirements and approved business rules establish intended behavior.
5. Protocol/API/data contracts establish interoperability and compatibility boundaries.
6. Exact-head CI, security, integration, and release evidence establish delivery status.
7. Roadmaps and historical audits provide planning/history, not proof of completion.

If sources conflict, record the conflict and resolve it explicitly. Do not silently choose whichever document is newest or easiest to edit.

## 5. Reconciliation work packages

| ID | Work package | Required output | Exit criteria |
|---|---|---|---|
| DOC-01 | Complete documentation inventory | Path, owner/scope, status, canonical target, last verified commit | Every Markdown/MDX document classified |
| DOC-02 | Authority and conflict map | Canonical source map and conflict register | Every overlapping project-level topic has one authority |
| DOC-03 | Product requirements | User workflows, roles, permissions, acceptance criteria | Requirements are testable and traceable |
| DOC-04 | Domain/business rules | Roster, dates, shifts, transactions, pay, organizations | Rules match approved product behavior and source evidence |
| DOC-05 | Architecture and ADRs | Current/target architecture, boundaries, dependency map | No proposal is represented as implemented |
| DOC-06 | Protocol and data contracts | Import, provenance, persistence, API, sync, error contracts | Compatibility and failure behavior are explicit |
| DOC-07 | Security/privacy | Threat model, scopes, tenancy, retention, audit | Security controls map to implementation and tests |
| DOC-08 | UX and accessibility | Screen inventory, states, responsive behavior, accessibility | Critical user journeys have acceptance coverage |
| DOC-09 | Quality and release | Test matrix, CI policy, deployment and rollback criteria | Every release gate has exact evidence requirements |
| DOC-10 | Status and traceability refresh | Current-main implementation map and requirement matrix | Every requirement is IMPLEMENTED, PARTIAL, MISSING, BLOCKED, or NOT VERIFIED with evidence |

## 6. Mandatory rules for protocol and roster-import documentation

The roster protocol must explicitly define:

- source workbook, sheet, row, column, cell, and raw-value provenance;
- date-header parsing and date-first validation before assigning people;
- blank date columns as preserved source structure, not dates to infer or columns to discard;
- duplicate, missing, invalid, out-of-order, and unresolved date diagnostics;
- section-level failure isolation, so a malformed X-OPD section cannot prevent a valid PORTABLE or other department section from being parsed and used;
- stable source coordinates through normalization and assignment extraction;
- explicit user review for ambiguous mappings;
- round-trip evidence from source cells to parsed records and displayed assignments;
- regression fixtures and acceptance tests for multi-section and multi-month schedules.

A parser may block unsafe assignments within an affected section. It must not globally lock the roster or disable unrelated valid sections unless an explicitly documented whole-file integrity failure makes that unavoidable.

## 7. Research and external references

Research is required where repository evidence is insufficient or a design depends on evolving external behavior. Prefer primary sources and record the access/review date, applicable version, decision, and repository impact.

Initial primary references reviewed on 2026-11-30:

- Flutter architecture guide: https://docs.flutter.dev/app-architecture/guide
- Flutter architecture recommendations: https://docs.flutter.dev/app-architecture/recommendations
- Google Calendar API incremental synchronization: https://developers.google.com/workspace/calendar/api/guides/sync

These references are inputs to design review, not automatic mandates. Flutter's architecture guidance explicitly treats recommendations as adaptable to the application's requirements. Google Calendar's sync guidance requires persisting sync tokens, handling pagination, and responding to invalidated tokens (HTTP 410) with a full resynchronization strategy; the repository's implementation must be inspected before claiming conformance.

Research areas to cover as relevant include OAuth/OIDC and Google authorization, Calendar and Sheets API semantics, Flutter/Dart support, database concurrency and migrations, API versioning, web push, security/privacy, accessibility, file format parsing, and CI/release platform constraints.

## 8. Definition of done for documentation reconciliation

Documentation reconciliation is complete only when:

1. All 207 Markdown/MDX files in the audited snapshot have a classification and disposition.
2. Conflicting and stale claims are resolved or explicitly marked historical.
3. Each requirement has a stable identifier and links to implementation, tests, and acceptance evidence.
4. Each protocol has schemas, invariants, error behavior, compatibility rules, and representative fixtures.
5. External research has primary-source citations and recorded design decisions.
6. The documentation index points to the canonical sources without duplicate competing specifications.
7. A fresh audit against the resulting commit confirms the documents match the repository.
8. No implementation or release is declared complete solely because documentation was written.

## 9. Immediate next actions

1. Finish DOC-01 by enumerating and classifying every Markdown/MDX path.
2. Build DOC-02 conflict/authority map from all project-level and feature-level documents.
3. Refresh implementation and traceability status from current source, migrations, tests, and exact-head CI.
4. Only then finalize the master requirements and protocol specifications for implementation planning.

The source/test traceability checkpoint is maintained in [REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md](REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md). It records current-main evidence separately from PR-branch checks and marks unimplemented/partial features without treating documentation or test presence as completion.

## 10. Evidence limitations

This baseline is a first-pass repository/document review. It does not claim that every document's full body, every source file, every migration, or every test has already been audited. It does not claim the original X-OPD workbook has been validated; the current PR fixture is explicitly based on a Markdown transcription. Those items remain open until inspected directly.


## 8. Protocol contract package — DOC-06

**Added in this reconciliation branch:** `docs/protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md`.

The package records observed route and service boundaries for roster import, canonical schedule revision/CAS, shift transactions, shift-pay calculation, Google identity/Calendar synchronization, API errors/idempotency/request correlation, and backup/restore. Follow-up source reconciliation added the exact observed transaction transition matrix, API identity/tenant authorization matrix, request-ID/error behavior and backup/restore evidence boundaries. Exhaustive transaction transition/concurrency tests, production OAuth, live provider acceptance, cross-feature request-ID propagation, complete cloud backup/full application restore and original X-OPD workbook acceptance remain pending. It does not add endpoints or claim end-to-end feature completion.

**Validation rule:** documentation CI success validates the documentation change only. Protocol acceptance still requires the code/test/provider evidence listed in the protocol acceptance matrix.

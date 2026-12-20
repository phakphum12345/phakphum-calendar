# Documentation Index

This file is the central map of project documentation. Prefer updating an existing canonical document over creating another document with overlapping scope.

## Documentation governance and reconciliation

- [Documentation reconciliation baseline audit (2026-11-30)](docs/governance/DOCUMENTATION_RECONCILIATION_BASELINE_2026-11-30.md) — repository inventory snapshot, stale/overlapping source findings, provisional authority hierarchy, work packages, and acceptance criteria. This is an audit checkpoint, not a completion claim.
- [Markdown/MDX inventory and authority map](docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md) — 247-file current path inventory (188 under docs/, 59 elsewhere) with historical 207/221/236 snapshots retained; canonical owners and conflicts remain under DOC-02 review in Issue #475. Full content-to-code verification remains in progress.
- [Requirement-to-source and test traceability matrix (2026-11-30)](docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md) — product-critical requirements linked to source, tests, status and remaining acceptance.
- [Domain rules and data-model reconciliation (2026-11-30)](docs/governance/DOMAIN_RULES_RECONCILIATION_2026-11-30.md) — compares legacy shift rules and data models against current roster, transaction and shift-pay implementation; records unresolved conflicts without guessing.


## Live repository audit entry points — 2026-12-20

- Current verified main baseline at this checkpoint: `main@61cd0df448203e004bc33e9edd651f0a1eb991c6` (DISKPATH refresh after PR #486 merge). Refresh this SHA after each subsequent merge.
- Current Markdown/MDX tree: 247 files (188 in `docs/`, 59 elsewhere). The path inventory is current; body-level authority and requirement traceability remain in progress.
- [Master Work Index](docs/REMAINING_WORK_INDEX.md) is the live status, dependency and external-blocker register.
- [Delivery status](docs/DELIVERY_STATUS.md) records exact-head CI and post-merge evidence separately from installation/provider/production acceptance.
- [Markdown/MDX inventory and authority map](docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md) contains the historical 207/221/236 snapshots and the current 2026-12-20 tree delta; historical counts are not current.
- [Requirement-to-source/test traceability](docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md) remains a historical baseline with a new live reconciliation checkpoint; row-by-row code/test/CI/acceptance revalidation is still open.
- [Project Work Breakdown and Dependency Map](docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md) is the canonical task/dependency registry.
- [E2E completion protocol](docs/engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md) defines continuous parallel implementation, root-cause CI recovery, external research escalation, exact-head merge gates and post-merge verification.
- [Google Calendar API synchronization guide](https://developers.google.com/workspace/calendar/api/guides/sync) and [ETag conditional modification guide](https://developers.google.com/workspace/calendar/api/guides/version-resources) are primary references for sync-token persistence, deletion propagation and conditional writes.
- Open workstreams: #358, #417–#427, #448, #457, #459–#461 and #475 (DOC-02). Merged documentation slices: #474, #476–#485. Merged implementation/test slices: #471–#473 and #486. Active PR: #487 (embedded XLSX OCR evidence Journal read-back; exact-head CI pending). PR #488 is the current DOC-C09 completeness follow-up. Re-fetch exact heads and checks before status claims.
- [API security and authorization matrix](docs/domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md) has a live 2026-12-20 source addendum; the dated body remains historical until route-by-route acceptance is complete.

Historical audit documents remain available; do not treat their old SHA, PR count, branch count, or CI results as current status. The 2026-07-24 Project Audit and 2026-11-22 End-to-End Repository Audit are historical snapshots; their banners point to live work and delivery indexes.


## Project overview and status

- [Master execution roadmap — seven work packages (2026-11-28)](docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md) — dated execution snapshot based on its recorded November 2026 SHA; historical checkpoint and dependency plan, not live status.


- [README](README.md) — user installation, setup and usage.
- [Roadmap](ROADMAP.md) — package-level engineering scope and acceptance criteria; not the live backlog or current status.
- [Implementation status](IMPLEMENTATION_STATUS.md) — historical audit snapshot dated 2026-11-25; not current repository status.
- [Requirements traceability](REQUIREMENTS_TRACEABILITY.md) — historical snapshot dated 2026-11-27; current requirement/source/test reconciliation is in the governance traceability matrix with a live addendum.
- [Delivery status and merge policy](docs/DELIVERY_STATUS.md) — delivery gates and evidence policy.
- [Integration status](docs/INTEGRATION_STATUS.md) — integration progress.
- [Historical project audit](docs/PROJECT_AUDIT.md) — audit snapshot dated 2026-07-24; not current status.

## Architecture and engineering

- [Project architecture](docs/wiki/ARCHITECTURE.md)
- [Coding standards](docs/wiki/CODING_STANDARDS.md)
- [Contribution guide](docs/wiki/CONTRIBUTING.md)
- [Architecture Decision Records](docs/adr/) — accepted decisions and their rationale.
- [SCE 3.0 system design](docs/SCE_3_0_SYSTEM_DESIGN.md) — historical product/system design reference, not current source architecture.
- [SCE 3.0 implementation map](docs/SCE_3_0_IMPLEMENTATION_MAP.md) — historical migration snapshot; validate against current source/tests.

## Protocols and integration contracts

- [Integration protocols and state-machine contracts](docs/protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md) — import, schedule revision/CAS, shift transactions, shift pay, Google identity/Calendar, API errors/idempotency/correlation and recovery. Evidence labels separate observed implementation from target requirements.
- [API and integration contracts](docs/API_AND_INTEGRATION_CONTRACTS.md) — integration boundaries and API change process.

## Calendar, roster import and synchronization

- [Calendar preview and sync](docs/CALENDAR_PREVIEW_AND_SYNC.md)
- [Synchronization reliability](docs/SYNC_RELIABILITY.md)
- [Durable history and resume](docs/DURABLE_HISTORY_AND_RESUME.md)
- [Google setup](docs/GOOGLE_SETUP.md)
- [Google integration function-level acceptance matrix](docs/google/GOOGLE_FUNCTION_ACCEPTANCE_MATRIX.md) — per-operation implementation, code-test and live-provider acceptance.
- [Platform support](docs/PLATFORM_SUPPORT.md)
- [End-to-end roster and sync completion plan (2026-11-26)](docs/END_TO_END_SYNC_COMPLETION_PLAN_2026-11-26.md)

These documents collectively cover the calendar engine and synchronization topics; a second `CALENDAR_ENGINE.md` or `SYNCHRONIZATION.md` is not created to avoid duplicate guidance.

## Timeline and shift management

- [Shift transaction calendar-sync E2E](docs/SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md)
- [Shift pay rules](docs/SHIFT_PAY_RULES.md)
- [Flexible workforce requirements](docs/flexible-workforce/REQUIREMENTS.md)
- [Flexible workforce traceability matrix](docs/flexible-workforce/TRACEABILITY_MATRIX.md)
- [Timeline archive implementation](lib/services/timeline_archive_service.dart)
- [Roster revision reader](lib/services/roster_revision_service.dart)
- [Roster timeline generator](lib/services/roster_timeline_generator.dart)

The timeline services and shift documents above are the current implementation references. A separate `TIMELINE_DOCUMENTATION.md` or `SHIFT_MANAGEMENT.md` should be added only if a genuinely uncovered workflow is documented.

## Backend API and database

- [Organization member management](docs/ORGANIZATION_MEMBER_MANAGEMENT.md)
- [Backend README](backend/README.md)
- [Backend security notes](SECURITY.md)
- [API documentation](backend/API_DOCUMENTATION.md)
- [Documentation Library API v1](docs/api/DOCUMENTATION_LIBRARY_API_V1.md)
- [Database schema](backend/DATABASE_SCHEMA.md)
- [API routes](backend/routes/api.php)
- [Database migrations](backend/database/migrations/)

The Laravel migrations are the source of truth for schema structure; update the schema document whenever a migration changes.

## Security and privacy

- [Security and privacy guide](docs/wiki/SECURITY_AND_PRIVACY.md)
- [Backend security notes](SECURITY.md)
- [Composer dependency lockfile](backend/composer.lock)
- [Authentication middleware](backend/app/Http/Middleware/AuthenticateGoogleAccount.php)

## Testing, CI and release

- [Testing guide](docs/wiki/TESTING_GUIDE.md)
- [CI auto-detection](docs/CI_AUTO_DETECTION.md)
- [Release process](docs/wiki/RELEASE_PROCESS.md)
- [GitHub Actions workflows](.github/workflows/)
- [GitHub Actions runs](https://github.com/phakphum12345/phakphum-calendar/actions)
- [Delivery status](docs/DELIVERY_STATUS.md)

## Canonical-source rule

When documentation and implementation disagree, use this order:

1. Current source code and database migrations.
2. Tests that exercise the current behavior.
3. Exact-head CI and post-merge evidence.
4. Current implementation/status documents.
5. Historical audits and older planning documents.

Do not infer that a feature works merely because it appears in a roadmap or design document.

## Universal Roster Intelligence and Grid Import

- [Universal Roster Intelligence master plan](docs/UNIVERSAL_ROSTER_INTELLIGENCE_MASTER_PLAN.md)
- [Roster intelligence capability matrix](docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md)
- [RI-02 — Native source fidelity](docs/RI-02_NATIVE_SOURCE_FIDELITY.md) — original-source fidelity and merged-range/OOXML evidence acceptance.
- [RI-03 — Context semantics](docs/RI-03_CONTEXT_SEMANTICS.md) — date, person, department and region isolation acceptance.
- [RI-04 — Review UX](docs/RI-04_REVIEW_UX.md) — accessible, responsive review and explicit confirmation acceptance.
- [Implementation boundary audit](docs/IMPLEMENTATION_BOUNDARY_AUDIT_2026-11-24.md)
- [Module catalog](docs/MODULE_CATALOG.md)
- [Parser reliability specification](docs/ROSTER_PARSER_RELIABILITY_SPEC.md)
- [Roster provenance and reconciliation](docs/ROSTER_PROVENANCE_AND_RECONCILIATION.md)
- [Grid import review workflow](docs/GRID_IMPORT_REVIEW_WORKFLOW.md)
- [Grid import recovery and concurrency](docs/GRID_IMPORT_RECOVERY_AND_CONCURRENCY.md)
- [Schedule persistence writer inventory](docs/SCHEDULE_PERSISTENCE_WRITER_INVENTORY.md)
- [Conditional Schedule persistence ADR](docs/adr/CONDITIONAL_SCHEDULE_PERSISTENCE_AND_JOURNAL_DISCOVERY.md)
- [Schedule CAS prototype](tool/schedule_cas_spike/README.md)
- [API and integration contracts](docs/API_AND_INTEGRATION_CONTRACTS.md)
- [Universal Generator specification](docs/UNIVERSAL_GENERATOR_SPEC.md)
- [Schedule generation review and commit](docs/SCHEDULE_GENERATION_REVIEW_AND_COMMIT.md)
- [Testing and release acceptance](docs/TESTING_AND_RELEASE_ACCEPTANCE.md)


## Product contracts

- [Product scope and operating modes](docs/product/PRODUCT_SCOPE_AND_USER_MODES.md) — product mission, Personal/Organization/Hybrid boundaries, and core invariants.
- [Documentation library and Markdown import specification](docs/product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md) — authenticated personal/organization Markdown library, managed folder tree, safe preview, revisions, audit and scoped backup/restore implemented in PRs #257–#261; offline conflict handling, staged restore preview, chunked backup and full disaster recovery remain open.
- [User journeys and capability boundaries](docs/product/USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md) — end-to-end user journeys and permission/failure states.


## Domain contracts

- [Domain rules and lifecycle contract](docs/domain/DOMAIN_RULES_AND_LIFECYCLES.md) — evidence-backed schedule, transaction, shift-pay, API/security and Calendar lifecycle rules.
- [Shift transaction lifecycle and transition matrix (2026-11-30)](docs/domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md) — exact observed transaction status, sync, verification, fulfillment and authorization transitions from the current Laravel implementation; production acceptance gaps remain explicit.
- [API identity, authorization and tenant-isolation matrix (2026-11-30)](docs/domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md) — Google ID-token checks, public/authenticated route groups, organization role guards, owner/tenant scoping and security acceptance gaps.
- [Backup, restore and recovery evidence matrix (2026-11-30)](docs/domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md) — distinguishes local Timeline persistence, Drive revision restore, monthly file copies and the still-missing full backup/restore system.
- [API error and request-correlation contract (2026-11-30)](docs/protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md) — observed request ID transport, diagnostics redaction, current error-shape differences and target normalized API errors.

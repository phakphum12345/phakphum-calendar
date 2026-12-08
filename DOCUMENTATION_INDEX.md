# Documentation Index

This file is the central map of project documentation. Prefer updating an existing canonical document over creating another document with overlapping scope.

## Documentation governance and reconciliation

- [Documentation reconciliation baseline audit (2026-11-30)](docs/governance/DOCUMENTATION_RECONCILIATION_BASELINE_2026-11-30.md) — repository inventory snapshot, stale/overlapping source findings, provisional authority hierarchy, work packages, and acceptance criteria. This is an audit checkpoint, not a completion claim.
- [Markdown/MDX inventory and authority map](docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md) — 207-file historical baseline plus a 2026-12-01 addendum for the current 221-file tree; provisional canonical owners and conflict records. Full content-to-code verification remains in progress.
- [Requirement-to-source and test traceability matrix (2026-11-30)](docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md) — product-critical requirements linked to source, tests, status and remaining acceptance.
- [Domain rules and data-model reconciliation (2026-11-30)](docs/governance/DOMAIN_RULES_RECONCILIATION_2026-11-30.md) — compares legacy shift rules and data models against current roster, transaction and shift-pay implementation; records unresolved conflicts without guessing.

## Live repository audit entry points — 2026-12-06

- Current production baseline: `main@919a370c6242eeda6ac71bb83a610709a459b3c4` (historical baseline; verify current main before acting).
- [Master Work Index](docs/REMAINING_WORK_INDEX.md) is the live status and external-blocker register.
- [Project Work Breakdown and Dependency Map](docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md) is the canonical task/dependency registry.
- [Branch Reference Inventory](docs/governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md) records the historical branch snapshot; branch-tip ancestry classification remains incomplete.
- [E2E completion protocol](docs/engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md) defines evidence and closure gates.
- [Roster parser reliability specification](docs/ROSTER_PARSER_RELIABILITY_SPEC.md), [Grid import review workflow](docs/GRID_IMPORT_REVIEW_WORKFLOW.md), [Roster capability matrix](docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md), and [Roster Import & Context Intelligence Specification](docs/ROSTER_IMPORT_CONTEXT_INTELLIGENCE_SPEC.md) record complementary import contracts and acceptance boundaries.

Historical audit documents remain available; do not treat their old SHA, PR count, branch count, or CI results as current status.

## Project overview and status

- [Master execution roadmap — seven work packages (2026-11-28)](docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md) — acceptance criteria, dependencies, blockers, and evidence-based progress log.
- [README](README.md) — user installation, setup and usage.
- [Roadmap](ROADMAP.md) — planned product direction.
- [Implementation status](IMPLEMENTATION_STATUS.md) — current repository inventory and open gaps.
- [Requirements traceability](REQUIREMENTS_TRACEABILITY.md) — requirement-to-code/test evidence map.
- [Delivery status and merge policy](docs/DELIVERY_STATUS.md) — delivery gates and evidence policy.
- [Integration status](docs/INTEGRATION_STATUS.md) — integration progress.
- [Historical project audit](docs/PROJECT_AUDIT.md) — historical snapshot; not current status.

## Architecture and engineering

- [Project architecture](docs/wiki/ARCHITECTURE.md)
- [Coding standards](docs/wiki/CODING_STANDARDS.md)
- [Contribution guide](docs/wiki/CONTRIBUTING.md)
- [Architecture Decision Records](docs/adr/) — accepted decisions and their rationale.
- [SCE 3.0 system design](docs/SCE_3_0_SYSTEM_DESIGN.md)
- [SCE 3.0 implementation map](docs/SCE_3_0_IMPLEMENTATION_MAP.md)

## Protocols and integration contracts

- [Integration protocols and state-machine contracts](docs/protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md)
- [API and integration contracts](docs/API_AND_INTEGRATION_CONTRACTS.md)

## Calendar, roster import and synchronization

- [Calendar preview and sync](docs/CALENDAR_PREVIEW_AND_SYNC.md)
- [Synchronization reliability](docs/SYNC_RELIABILITY.md)
- [Durable history and resume](docs/DURABLE_HISTORY_AND_RESUME.md)
- [Google setup](docs/GOOGLE_SETUP.md)
- [Google Calendar function-level acceptance matrix](docs/google/GOOGLE_FUNCTION_ACCEPTANCE_MATRIX.md)
- [Platform support](docs/PLATFORM_SUPPORT.md)
- [Universal Roster Intelligence master plan](docs/UNIVERSAL_ROSTER_INTELLIGENCE_MASTER_PLAN.md)
- [Roster parser reliability](docs/ROSTER_PARSER_RELIABILITY_SPEC.md)
- [Roster Import & Context Intelligence Specification](docs/ROSTER_IMPORT_CONTEXT_INTELLIGENCE_SPEC.md) — context isolation, flexible region/layout discovery, context-local calendar/staff/shift rules, evidence, provenance, reconciliation and RCI-001–RCI-025 acceptance.
- [Grid import review workflow](docs/GRID_IMPORT_REVIEW_WORKFLOW.md)
- [Roster intelligence capability matrix](docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md)
- [Roster provenance and reconciliation](docs/ROSTER_PROVENANCE_AND_RECONCILIATION.md)
- [End-to-end roster and sync completion plan (2026-11-26)](docs/END_TO_END_SYNC_COMPLETION_PLAN_2026-11-26.md)

## Timeline and shift management

- [Shift transaction calendar-sync E2E](docs/SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md)
- [Shift pay rules](docs/SHIFT_PAY_RULES.md)
- [Flexible workforce requirements](docs/flexible-workforce/REQUIREMENTS.md)
- [Flexible workforce traceability matrix](docs/flexible-workforce/TRACEABILITY_MATRIX.md)
- [Timeline archive implementation](lib/services/timeline_archive_service.dart)
- [Roster revision reader](lib/services/roster_revision_service.dart)
- [Roster timeline generator](lib/services/roster_timeline_generator.dart)

## Backend API and database

- [Organization member management](docs/ORGANIZATION_MEMBER_MANAGEMENT.md)
- [Backend README](backend/README.md)
- [Backend security notes](SECURITY.md)
- [API documentation](backend/API_DOCUMENTATION.md)
- [Documentation Library API v1](docs/api/DOCUMENTATION_LIBRARY_API_V1.md)
- [Database schema](backend/DATABASE_SCHEMA.md)
- [API routes](backend/routes/api.php)
- [Database migrations](backend/database/migrations/)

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

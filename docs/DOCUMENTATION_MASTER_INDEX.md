# Master Documentation Index — Phakphum Calendar

This index defines the documentation architecture, not a fixed implementation sequence. Workstreams progress according to verified dependencies and readiness.

> **Navigation/status boundary — 2026-12-20:** the root [DOCUMENTATION_INDEX.md](../DOCUMENTATION_INDEX.md) is the canonical navigation entry point. Live work and CI status are maintained in [REMAINING_WORK_INDEX.md](REMAINING_WORK_INDEX.md) and [DELIVERY_STATUS.md](DELIVERY_STATUS.md); this file describes the document architecture and retains historical inventory references. Current baseline at audit start: `main@a2ddeb389b040df29bb3b26be781d773236c9cfe`; DOC-02 content authority review is tracked in Issue #475.

- Repository: phakphum12345/phakphum-calendar
- Historical delivery baseline: documentation tree introduced through PR #188. PR #256's source-reconciliation baseline is merged, but its 2026-11-30 inventory and traceability snapshots are dated evidence, not live CI status. The root [DOCUMENTATION_INDEX.md](../DOCUMENTATION_INDEX.md) is the canonical navigation index.
- Rule: document presence is not implementation evidence; every status needs source/runtime evidence and exact SHA. Re-fetch the live repository state before making release claims. Historical inventory and traceability snapshots remain available in [DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md](governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md) and [REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md](governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md).

## 1. Documentation tree

```text
docs/
├── README.md
├── DOCUMENTATION_MASTER_INDEX.md
├── architecture/       # system context, module boundaries, runtime topology
├── product/            # product scope, user modes, journeys
├── workforce/          # shift-pay lifecycle, rule conflict, statements
├── ai-assistant/       # capability, provider/backend, privacy/tools, research
├── identity/           # public authentication and account lifecycle
├── platform/           # platform support, install, signing, release
├── data/               # ownership, persistence and migrations
├── engineering/        # CI policy and change delivery
├── quality/            # test strategy and acceptance evidence
├── operations/         # zero-cost operations and observability
├── governance/         # document control and status policy
├── adr/                # existing architecture decision records
├── ci/                 # existing CI/runner operations
├── flexible-workforce/ # existing workforce subproject docs
└── wiki/               # existing technical wiki and v2 references
```

Legacy root-level documents are retained and catalogued below. New canonical work belongs in domain folders; no historical files are bulk-moved or deleted by this change.

## 2. Architecture
- [Architecture home](architecture/README.md)
  - [System context and bounded contexts](architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md)
  - [Module boundaries and dependency rules](architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md)
  - [Runtime and deployment topology](architecture/RUNTIME_AND_DEPLOYMENT_TOPOLOGY.md)
- Existing decisions: [ADR directory](adr/); technical reference: [wiki](wiki/README.md).

## 3. Product
- [Product home](product/README.md)
  - [Product scope and Personal/Organization/Hybrid modes](product/PRODUCT_SCOPE_AND_USER_MODES.md)
  - [User journeys and capability boundaries](product/USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md)
  - [Documentation library and Markdown import specification](product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md)
  - [Documentation Library API v1](api/DOCUMENTATION_LIBRARY_API_V1.md) — implemented endpoints, authorization, revisions, managed folders and scoped backup/restore contract. — initial API, safe Markdown preview, audit, managed folder tree and scoped backup/restore are implemented in PRs #257–#261; full CommonMark/GFM parity, staged restore preview, offline conflict resolution, chunked backup and app-wide disaster recovery remain unaccepted.
- [Adaptive Full-Screen Workspace specification](product/ADAPTIVE_FULL_SCREEN_WORKSPACE_SPEC.md) — app-wide responsive shell, collapsible navigation, full-screen layout, grid ergonomics, accessibility and presentation/business-state separation (target specification; no implementation claim).
  - [Adaptive Full-Screen Workspace acceptance matrix](product/ADAPTIVE_FULL_SCREEN_WORKSPACE_ACCEPTANCE_MATRIX.md) — route coverage, viewport matrix, regression checks and evidence gates.
- Existing UX references: [APP_WIDE_UX_REDESIGN.md](APP_WIDE_UX_REDESIGN.md), [NEW_APP_STRUCTURE_TH.md](NEW_APP_STRUCTURE_TH.md).

## 4. Workforce, roster and shift pay
- [Workforce home](workforce/README.md)
  - [Shift-pay lifecycle](workforce/SHIFT_PAY_LIFECYCLE.md)
  - [Rule conflict and precedence](workforce/RULE_CONFLICT_AND_PRECEDENCE_POLICY.md)
  - [Assignment calculation and monthly statement](workforce/ASSIGNMENT_CALCULATION_AND_MONTHLY_STATEMENT.md)
- Existing specifications: [SHIFT_PAY_RULES.md](SHIFT_PAY_RULES.md), [SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md](SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md), [SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md](SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md), [ORGANIZATION_MEMBER_MANAGEMENT.md](ORGANIZATION_MEMBER_MANAGEMENT.md). [EMPLOYMENT_AND_COMPENSATION_MODEL.md](workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md) is the current source-reconciled employment/compensation contract. Source-backed import references: [Central Shift Code Registry](workforce/CENTRAL_SHIFT_CODE_REGISTRY.md) and [Cropped Image Roster Import](workforce/CROPPED_IMAGE_ROSTER_IMPORT.md).
- Roster pipeline: [PARSER_FOUNDATION.md](PARSER_FOUNDATION.md), [REAL_ROSTER_PROFILE.md](REAL_ROSTER_PROFILE.md), [ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md](ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md), [ROSTER_DATE_FIRST_GENERATION.md](ROSTER_DATE_FIRST_GENERATION.md), [ROSTER_PHASE_0_SOURCE_AUDIT.md](ROSTER_PHASE_0_SOURCE_AUDIT.md), [ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md](ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md).
- [Flexible workforce subproject](flexible-workforce/README.md): requirements, architecture, data model, roadmap, traceability and acceptance.

## 5. AI Assistant
- [AI Assistant home](ai-assistant/README.md)
  - [Capability matrix](ai-assistant/AI_ASSISTANT_CAPABILITY_MATRIX.md)
  - [Provider and backend contract](ai-assistant/AI_PROVIDER_AND_BACKEND_CONTRACT.md)
  - [Privacy and tool governance](ai-assistant/AI_PRIVACY_AND_TOOL_GOVERNANCE.md)
  - [Research and reports](ai-assistant/AI_RESEARCH_AND_REPORTS.md)
- Master plan: [AI_ASSISTANT_END_TO_END_COMPLETION.md](AI_ASSISTANT_END_TO_END_COMPLETION.md).
- Existing foundations: [AI_SUPPORT_CHAT.md](AI_SUPPORT_CHAT.md), [AI_PROVIDER_RESEARCH_FOUNDATION.md](AI_PROVIDER_RESEARCH_FOUNDATION.md), [HYBRID_ROSTER_AI.md](HYBRID_ROSTER_AI.md), [AI_ROSTER_ANALYZER_LOGIC_TH.md](AI_ROSTER_ANALYZER_LOGIC_TH.md), [SMART_ROSTER_ANALYZE_GENERATOR.md](SMART_ROSTER_ANALYZE_GENERATOR.md), [ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md](ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md), [SYNTHETIC_ROSTER_TEST_CORPUS.md](SYNTHETIC_ROSTER_TEST_CORPUS.md).

## 6. Identity and integrations
- [Identity home](identity/README.md)
  - [Public authentication and account lifecycle](identity/PUBLIC_AUTHENTICATION_AND_ACCOUNT_LIFECYCLE.md)
- Existing: [PUBLIC_GOOGLE_AUTH_READINESS.md](PUBLIC_GOOGLE_AUTH_READINESS.md), [GOOGLE_SETUP.md](GOOGLE_SETUP.md), [API_FOUNDATION.md](API_FOUNDATION.md), [INTEGRATION_STATUS.md](INTEGRATION_STATUS.md), [RESEARCH_OS_CALENDAR_BRIDGE.md](RESEARCH_OS_CALENDAR_BRIDGE.md). Source-reconciled details: [API identity/security matrix](domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md) and [API error/request-correlation contract](protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md).

## 7. Platform and release
- [Platform home](platform/README.md)
  - [Installation and release matrix](platform/INSTALLATION_AND_RELEASE_MATRIX.md)
- Existing: [PLATFORM_SUPPORT.md](PLATFORM_SUPPORT.md), [INSTALLATION_RELEASE_READINESS.md](INSTALLATION_RELEASE_READINESS.md), [INSTALLATION_AND_USER_GUIDE.md](INSTALLATION_AND_USER_GUIDE.md), [DELIVERY_STATUS.md](DELIVERY_STATUS.md), [WEB_PUSH_NOTIFICATIONS.md](WEB_PUSH_NOTIFICATIONS.md).

## 8. Data and persistence
- [Data home](data/README.md)
  - [Data model and migration policy](data/DATA_MODEL_AND_MIGRATION_POLICY.md)
- Existing: [DURABLE_HISTORY_AND_RESUME.md](DURABLE_HISTORY_AND_RESUME.md), [SYNC_RELIABILITY.md](SYNC_RELIABILITY.md). Current recovery boundary: [backup/restore evidence matrix](domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md) and [roster provenance reconciliation](ROSTER_PROVENANCE_AND_RECONCILIATION.md).

## 9. Engineering and quality
- [Engineering home](engineering/README.md)
  - [CI and quality policy](engineering/CI_AND_QUALITY_POLICY.md)
  - [Change delivery protocol](engineering/CHANGE_DELIVERY_PROTOCOL.md)
- [Quality home](quality/README.md)
  - [End-to-end test strategy](quality/END_TO_END_TEST_STRATEGY.md)
- Existing: [CI_AUTO_DETECTION.md](CI_AUTO_DETECTION.md), [ci/SELF_HOSTED_WINDOWS_RUNNER.md](ci/SELF_HOSTED_WINDOWS_RUNNER.md), [END_TO_END_WORKFLOW.md](END_TO_END_WORKFLOW.md), [COMPARISON_FOUNDATION.md](COMPARISON_FOUNDATION.md), [CALENDAR_PREVIEW_AND_SYNC.md](CALENDAR_PREVIEW_AND_SYNC.md), [SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md](SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md). Current contracts: [integration protocols](protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md), [Calendar preview/sync](CALENDAR_PREVIEW_AND_SYNC.md), and [transaction lifecycle matrix](domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md).

## 10. Operations and governance
- [Operations home](operations/README.md)
  - [Zero-cost operations and observability](operations/ZERO_COST_OPERATIONS_AND_OBSERVABILITY.md)
- [Governance home](governance/README.md)
  - [Document control and status policy](governance/DOCUMENT_CONTROL_AND_STATUS_POLICY.md)
  - [Read-only roster table import scope](adr/ORGANIZATION_SCHEDULE_SHARING_AND_MIGRATION.md) — accepted scope clarification; the filename is legacy and does not define organization Schedule sharing.
- [Production acceptance and release runbook](operations/PRODUCTION_ACCEPTANCE_RUNBOOK.md) — production remains BLOCKED/NOT VERIFIED until owner-controlled endpoints, credentials, database and live acceptance are evidenced.
- [Laravel production deployment runbook](../backend/PRODUCTION_DEPLOYMENT.md) — deployment preparation only; no production target or deployment is declared.

## 11. Delivery and audit
- [Historical documentation reconciliation baseline](governance/DOCUMENTATION_RECONCILIATION_BASELINE_2026-11-30.md)
- [Documentation reconciliation register](governance/DOCUMENTATION_RECONCILIATION_REGISTER_2026-12-02.md) — 224-path historical baseline plus the 12-path delta (8 PARTIAL, 4 UNRECONCILED); full body review remains open.
- [Requirement-to-source/test traceability](governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md)
- [Master Work Index](REMAINING_WORK_INDEX.md) — live repository and acceptance status.
- [Project Work Breakdown and Dependency Map](PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md) — canonical work package registry.
- [Current branch reference inventory](governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md) — historical branch table plus current aggregate delta.
- [Historical END_TO_END_COMPLETION_PLAN_2026-11-25.md](END_TO_END_COMPLETION_PLAN_2026-11-25.md)
- [PR_DELIVERY_TRACKER_2026-11-25.md](PR_DELIVERY_TRACKER_2026-11-25.md)
- [REMAINING_WORK_INDEX.md](REMAINING_WORK_INDEX.md)
- [END_TO_END_ACCEPTANCE_MATRIX.md](END_TO_END_ACCEPTANCE_MATRIX.md)
- [PR_DELIVERY_TRACKER_2026-11-24.md](PR_DELIVERY_TRACKER_2026-11-24.md) (historical)
- Audit history: [REPOSITORY_AUDIT.md](REPOSITORY_AUDIT.md), [PROJECT_AUDIT.md](PROJECT_AUDIT.md), [END_TO_END_REPOSITORY_AUDIT.md](END_TO_END_REPOSITORY_AUDIT.md), [END_TO_END_COMPLETION_AUDIT_2026-11-23.md](END_TO_END_COMPLETION_AUDIT_2026-11-23.md).

## 12. Historical root-level Markdown inventory

This is a root-level-only historical list, not the complete recursive docs inventory. The current recursive inventory is **236 Markdown/MDX documentation files, one standalone HTML guide and one Flutter web app shell**; use the live [DOCUMENTATION_INDEX.md](../DOCUMENTATION_INDEX.md) and [documentation reconciliation register](governance/DOCUMENTATION_RECONCILIATION_REGISTER_2026-12-02.md).
- [AI_ASSISTANT_END_TO_END_COMPLETION.md](AI_ASSISTANT_END_TO_END_COMPLETION.md)
- [AI_PROVIDER_RESEARCH_FOUNDATION.md](AI_PROVIDER_RESEARCH_FOUNDATION.md)
- [AI_ROSTER_ANALYZER_LOGIC_TH.md](AI_ROSTER_ANALYZER_LOGIC_TH.md)
- [AI_SUPPORT_CHAT.md](AI_SUPPORT_CHAT.md)
- [API_FOUNDATION.md](API_FOUNDATION.md)
- [APP_WIDE_UX_REDESIGN.md](APP_WIDE_UX_REDESIGN.md)
- [CALENDAR_PREVIEW_AND_SYNC.md](CALENDAR_PREVIEW_AND_SYNC.md)
- [CI_AUTO_DETECTION.md](CI_AUTO_DETECTION.md)
- [COMPARISON_FOUNDATION.md](COMPARISON_FOUNDATION.md)
- [DELIVERY_STATUS.md](DELIVERY_STATUS.md)
- [DOCUMENTATION_MASTER_INDEX.md](DOCUMENTATION_MASTER_INDEX.md)
- [DURABLE_HISTORY_AND_RESUME.md](DURABLE_HISTORY_AND_RESUME.md)
- [END_TO_END_ACCEPTANCE_MATRIX.md](END_TO_END_ACCEPTANCE_MATRIX.md)
- [END_TO_END_COMPLETION_AUDIT_2026-11-23.md](END_TO_END_COMPLETION_AUDIT_2026-11-23.md)
- [END_TO_END_COMPLETION_PLAN_2026-11-24.md](END_TO_END_COMPLETION_PLAN_2026-11-24.md)
- [END_TO_END_REPOSITORY_AUDIT.md](END_TO_END_REPOSITORY_AUDIT.md)
- [END_TO_END_WORKFLOW.md](END_TO_END_WORKFLOW.md)
- [GOOGLE_SETUP.md](GOOGLE_SETUP.md)
- [HYBRID_ROSTER_AI.md](HYBRID_ROSTER_AI.md)
- [INSTALLATION_AND_USER_GUIDE.md](INSTALLATION_AND_USER_GUIDE.md)
- [INSTALLATION_RELEASE_READINESS.md](INSTALLATION_RELEASE_READINESS.md)
- [INTEGRATION_STATUS.md](INTEGRATION_STATUS.md)
- [NEW_APP_STRUCTURE_TH.md](NEW_APP_STRUCTURE_TH.md)
- [ORGANIZATION_MEMBER_MANAGEMENT.md](ORGANIZATION_MEMBER_MANAGEMENT.md)
- [PARSER_FOUNDATION.md](PARSER_FOUNDATION.md)
- [PLATFORM_SUPPORT.md](PLATFORM_SUPPORT.md)
- [PROJECT_AUDIT.md](PROJECT_AUDIT.md)
- [PR_DELIVERY_TRACKER_2026-11-24.md](PR_DELIVERY_TRACKER_2026-11-24.md)
- [PUBLIC_GOOGLE_AUTH_READINESS.md](PUBLIC_GOOGLE_AUTH_READINESS.md)
- [README.md](README.md)
- [REAL_ROSTER_PROFILE.md](REAL_ROSTER_PROFILE.md)
- [REMAINING_WORK_INDEX.md](REMAINING_WORK_INDEX.md)
- [REPOSITORY_AUDIT.md](REPOSITORY_AUDIT.md)
- [RESEARCH_OS_CALENDAR_BRIDGE.md](RESEARCH_OS_CALENDAR_BRIDGE.md)
- [ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md](ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md)
- [ROSTER_DATE_FIRST_GENERATION.md](ROSTER_DATE_FIRST_GENERATION.md)
- [ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md](ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md)
- [ROSTER_PHASE_0_SOURCE_AUDIT.md](ROSTER_PHASE_0_SOURCE_AUDIT.md)
- [ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md](ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md)
- [SCE_3_0_DELIVERY_ROADMAP.md](SCE_3_0_DELIVERY_ROADMAP.md)
- [SCE_3_0_IMPLEMENTATION_MAP.md](SCE_3_0_IMPLEMENTATION_MAP.md)
- [SCE_3_0_SYSTEM_DESIGN.md](SCE_3_0_SYSTEM_DESIGN.md)
- [SHIFT_PAY_RULES.md](SHIFT_PAY_RULES.md)
- [SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md](SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md)
- [SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md](SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md)
- [SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md](SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md)
- [SMART_ROSTER_ANALYZE_GENERATOR.md](SMART_ROSTER_ANALYZE_GENERATOR.md)
- [SYNC_RELIABILITY.md](SYNC_RELIABILITY.md)
- [SYNTHETIC_ROSTER_TEST_CORPUS.md](SYNTHETIC_ROSTER_TEST_CORPUS.md)
- [WEB_PUSH_NOTIFICATIONS.md](WEB_PUSH_NOTIFICATIONS.md)
- [universal-generator-calendar-adapter.md](universal-generator-calendar-adapter.md)

## 13. Maintenance rules
- New documents belong in their domain folder; update its README and this index.
- A feature change updates requirements, architecture/data contracts, implementation/dependency map, acceptance tests and traceability.
- Avoid duplicate specifications; link to canonical documents.
- Retain historical documents until a dedicated migration review.
- Reconcile the recursive docs tree before claiming the inventory is current.
- Skipped, missing, cancelled, queued or unknown checks are never PASS.

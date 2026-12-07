# Documentation reconciliation register — 2026-12-02

- Repository: `phakphum12345/phakphum-calendar`
- Audited base: `main` at `b982f3adcefef814179c62cf2dfda574502b6431`
- Inventory method: recursive Git tree; tracked Markdown and MDX blobs only.
- Current inventory: **224 files**.
- Purpose: provide a complete, revision-bound register for body-level reconciliation. A path appearing here means it is inventoried, **not** that its contents have been verified.
- Register status at creation: **all 224 entries require content-level review unless a later evidence record explicitly marks them verified**. Do not infer PASS from existence, filename, age, or prior PR checks.

## Rules for closing an entry

A document may be marked VERIFIED only after recording:
1. the exact document path and reviewed blob/commit SHA;
2. the canonical topic owner and any superseded/historical relationship;
3. source files, routes, migrations, workflows or configuration checked;
4. tests and exact successful revision supporting behavioral claims;
5. links checked against the same branch tree;
6. unresolved discrepancies, external dependencies and next owner/action.

Use PARTIAL when only some sections are reconciled; BLOCKED for owner-controlled inputs or live provider access; HISTORICAL for dated snapshots; SUPERSEDED for a document replaced by a canonical source. Never mark an entire document PASS because a PR containing it passed generic CI.

## Inventory by directory

### .ai/memory (4)

- `.ai/memory/architecture.md` — UNRECONCILED
- `.ai/memory/business_rules.md` — UNRECONCILED
- `.ai/memory/decisions.md` — UNRECONCILED
- `.ai/memory/hospital_profile.md` — UNRECONCILED

### .ai/prompts (3)

- `.ai/prompts/create_feature.md` — UNRECONCILED
- `.ai/prompts/fix_bug.md` — UNRECONCILED
- `.ai/prompts/review.md` — UNRECONCILED

### .ai/templates (1)

- `.ai/templates/adr_template.md` — UNRECONCILED

### .codex (5)

- `.codex/coding_rules.md` — UNRECONCILED
- `.codex/domain.md` — UNRECONCILED
- `.codex/project.md` — UNRECONCILED
- `.codex/prompts.md` — UNRECONCILED
- `.codex/roadmap.md` — UNRECONCILED

### .github/workflows (1)

- `.github/workflows/README.md` — UNRECONCILED

### (repository root) (30)

- `AI_GUIDE.md` — UNRECONCILED
- `ARCHITECTURE.md` — UNRECONCILED
- `BUSINESS_RULES.md` — UNRECONCILED
- `CHANGELOG.md` — UNRECONCILED
- `CODE_STYLE.md` — UNRECONCILED
- `CONTRIBUTING.md` — UNRECONCILED
- `DATA_MODEL.md` — UNRECONCILED
- `DISKPATH.md` — UNRECONCILED
- `DOCUMENTATION_INDEX.md` — UNRECONCILED
- `IMPLEMENTATION_STATUS.md` — UNRECONCILED
- `MASTER_PLAN.md` — UNRECONCILED
- `PROJECT_CONSTITUTION.md` — UNRECONCILED
- `PROJECT_RULES.md` — UNRECONCILED
- `README.md` — UNRECONCILED
- `REQUIREMENTS_TRACEABILITY.md` — UNRECONCILED
- `ROADMAP.md` — UNRECONCILED
- `SDD.md` — UNRECONCILED
- `SECURITY.md` — UNRECONCILED
- `SPRINT_1_STATUS.md` — UNRECONCILED
- `SPRINT_2_1_STATUS.md` — UNRECONCILED
- `SPRINT_2_STATUS.md` — UNRECONCILED
- `SPRINT_3_1_STATUS.md` — UNRECONCILED
- `SPRINT_3_STATUS.md` — UNRECONCILED
- `SPRINT_4_STATUS.md` — UNRECONCILED
- `SPRINT_5_STATUS.md` — UNRECONCILED
- `SPRINT_6_STATUS.md` — UNRECONCILED
- `TESTING.md` — UNRECONCILED
- `VERSION_2_0_STATUS.md` — UNRECONCILED
- `VERSION_3_0_STATUS.md` — UNRECONCILED
- `VERSION_4_0_STATUS.md` — UNRECONCILED

### backend (4)

- `backend/API_DOCUMENTATION.md` — UNRECONCILED
- `backend/BACKEND_EVOLUTION_BLUEPRINT.md` — UNRECONCILED
- `backend/DATABASE_SCHEMA.md` — UNRECONCILED
- `backend/README.md` — UNRECONCILED

### docs (73)

- `docs/AI_ASSISTANT_END_TO_END_COMPLETION.md` — UNRECONCILED
- `docs/AI_PROVIDER_RESEARCH_FOUNDATION.md` — UNRECONCILED
- `docs/AI_ROSTER_ANALYZER_LOGIC_TH.md` — UNRECONCILED
- `docs/AI_SUPPORT_CHAT.md` — UNRECONCILED
- `docs/API_AND_INTEGRATION_CONTRACTS.md` — UNRECONCILED
- `docs/API_FOUNDATION.md` — UNRECONCILED
- `docs/APP_WIDE_UX_REDESIGN.md` — UNRECONCILED
- `docs/CALENDAR_PREVIEW_AND_SYNC.md` — UNRECONCILED
- `docs/CI_AUTO_DETECTION.md` — UNRECONCILED
- `docs/COMPARISON_FOUNDATION.md` — UNRECONCILED
- `docs/COMPLETION_STATUS.md` — UNRECONCILED
- `docs/DELIVERY_STATUS.md` — UNRECONCILED
- `docs/DOCUMENTATION_MASTER_INDEX.md` — UNRECONCILED
- `docs/DURABLE_HISTORY_AND_RESUME.md` — UNRECONCILED
- `docs/END_TO_END_ACCEPTANCE_MATRIX.md` — UNRECONCILED
- `docs/END_TO_END_COMPLETION_AUDIT_2026-11-23.md` — UNRECONCILED
- `docs/END_TO_END_COMPLETION_PLAN_2026-11-24.md` — UNRECONCILED
- `docs/END_TO_END_COMPLETION_PLAN_2026-11-25.md` — UNRECONCILED
- `docs/END_TO_END_REPOSITORY_AUDIT.md` — UNRECONCILED
- `docs/END_TO_END_SYNC_COMPLETION_PLAN_2026-11-26.md` — UNRECONCILED
- `docs/END_TO_END_WORKFLOW.md` — UNRECONCILED
- `docs/GOOGLE_SETUP.md` — UNRECONCILED
- `docs/GRID_IMPORT_RECOVERY_AND_CONCURRENCY.md` — UNRECONCILED
- `docs/GRID_IMPORT_REVIEW_WORKFLOW.md` — UNRECONCILED
- `docs/HYBRID_ROSTER_AI.md` — UNRECONCILED
- `docs/IMPLEMENTATION_BOUNDARY_AUDIT_2026-11-24.md` — UNRECONCILED
- `docs/IMPLEMENTATION_EVIDENCE.md` — UNRECONCILED
- `docs/INSTALLATION_AND_USER_GUIDE.md` — UNRECONCILED
- `docs/INSTALLATION_RELEASE_READINESS.md` — UNRECONCILED
- `docs/INTEGRATION_STATUS.md` — UNRECONCILED
- `docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md` — UNRECONCILED
- `docs/MODULE_CATALOG.md` — UNRECONCILED
- `docs/NEW_APP_STRUCTURE_TH.md` — UNRECONCILED
- `docs/NOTIFICATION_OUTBOX.md` — UNRECONCILED
- `docs/ORGANIZATION_MEMBER_MANAGEMENT.md` — UNRECONCILED
- `docs/PARSER_FOUNDATION.md` — UNRECONCILED
- `docs/PLATFORM_SUPPORT.md` — UNRECONCILED
- `docs/PROJECT_AUDIT.md` — UNRECONCILED
- `docs/PR_DELIVERY_TRACKER_2026-11-24.md` — UNRECONCILED
- `docs/PR_DELIVERY_TRACKER_2026-11-25.md` — UNRECONCILED
- `docs/PUBLIC_GOOGLE_AUTH_READINESS.md` — UNRECONCILED
- `docs/README.md` — UNRECONCILED
- `docs/REAL_ROSTER_PROFILE.md` — UNRECONCILED
- `docs/REMAINING_WORK_INDEX.md` — UNRECONCILED
- `docs/REPOSITORY_AUDIT.md` — UNRECONCILED
- `docs/RESEARCH_OS_CALENDAR_BRIDGE.md` — UNRECONCILED
- `docs/ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md` — UNRECONCILED
- `docs/ROSTER_DATE_FIRST_GENERATION.md` — UNRECONCILED
- `docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md` — UNRECONCILED
- `docs/ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md` — UNRECONCILED
- `docs/ROSTER_PARSER_RELIABILITY_SPEC.md` — UNRECONCILED
- `docs/ROSTER_PHASE_0_SOURCE_AUDIT.md` — UNRECONCILED
- `docs/ROSTER_PROVENANCE_AND_RECONCILIATION.md` — UNRECONCILED
- `docs/ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md` — UNRECONCILED
- `docs/ROSTER_VERTICAL_LAYOUT_IMPLEMENTATION.md` — UNRECONCILED
- `docs/SCE_3_0_DELIVERY_ROADMAP.md` — UNRECONCILED
- `docs/SCE_3_0_IMPLEMENTATION_MAP.md` — UNRECONCILED
- `docs/SCE_3_0_SYSTEM_DESIGN.md` — UNRECONCILED
- `docs/SCHEDULE_GENERATION_APPROVAL.md` — UNRECONCILED
- `docs/SCHEDULE_GENERATION_REVIEW_AND_COMMIT.md` — UNRECONCILED
- `docs/SCHEDULE_PERSISTENCE_WRITER_INVENTORY.md` — UNRECONCILED
- `docs/SHIFT_PAY_RULES.md` — UNRECONCILED
- `docs/SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md` — UNRECONCILED
- `docs/SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md` — UNRECONCILED
- `docs/SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md` — UNRECONCILED
- `docs/SMART_ROSTER_ANALYZE_GENERATOR.md` — UNRECONCILED
- `docs/SYNC_RELIABILITY.md` — UNRECONCILED
- `docs/SYNTHETIC_ROSTER_TEST_CORPUS.md` — UNRECONCILED
- `docs/TESTING_AND_RELEASE_ACCEPTANCE.md` — UNRECONCILED
- `docs/UNIVERSAL_GENERATOR_SPEC.md` — UNRECONCILED
- `docs/UNIVERSAL_ROSTER_INTELLIGENCE_MASTER_PLAN.md` — UNRECONCILED
- `docs/WEB_PUSH_NOTIFICATIONS.md` — UNRECONCILED
- `docs/universal-generator-calendar-adapter.md` — UNRECONCILED

### docs/adr (20)

- `docs/adr/ADR-0001-project-structure.md` — UNRECONCILED
- `docs/adr/ADR-0002-state-management.md` — UNRECONCILED
- `docs/adr/ADR-0003-local-storage.md` — UNRECONCILED
- `docs/adr/ADR-0004-calendar-sync.md` — UNRECONCILED
- `docs/adr/ADR-0005-google-authentication.md` — UNRECONCILED
- `docs/adr/ADR-0006-drive-file-selection.md` — UNRECONCILED
- `docs/adr/ADR-0007-sheet-normalization.md` — UNRECONCILED
- `docs/adr/ADR-0008-comparison-before-sync.md` — UNRECONCILED
- `docs/adr/ADR-0009-managed-calendar-events.md` — UNRECONCILED
- `docs/adr/ADR-0010-sync-reliability.md` — UNRECONCILED
- `docs/adr/ADR-0011-durable-history-storage.md` — UNRECONCILED
- `docs/adr/ADR-0012-text-first-roster-comparison.md` — UNRECONCILED
- `docs/adr/ADR-0012-timeline-persistence-and-drive-backup.md` — UNRECONCILED
- `docs/adr/ADR-0013-block-on-unknown-shift-time.md` — UNRECONCILED
- `docs/adr/ADR-0013-shift-transactions.md` — UNRECONCILED
- `docs/adr/ADR-0014-multi-source-multi-period-review.md` — UNRECONCILED
- `docs/adr/ADR-0015-timeline-persistence-and-drive-backup.md` — UNRECONCILED
- `docs/adr/ADR-0016-shift-transactions.md` — UNRECONCILED
- `docs/adr/CONDITIONAL_SCHEDULE_PERSISTENCE_AND_JOURNAL_DISCOVERY.md` — UNRECONCILED
- `docs/adr/README.md` — UNRECONCILED

### docs/ai-assistant (5)

- `docs/ai-assistant/AI_ASSISTANT_CAPABILITY_MATRIX.md` — UNRECONCILED
- `docs/ai-assistant/AI_PRIVACY_AND_TOOL_GOVERNANCE.md` — UNRECONCILED
- `docs/ai-assistant/AI_PROVIDER_AND_BACKEND_CONTRACT.md` — UNRECONCILED
- `docs/ai-assistant/AI_RESEARCH_AND_REPORTS.md` — UNRECONCILED
- `docs/ai-assistant/README.md` — UNRECONCILED

### docs/api (1)

- `docs/api/DOCUMENTATION_LIBRARY_API_V1.md` — UNRECONCILED

### docs/architecture (4)

- `docs/architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md` — UNRECONCILED
- `docs/architecture/README.md` — UNRECONCILED
- `docs/architecture/RUNTIME_AND_DEPLOYMENT_TOPOLOGY.md` — UNRECONCILED
- `docs/architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md` — UNRECONCILED

### docs/ci (1)

- `docs/ci/SELF_HOSTED_WINDOWS_RUNNER.md` — UNRECONCILED

### docs/data (2)

- `docs/data/DATA_MODEL_AND_MIGRATION_POLICY.md` — UNRECONCILED
- `docs/data/README.md` — UNRECONCILED

### docs/domain (4)

- `docs/domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md` — UNRECONCILED
- `docs/domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md` — UNRECONCILED
- `docs/domain/DOMAIN_RULES_AND_LIFECYCLES.md` — UNRECONCILED
- `docs/domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md` — UNRECONCILED

### docs/engineering (4)

- `docs/engineering/CHANGE_DELIVERY_PROTOCOL.md` — UNRECONCILED
- `docs/engineering/CI_AND_QUALITY_POLICY.md` — UNRECONCILED
- `docs/engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md` — UNRECONCILED
- `docs/engineering/README.md` — UNRECONCILED

### docs/flexible-workforce (7)

- `docs/flexible-workforce/ACCEPTANCE_TESTS.md` — UNRECONCILED
- `docs/flexible-workforce/ARCHITECTURE.md` — UNRECONCILED
- `docs/flexible-workforce/DATA_MODEL.md` — UNRECONCILED
- `docs/flexible-workforce/README.md` — UNRECONCILED
- `docs/flexible-workforce/REQUIREMENTS.md` — UNRECONCILED
- `docs/flexible-workforce/ROADMAP.md` — UNRECONCILED
- `docs/flexible-workforce/TRACEABILITY_MATRIX.md` — UNRECONCILED

### docs/google (1)

- `docs/google/GOOGLE_FUNCTION_ACCEPTANCE_MATRIX.md` — UNRECONCILED

### docs/governance (6)

- `docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md` — UNRECONCILED
- `docs/governance/DOCUMENTATION_RECONCILIATION_BASELINE_2026-11-30.md` — UNRECONCILED
- `docs/governance/DOCUMENT_CONTROL_AND_STATUS_POLICY.md` — UNRECONCILED
- `docs/governance/DOMAIN_RULES_RECONCILIATION_2026-11-30.md` — UNRECONCILED
- `docs/governance/README.md` — UNRECONCILED
- `docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md` — UNRECONCILED

### docs/identity (2)

- `docs/identity/PUBLIC_AUTHENTICATION_AND_ACCOUNT_LIFECYCLE.md` — UNRECONCILED
- `docs/identity/README.md` — UNRECONCILED

### docs/operations (2)

- `docs/operations/README.md` — UNRECONCILED
- `docs/operations/ZERO_COST_OPERATIONS_AND_OBSERVABILITY.md` — UNRECONCILED

### docs/platform (2)

- `docs/platform/INSTALLATION_AND_RELEASE_MATRIX.md` — UNRECONCILED
- `docs/platform/README.md` — UNRECONCILED

### docs/product (4)

- `docs/product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md` — UNRECONCILED
- `docs/product/PRODUCT_SCOPE_AND_USER_MODES.md` — UNRECONCILED
- `docs/product/README.md` — UNRECONCILED
- `docs/product/USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md` — UNRECONCILED

### docs/project (2)

- `docs/project/LIVE_PROJECT_STATUS_2026-11-28.md` — UNRECONCILED
- `docs/project/REMAINING_ACCEPTANCE_2026-11-28.md` — UNRECONCILED

### docs/protocols (2)

- `docs/protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md` — UNRECONCILED
- `docs/protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md` — UNRECONCILED

### docs/quality (2)

- `docs/quality/END_TO_END_TEST_STRATEGY.md` — UNRECONCILED
- `docs/quality/README.md` — UNRECONCILED

### docs/security (1)

- `docs/security/SAFE_MARKDOWN_RENDERER.md` — UNRECONCILED

### docs/wiki (11)

- `docs/wiki/ARCHITECTURE.md` — UNRECONCILED
- `docs/wiki/CODING_STANDARDS.md` — UNRECONCILED
- `docs/wiki/CONTRIBUTING.md` — UNRECONCILED
- `docs/wiki/PLUGIN_SDK_V3.md` — UNRECONCILED
- `docs/wiki/PUBLIC_API_V3.md` — UNRECONCILED
- `docs/wiki/README.md` — UNRECONCILED
- `docs/wiki/RELEASE_PROCESS.md` — UNRECONCILED
- `docs/wiki/RULE_ENGINE_SPEC.md` — UNRECONCILED
- `docs/wiki/SECURITY_AND_PRIVACY.md` — UNRECONCILED
- `docs/wiki/TESTING_GUIDE.md` — UNRECONCILED
- `docs/wiki/VERSION_3_ARCHITECTURE.md` — UNRECONCILED

### docs/wiki/v2 (1)

- `docs/wiki/v2/README.md` — UNRECONCILED

### docs/workforce (11)

- `docs/workforce/ASSIGNMENT_CALCULATION_AND_MONTHLY_STATEMENT.md` — UNRECONCILED
- `docs/workforce/AUTHORITATIVE_TIMEZONE_CONFIGURATION.md` — UNRECONCILED
- `docs/workforce/CALENDAR_EVENT_IDENTITY_AND_VERIFICATION.md` — UNRECONCILED
- `docs/workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md` — UNRECONCILED
- `docs/workforce/MONTHLY_STATEMENT_API.md` — UNRECONCILED
- `docs/workforce/PERSONAL_SHIFT_PAY_ESTIMATES.md` — UNRECONCILED
- `docs/workforce/PERSONAL_SHIFT_PAY_STATEMENTS.md` — UNRECONCILED
- `docs/workforce/README.md` — UNRECONCILED
- `docs/workforce/RULE_CONFLICT_AND_PRECEDENCE_POLICY.md` — UNRECONCILED
- `docs/workforce/SHIFT_PAY_CALCULATION_HISTORY.md` — UNRECONCILED
- `docs/workforce/SHIFT_PAY_LIFECYCLE.md` — UNRECONCILED

### ios/Runner/Assets.xcassets/LaunchImage.imageset (1)

- `ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md` — UNRECONCILED

### lib/features/dashboard (1)

- `lib/features/dashboard/README.md` — UNRECONCILED

### lib/features/employees (1)

- `lib/features/employees/README.md` — UNRECONCILED

### lib/features/google_drive (1)

- `lib/features/google_drive/README.md` — UNRECONCILED

### lib/features/shift_exchange (1)

- `lib/features/shift_exchange/README.md` — UNRECONCILED

### lib/features/shift_templates (1)

- `lib/features/shift_templates/README.md` — UNRECONCILED

### scripts/runtime (1)

- `scripts/runtime/README.md` — UNRECONCILED

### tool/schedule_cas_spike (1)

- `tool/schedule_cas_spike/README.md` — UNRECONCILED

## Reconciliation order

1. Root product authority: business rules, project constitution/rules, requirements, data model, architecture, security, testing and contributing guidance.
2. Governance and ADR: authority map, requirement traceability, accepted decisions, duplicate identifiers and historical links.
3. Domain specifications: roster/calendar, transactions, shift pay, organization/auth, Google providers, AI, notifications and documentation library.
4. Backend/API: route contracts, validation, errors, Request ID, migrations, tenant boundaries, idempotency, concurrency and rollback.
5. Operations/platform: CI workflows, installation, release signing, deployment, secrets, backups, observability and incident response.
6. Agent guidance and historical sprint/status files: align subordinate guidance with canonical sources; retain historical records but label them clearly.

## Completion gate

This register is complete only when every entry has a recorded terminal status and evidence, all canonical documents agree with current source/tests, and the live index is regenerated from the same main SHA. A remaining BLOCKED or UNKNOWN entry means the documentation programme is not complete.


## Current inventory delta — 2026-12-06

The register above remains the historical 2026-12-02 inventory of 224 Markdown/MDX paths at `main@b982f3adcefef814179c62cf2dfda574502b6431`. A fresh recursive tree read at current production main `919a370c6242eeda6ac71bb83a610709a459b3c4` finds **236 Markdown/MDX documentation files**, one standalone HTML guide (`docs/google-workspace-setup.html`), and one Flutter web app shell (`web/index.html`) — 237 documentation files plus the app shell.

The following 12 Markdown/MDX paths are present in the current tree but were not listed in the 224-path baseline register. Their initial status was **UNRECONCILED**; the selected-review table below now marks eight of them PARTIAL. The remaining new paths stay UNRECONCILED until reviewed:

- `backend/PRODUCTION_DEPLOYMENT.md`
- `docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md`
- `docs/adr/ORGANIZATION_SCHEDULE_SHARING_AND_MIGRATION.md`
- `docs/governance/BRANCH_INVENTORY_2026-12-04.md`
- `docs/governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md`
- `docs/governance/DOCUMENTATION_RECONCILIATION_REGISTER_2026-12-02.md`
- `docs/operations/PRODUCTION_ACCEPTANCE_RUNBOOK.md`
- `docs/product/ADAPTIVE_FULL_SCREEN_WORKSPACE_ACCEPTANCE_MATRIX.md`
- `docs/product/ADAPTIVE_FULL_SCREEN_WORKSPACE_SPEC.md`
- `docs/workforce/CENTRAL_SHIFT_CODE_REGISTRY.md`
- `docs/workforce/CROPPED_IMAGE_ROSTER_IMPORT.md`
- `integration_test/README.md`

The original register scope excludes HTML. Add `docs/google-workspace-setup.html` to a separate documentation content-review queue. `web/index.html` is the Flutter web app shell, not documentation; review it under frontend shell/platform acceptance.

### Current audit evidence and completion boundary

- Current production baseline: `main@919a370c6242eeda6ac71bb83a610709a459b3c4` (PR #342 merge). PR #340's four push-event workflows completed successfully; PR #342's 13/13 exact-head workflows passed.
- Current repository snapshot during this audit: 362 branch refs; 342 PR records, 338 targeting main (295 merged, 42 closed-unmerged, 1 open: #341 docs reconciliation). PR #342 merged at `919a370c6242eeda6ac71bb83a610709a459b3c4`. Main branch protection remains disabled.
- PR #341 reconciles selected high-impact live documents; it does **not** mark the full register complete.
- PR #342 merged at `919a370c6242eeda6ac71bb83a610709a459b3c4` after 13/13 exact-head workflows passed. It removes blank-label `GEN บ่าย` inference in both monthly and legacy parsers and retains the ambiguous source cell with a warning. All 11 post-merge push workflows completed successfully. The Pages deployment separately verified the exact frontend SHA in local-only mode; shared-backend acceptance remains blocked.
- The original 224 entries remain subject to their recorded status and later evidence. All 12 new Markdown/MDX entries and both HTML files remain UNRECONCILED. Do not infer content-level PASS from file enumeration, links, PR existence or generic CI.


### Selected current document review outcomes — PR #341 (pending merge)

These statuses apply only to the bounded review performed for PR #341. **PARTIAL** is deliberate: a document can be internally consistent for the reviewed scope while broader requirements remain unverified.

| Document | Review status | Evidence / remaining boundary |
|---|---|---|
| `DOCUMENTATION_INDEX.md` | PARTIAL | Added current audit navigation and current documentation/app-shell counts; full legacy index body reconciliation remains open. |
| `docs/DOCUMENTATION_MASTER_INDEX.md` | PARTIAL | Added links to current work, branch, roster and production acceptance documents; not every linked document body is verified. |
| `docs/REMAINING_WORK_INDEX.md` | PARTIAL | Reconciled current main SHA, PR/branch counts, PR #336/#339/#340/#342 and local-only Pages deployment; all task rows still require evidence. |
| `docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md` | PARTIAL | Refreshed current baseline and selected API/security/import evidence; detailed package rows and acceptance remain open. |
| `docs/governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md` | PARTIAL | Added 362-ref/342-PR aggregate delta; all branch tips still need ancestry and unique-file classification. |
| `docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md` | PARTIAL | Added 12 later Markdown paths, one HTML guide and one app shell; full body-level authority review remains open. |
| `docs/governance/DOCUMENTATION_RECONCILIATION_REGISTER_2026-12-02.md` | PARTIAL | Added current inventory and this selected-review table; 236 Markdown/MDX bodies and the standalone HTML guide are not all reconciled; the web app shell is tracked separately. |
| `docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md` | PARTIAL | Added current main and PR #342 parser-path evidence; detailed requirement rows remain PARTIAL/NOT VERIFIED. |
| `docs/GRID_IMPORT_REVIEW_WORKFLOW.md` | PARTIAL | Reconciled local-XLSX Grid path and separate Google Sheets legacy path; PR #342 is merged, while original-workbook and real-source acceptance remain blocked. |
| `docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md` | PARTIAL | Marked the 2026-11-27 matrix historical and added current evidence/boundaries; no blanket capability PASS is asserted. |
| `docs/ROSTER_PARSER_RELIABILITY_SPEC.md` | PARTIAL | Corrected PR #255 and recorded PR #342's merged no-inference fix; original workbook and real-source acceptance remain blocked. |
| `docs/adr/README.md` | PARTIAL | Updated baseline and indexed the accepted read-only roster import scope; ADR conformance beyond reviewed decisions remains open. |
| `docs/adr/ORGANIZATION_SCHEDULE_SHARING_AND_MIGRATION.md` | PARTIAL | Clarified misleading legacy filename and current read-only import scope; organization Schedule sharing remains explicitly out of scope. |
| `backend/PRODUCTION_DEPLOYMENT.md` | PARTIAL | Records GitHub Pages frontend publication at SHA `919a370c6242eeda6ac71bb83a610709a459b3c4` in local-only mode; Laravel backend host, database and production secrets remain unconfigured. |
| `docs/operations/PRODUCTION_ACCEPTANCE_RUNBOOK.md` | PARTIAL | Records the successful local-only Pages HTTP/SHA smoke test; shared-backend, integration and signed-release acceptance remain blocked. |
| `docs/workforce/CENTRAL_SHIFT_CODE_REGISTRY.md` | PARTIAL | Compared the registry contract with the JSON seed and `ShiftCodeRegistry`; it is explicitly a source-scoped seed, not a universal parser or time-inference dictionary. External workbook fixtures and all source profiles remain unvalidated. |
| `docs/workforce/CROPPED_IMAGE_ROSTER_IMPORT.md` | PARTIAL | Compared Web/iOS OCR, crop UI and grid parser source with the documented platform/layout boundaries; representative screenshot OCR accuracy and broader device acceptance remain unverified. |
| `docs/DELIVERY_STATUS.md` | PARTIAL | Fixed the malformed literal newline in the platform matrix and recorded the exact local-only Pages deployment/SHA evidence; workflow policy and platform acceptance remain separate. |
| `docs/google-workspace-setup.html` | PARTIAL | Source spot-check confirms owner-configured platform Client IDs and per-user Google account sign-in; no evidence that production OAuth credentials, consent verification or live accounts are configured. |
| `web/index.html` | APP SHELL | Flutter web bootstrap/metadata, not documentation; frontend build/deployment validation is tracked separately. |

PR #341 is documentation-only and has not yet merged. Do not treat these statuses as mainline-canonical until its exact-head checks pass and the merge is verified.

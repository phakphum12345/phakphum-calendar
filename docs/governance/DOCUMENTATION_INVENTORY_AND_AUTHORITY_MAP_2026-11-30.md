## Current authority and reconciliation checkpoint — 2026-12-21

- Verified production baseline: `main@61cd0df448203e004bc33e9edd651f0a1eb991c6` (canonical DISKPATH refresh after PR #486 merged as `4ce659edfee606f3fced39696f16fe755d6570d4`).
- The current Markdown/MDX path inventory remains 247 files (188 under `docs/`, 59 elsewhere); this is a structural count, not body-level acceptance.
- PR #474 is merged and refreshed the live delivery/issue index. DOC-C01 through DOC-C08 and DOC-C10 have implementation/documentation slices merged; their residual evidence gaps remain in the conflict register below.
- PR #481 (DOC-C07) exact-head checks: 6/6 completed successfully. PR #483 (DOC-C09) exact-head checks: 5/5 completed successfully. PR #484 (DOC-C10) exact-head checks: 14/14 completed successfully. These are repository evidence only.
- PR #485 refreshed current-main acceptance boundaries and merged as `a69b221fdc43083e6dd8b5ee5c3b502610cdd22e`; PR #486 added reviewer-confirmed OCR cell containment and merged as `4ce659edfee606f3fced39696f16fe755d6570d4`.
- PR #487 is open at exact head `190764eb103771672694741412142860e6d01e79`, adding generated embedded-XLSX image OCR-to-Journal recovery coverage. Its exact-head CI is still running; do not count it as accepted or merged.
- ADR registry verification: ADR-0015 remains Proposed; ADR-0016 is Accepted with implementation foundations merged and production acceptance still ongoing. The former duplicate ADR-0012/0013 paths are compatibility notices to ADR-0015/0016. A complete repository-wide inbound-reference audit is not yet evidenced.
- DOC-02 remains open until every conflict row has its residual links/body/source/test evidence reviewed. No documentation-only or generated-fixture result implies installed-app, live-provider, owner-supplied source or production acceptance.

# Documentation inventory and authority map — 2026-11-30

**Repository:** `phakphum12345/phakphum-calendar`  
**Inventory base:** `main` at `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`  
**Prepared:** 2026-11-30  
**Scope:** every tracked Markdown/MDX blob in the recursive Git tree.  
**Inventory:** 207 files (matches the 207-file baseline).  
**Classification maturity:** every path is assigned a provisional purpose class. This is not a claim that every document body has been reconciled with source code and tests.

## 1. Classification rules

- A **canonical candidate** is the proposed owner for a topic after conflict review; its contents are not automatically verified.
- **Status/history snapshots** are time-bound. A snapshot is current only when its recorded SHA matches the audited revision and its evidence is rechecked.
- **ADR** authority depends on an explicit accepted/rejected/superseded status; duplicate numbering must be resolved without rewriting historical references.
- **Domain references** own only the topic assigned in the authority map below.
- **AI/Codex guidance** is subordinate to approved requirements, current source/tests, security rules and explicit user confirmation.
- **README/index** files provide navigation; they do not override the owning specification.

## 2. Complete path inventory

### Root governance, product and status (30)

- `AI_GUIDE.md` — domain reference; verify body against source and tests
- `ARCHITECTURE.md` — domain reference; verify body against source and tests
- `BUSINESS_RULES.md` — domain reference; verify body against source and tests
- `CHANGELOG.md` — domain reference; verify body against source and tests
- `CODE_STYLE.md` — domain reference; verify body against source and tests
- `CONTRIBUTING.md` — domain reference; verify body against source and tests
- `DATA_MODEL.md` — domain reference; verify body against source and tests
- `DISKPATH.md` — domain reference; verify body against source and tests
- `DOCUMENTATION_INDEX.md` — domain reference; verify body against source and tests
- `IMPLEMENTATION_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `MASTER_PLAN.md` — domain reference; verify body against source and tests
- `PROJECT_CONSTITUTION.md` — domain reference; verify body against source and tests
- `PROJECT_RULES.md` — domain reference; verify body against source and tests
- `README.md` — local navigation/module overview
- `REQUIREMENTS_TRACEABILITY.md` — domain reference; verify body against source and tests
- `ROADMAP.md` — domain reference; verify body against source and tests
- `SDD.md` — domain reference; verify body against source and tests
- `SECURITY.md` — domain reference; verify body against source and tests
- `SPRINT_1_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_2_1_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_2_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_3_1_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_3_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_4_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_5_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `SPRINT_6_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `TESTING.md` — domain reference; verify body against source and tests
- `VERSION_2_0_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `VERSION_3_0_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `VERSION_4_0_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified

### AI memory and prompts (18)

- `.ai/memory/architecture.md` — internal agent guidance; subordinate to governed requirements
- `.ai/memory/business_rules.md` — internal agent guidance; subordinate to governed requirements
- `.ai/memory/decisions.md` — internal agent guidance; subordinate to governed requirements
- `.ai/memory/hospital_profile.md` — internal agent guidance; subordinate to governed requirements
- `.ai/prompts/create_feature.md` — internal agent guidance; subordinate to governed requirements
- `.ai/prompts/fix_bug.md` — internal agent guidance; subordinate to governed requirements
- `.ai/prompts/review.md` — internal agent guidance; subordinate to governed requirements
- `.ai/templates/adr_template.md` — internal agent guidance; subordinate to governed requirements
- `docs/AI_ASSISTANT_END_TO_END_COMPLETION.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/AI_PROVIDER_RESEARCH_FOUNDATION.md` — domain reference; verify body against source and tests
- `docs/AI_ROSTER_ANALYZER_LOGIC_TH.md` — domain reference; verify body against source and tests
- `docs/AI_SUPPORT_CHAT.md` — domain reference; verify body against source and tests
- `docs/HYBRID_ROSTER_AI.md` — domain reference; verify body against source and tests
- `docs/ai-assistant/AI_ASSISTANT_CAPABILITY_MATRIX.md` — domain reference; verify body against source and tests
- `docs/ai-assistant/AI_PRIVACY_AND_TOOL_GOVERNANCE.md` — domain reference; verify body against source and tests
- `docs/ai-assistant/AI_PROVIDER_AND_BACKEND_CONTRACT.md` — domain reference; verify body against source and tests
- `docs/ai-assistant/AI_RESEARCH_AND_REPORTS.md` — domain reference; verify body against source and tests
- `docs/ai-assistant/README.md` — local navigation/module overview

### Codex, CI and engineering workflow (10)

- `.codex/coding_rules.md` — internal agent guidance; subordinate to governed requirements
- `.codex/domain.md` — internal agent guidance; subordinate to governed requirements
- `.codex/project.md` — internal agent guidance; subordinate to governed requirements
- `.codex/prompts.md` — internal agent guidance; subordinate to governed requirements
- `.codex/roadmap.md` — internal agent guidance; subordinate to governed requirements
- `.github/workflows/README.md` — local navigation/module overview
- `docs/ci/SELF_HOSTED_WINDOWS_RUNNER.md` — domain reference; verify body against source and tests
- `docs/engineering/CHANGE_DELIVERY_PROTOCOL.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/engineering/CI_AND_QUALITY_POLICY.md` — domain reference; verify body against source and tests
- `docs/engineering/README.md` — local navigation/module overview

### Backend (4)

- `backend/API_DOCUMENTATION.md` — domain reference; verify body against source and tests
- `backend/BACKEND_EVOLUTION_BLUEPRINT.md` — domain reference; verify body against source and tests
- `backend/DATABASE_SCHEMA.md` — domain reference; verify body against source and tests
- `backend/README.md` — local navigation/module overview

### Architecture, ADR, data and governance (25)

- `docs/adr/ADR-0001-project-structure.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0002-state-management.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0003-local-storage.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0004-calendar-sync.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0005-google-authentication.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0006-drive-file-selection.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0007-sheet-normalization.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0008-comparison-before-sync.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0009-managed-calendar-events.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0010-sync-reliability.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0011-durable-history-storage.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0012-text-first-roster-comparison.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0012-timeline-persistence-and-drive-backup.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0013-block-on-unknown-shift-time.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0013-shift-transactions.md` — decision record; inspect acceptance/supersession status
- `docs/adr/ADR-0014-multi-source-multi-period-review.md` — decision record; inspect acceptance/supersession status
- `docs/adr/CONDITIONAL_SCHEDULE_PERSISTENCE_AND_JOURNAL_DISCOVERY.md` — decision record; inspect acceptance/supersession status
- `docs/architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md` — domain reference; verify body against source and tests
- `docs/architecture/README.md` — local navigation/module overview
- `docs/architecture/RUNTIME_AND_DEPLOYMENT_TOPOLOGY.md` — domain reference; verify body against source and tests
- `docs/architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md` — domain reference; verify body against source and tests
- `docs/data/DATA_MODEL_AND_MIGRATION_POLICY.md` — domain reference; verify body against source and tests
- `docs/data/README.md` — local navigation/module overview
- `docs/governance/DOCUMENT_CONTROL_AND_STATUS_POLICY.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/governance/README.md` — local navigation/module overview

### Roster, calendar, parser, schedule and generator (28)

- `docs/CALENDAR_PREVIEW_AND_SYNC.md` — domain reference; verify body against source and tests
- `docs/COMPARISON_FOUNDATION.md` — domain reference; verify body against source and tests
- `docs/END_TO_END_SYNC_COMPLETION_PLAN_2026-11-26.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/GRID_IMPORT_RECOVERY_AND_CONCURRENCY.md` — domain reference; verify body against source and tests
- `docs/GRID_IMPORT_REVIEW_WORKFLOW.md` — domain reference; verify body against source and tests
- `docs/PARSER_FOUNDATION.md` — domain reference; verify body against source and tests
- `docs/REAL_ROSTER_PROFILE.md` — domain reference; verify body against source and tests
- `docs/RESEARCH_OS_CALENDAR_BRIDGE.md` — domain reference; verify body against source and tests
- `docs/ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md` — domain reference; verify body against source and tests
- `docs/ROSTER_DATE_FIRST_GENERATION.md` — domain reference; verify body against source and tests
- `docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md` — domain reference; verify body against source and tests
- `docs/ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md` — domain reference; verify body against source and tests
- `docs/ROSTER_PARSER_RELIABILITY_SPEC.md` — domain reference; verify body against source and tests
- `docs/ROSTER_PHASE_0_SOURCE_AUDIT.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/ROSTER_PROVENANCE_AND_RECONCILIATION.md` — domain reference; verify body against source and tests
- `docs/ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md` — domain reference; verify body against source and tests
- `docs/ROSTER_VERTICAL_LAYOUT_IMPLEMENTATION.md` — domain reference; verify body against source and tests
- `docs/SCHEDULE_GENERATION_APPROVAL.md` — domain reference; verify body against source and tests
- `docs/SCHEDULE_GENERATION_REVIEW_AND_COMMIT.md` — domain reference; verify body against source and tests
- `docs/SCHEDULE_PERSISTENCE_WRITER_INVENTORY.md` — domain reference; verify body against source and tests
- `docs/SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md` — domain reference; verify body against source and tests
- `docs/SMART_ROSTER_ANALYZE_GENERATOR.md` — domain reference; verify body against source and tests
- `docs/SYNC_RELIABILITY.md` — domain reference; verify body against source and tests
- `docs/SYNTHETIC_ROSTER_TEST_CORPUS.md` — domain reference; verify body against source and tests
- `docs/UNIVERSAL_GENERATOR_SPEC.md` — domain reference; verify body against source and tests
- `docs/UNIVERSAL_ROSTER_INTELLIGENCE_MASTER_PLAN.md` — domain reference; verify body against source and tests
- `docs/universal-generator-calendar-adapter.md` — domain reference; verify body against source and tests
- `docs/workforce/CALENDAR_EVENT_IDENTITY_AND_VERIFICATION.md` — domain reference; verify body against source and tests

### Workforce, identity, product, quality and operations (29)

- `docs/flexible-workforce/ACCEPTANCE_TESTS.md` — domain reference; verify body against source and tests
- `docs/flexible-workforce/ARCHITECTURE.md` — domain reference; verify body against source and tests
- `docs/flexible-workforce/DATA_MODEL.md` — domain reference; verify body against source and tests
- `docs/flexible-workforce/README.md` — local navigation/module overview
- `docs/flexible-workforce/REQUIREMENTS.md` — domain reference; verify body against source and tests
- `docs/flexible-workforce/ROADMAP.md` — domain reference; verify body against source and tests
- `docs/flexible-workforce/TRACEABILITY_MATRIX.md` — domain reference; verify body against source and tests
- `docs/google/GOOGLE_FUNCTION_ACCEPTANCE_MATRIX.md` — domain reference; verify body against source and tests
- `docs/identity/PUBLIC_AUTHENTICATION_AND_ACCOUNT_LIFECYCLE.md` — domain reference; verify body against source and tests
- `docs/identity/README.md` — local navigation/module overview
- `docs/operations/README.md` — local navigation/module overview
- `docs/operations/ZERO_COST_OPERATIONS_AND_OBSERVABILITY.md` — domain reference; verify body against source and tests
- `docs/platform/INSTALLATION_AND_RELEASE_MATRIX.md` — domain reference; verify body against source and tests
- `docs/platform/README.md` — local navigation/module overview
- `docs/product/PRODUCT_SCOPE_AND_USER_MODES.md` — domain reference; verify body against source and tests
- `docs/product/README.md` — local navigation/module overview
- `docs/product/USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md` — domain reference; verify body against source and tests
- `docs/quality/END_TO_END_TEST_STRATEGY.md` — domain reference; verify body against source and tests
- `docs/quality/README.md` — local navigation/module overview
- `docs/workforce/ASSIGNMENT_CALCULATION_AND_MONTHLY_STATEMENT.md` — domain reference; verify body against source and tests
- `docs/workforce/AUTHORITATIVE_TIMEZONE_CONFIGURATION.md` — domain reference; verify body against source and tests
- `docs/workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md` — domain reference; verify body against source and tests
- `docs/workforce/MONTHLY_STATEMENT_API.md` — domain reference; verify body against source and tests
- `docs/workforce/PERSONAL_SHIFT_PAY_ESTIMATES.md` — domain reference; verify body against source and tests
- `docs/workforce/PERSONAL_SHIFT_PAY_STATEMENTS.md` — domain reference; verify body against source and tests
- `docs/workforce/README.md` — local navigation/module overview
- `docs/workforce/RULE_CONFLICT_AND_PRECEDENCE_POLICY.md` — domain reference; verify body against source and tests
- `docs/workforce/SHIFT_PAY_CALCULATION_HISTORY.md` — domain reference; verify body against source and tests
- `docs/workforce/SHIFT_PAY_LIFECYCLE.md` — domain reference; verify body against source and tests

### Other docs, wiki, historical audits and module READMEs (63)

- `docs/API_AND_INTEGRATION_CONTRACTS.md` — domain reference; verify body against source and tests
- `docs/API_FOUNDATION.md` — domain reference; verify body against source and tests
- `docs/APP_WIDE_UX_REDESIGN.md` — domain reference; verify body against source and tests
- `docs/CI_AUTO_DETECTION.md` — domain reference; verify body against source and tests
- `docs/COMPLETION_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/DELIVERY_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/DOCUMENTATION_MASTER_INDEX.md` — domain reference; verify body against source and tests
- `docs/DURABLE_HISTORY_AND_RESUME.md` — domain reference; verify body against source and tests
- `docs/END_TO_END_ACCEPTANCE_MATRIX.md` — domain reference; verify body against source and tests
- `docs/END_TO_END_COMPLETION_AUDIT_2026-11-23.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/END_TO_END_COMPLETION_PLAN_2026-11-24.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/END_TO_END_COMPLETION_PLAN_2026-11-25.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/END_TO_END_REPOSITORY_AUDIT.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/END_TO_END_WORKFLOW.md` — domain reference; verify body against source and tests
- `docs/GOOGLE_SETUP.md` — domain reference; verify body against source and tests
- `docs/IMPLEMENTATION_BOUNDARY_AUDIT_2026-11-24.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/IMPLEMENTATION_EVIDENCE.md` — domain reference; verify body against source and tests
- `docs/INSTALLATION_AND_USER_GUIDE.md` — domain reference; verify body against source and tests
- `docs/INSTALLATION_RELEASE_READINESS.md` — domain reference; verify body against source and tests
- `docs/INTEGRATION_STATUS.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md` — domain reference; verify body against source and tests
- `docs/MODULE_CATALOG.md` — domain reference; verify body against source and tests
- `docs/NEW_APP_STRUCTURE_TH.md` — domain reference; verify body against source and tests
- `docs/NOTIFICATION_OUTBOX.md` — domain reference; verify body against source and tests
- `docs/ORGANIZATION_MEMBER_MANAGEMENT.md` — domain reference; verify body against source and tests
- `docs/PLATFORM_SUPPORT.md` — domain reference; verify body against source and tests
- `docs/PROJECT_AUDIT.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/PR_DELIVERY_TRACKER_2026-11-24.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/PR_DELIVERY_TRACKER_2026-11-25.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/PUBLIC_GOOGLE_AUTH_READINESS.md` — domain reference; verify body against source and tests
- `docs/README.md` — local navigation/module overview
- `docs/REMAINING_WORK_INDEX.md` — domain reference; verify body against source and tests
- `docs/REPOSITORY_AUDIT.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/SCE_3_0_DELIVERY_ROADMAP.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/SCE_3_0_IMPLEMENTATION_MAP.md` — domain reference; verify body against source and tests
- `docs/SCE_3_0_SYSTEM_DESIGN.md` — domain reference; verify body against source and tests
- `docs/SHIFT_PAY_RULES.md` — domain reference; verify body against source and tests
- `docs/SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md` — domain reference; verify body against source and tests
- `docs/SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md` — domain reference; verify body against source and tests
- `docs/TESTING_AND_RELEASE_ACCEPTANCE.md` — domain reference; verify body against source and tests
- `docs/WEB_PUSH_NOTIFICATIONS.md` — domain reference; verify body against source and tests
- `docs/project/LIVE_PROJECT_STATUS_2026-11-28.md` — dated status or planning evidence; treat as historical until SHA-verified
- `docs/project/REMAINING_ACCEPTANCE_2026-11-28.md` — domain reference; verify body against source and tests
- `docs/wiki/ARCHITECTURE.md` — domain reference; verify body against source and tests
- `docs/wiki/CODING_STANDARDS.md` — domain reference; verify body against source and tests
- `docs/wiki/CONTRIBUTING.md` — domain reference; verify body against source and tests
- `docs/wiki/PLUGIN_SDK_V3.md` — domain reference; verify body against source and tests
- `docs/wiki/PUBLIC_API_V3.md` — domain reference; verify body against source and tests
- `docs/wiki/README.md` — local navigation/module overview
- `docs/wiki/RELEASE_PROCESS.md` — domain reference; verify body against source and tests
- `docs/wiki/RULE_ENGINE_SPEC.md` — domain reference; verify body against source and tests
- `docs/wiki/SECURITY_AND_PRIVACY.md` — domain reference; verify body against source and tests
- `docs/wiki/TESTING_GUIDE.md` — domain reference; verify body against source and tests
- `docs/wiki/VERSION_3_ARCHITECTURE.md` — domain reference; verify body against source and tests
- `docs/wiki/v2/README.md` — local navigation/module overview
- `ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md` — local navigation/module overview
- `lib/features/dashboard/README.md` — local navigation/module overview
- `lib/features/employees/README.md` — local navigation/module overview
- `lib/features/google_drive/README.md` — local navigation/module overview
- `lib/features/shift_exchange/README.md` — local navigation/module overview
- `lib/features/shift_templates/README.md` — local navigation/module overview
- `scripts/runtime/README.md` — local navigation/module overview
- `tool/schedule_cas_spike/README.md` — local navigation/module overview

## 3. Canonical authority map (proposed)

| Topic | Canonical owner | Supporting documents | Boundary |
|---|---|---|---|
| Product identity, scope and modes | `docs/product/PRODUCT_SCOPE_AND_USER_MODES.md` | user journeys, root README | Product intent, public name, acronym, codename, supported user modes. |
| User journeys and capability boundaries | `docs/product/USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md` | UX redesign, installation guide, feature docs | User-visible flow, roles, permissions and states. |
| System context and bounded contexts | `docs/architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md` | architecture README, module catalog | System boundaries; label implemented/partial/planned/external. |
| Module boundaries and dependencies | `docs/architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md` | root ARCHITECTURE, SDD, wiki architecture | Target and migration rules; imports/tests establish actual state. |
| Architecture decisions | `docs/adr/*` | ADR template and architecture docs | Accepted decisions only; record supersession and status. |
| Roster parser protocol and provenance | `docs/ROSTER_PARSER_RELIABILITY_SPEC.md` + `docs/ROSTER_PROVENANCE_AND_RECONCILIATION.md` | parser foundation, date-first generation, corpus, grid import docs | Source coordinates/raw values, date-first validation, section isolation. |
| Roster intelligence and generator | `docs/UNIVERSAL_ROSTER_INTELLIGENCE_MASTER_PLAN.md` | capability matrix, Universal Generator spec, adapter | Master scope vs protocol details; code/tests prove implementation. |
| Schedule approval and persistence | `docs/SCHEDULE_GENERATION_REVIEW_AND_COMMIT.md` | approval, persistence writer inventory, conditional persistence ADR | Preview/approval, CAS/journal semantics and write safety. |
| Calendar synchronization | `docs/CALENDAR_PREVIEW_AND_SYNC.md` | sync reliability, durable history, shift transaction E2E, ADRs | Preview, confirmation, idempotency, partial failure and recovery. Calendar is a projection, not roster source of truth. |
| Google operation acceptance | `docs/google/GOOGLE_FUNCTION_ACCEPTANCE_MATRIX.md` | Google setup, auth readiness, Google ADRs | Code, automated tests and live-provider checks are separate evidence. |
| Shift transactions | `docs/SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md` | roster transactions/timeline, shift transaction ADR | Give/receive/exchange semantics; color alone is never transaction state. |
| Workforce/compensation policy | `docs/workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md` | flexible-workforce requirements, shift pay rules, precedence | Employment modes, rule ownership and precedence. |
| Shift pay lifecycle and statements | `docs/workforce/SHIFT_PAY_LIFECYCLE.md` | calculation history, monthly statement/API, personal estimates | Confirmed assignments, rounding, immutable issued snapshots and correction history. |
| Identity/account lifecycle | `docs/identity/PUBLIC_AUTHENTICATION_AND_ACCOUNT_LIFECYCLE.md` | Google auth ADR/readiness, backend middleware | Authentication is distinct from authorization; enforce tenant roles server-side. |
| API/integration contracts | `docs/API_AND_INTEGRATION_CONTRACTS.md` | API foundation, backend API docs, routes, migrations | Schemas, error envelopes, idempotency and compatibility; live routes/tests supersede stale prose. |
| Persistence and migrations | `docs/data/DATA_MODEL_AND_MIGRATION_POLICY.md` | backend migrations/schema, persistence writer inventory | Migrations canonical for backend schema; local app storage has adapter-specific contract. |
| AI assistant capability/governance | `docs/ai-assistant/AI_ASSISTANT_CAPABILITY_MATRIX.md` | provider/backend contract, privacy/tool governance, research | AI advisory only; no bypass of user confirmation, authorization or domain rules. |
| Security/privacy | `docs/wiki/SECURITY_AND_PRIVACY.md` | SECURITY.md, AI privacy, auth, backend security, operations | App controls vs vulnerability disclosure policy remain distinct. |
| End-to-end test strategy | `docs/quality/END_TO_END_TEST_STRATEGY.md` | TESTING.md, wiki testing guide, synthetic corpus | Test layers, fixtures, invariants and acceptance. |
| CI/quality policy | `docs/engineering/CI_AND_QUALITY_POLICY.md` | CI auto-detection, workflow README, delivery protocol | Exact PR head and each required check; queued/skipped/unknown are not pass. |
| Platform delivery | `docs/platform/INSTALLATION_AND_RELEASE_MATRIX.md` | DELIVERY_STATUS, install readiness, release process | Supported targets and artifact verification; no deploy claim without deploy SHA. |
| Operations/observability | `docs/operations/ZERO_COST_OPERATIONS_AND_OBSERVABILITY.md` | runtime topology, self-hosted runner | Local-first/zero-cost constraints, backup, restore, monitoring and recovery. |
| Current implementation status | `IMPLEMENTATION_STATUS.md` (after refresh) | implementation evidence, delivery/integration status | Exact main SHA, source/test evidence and workflow run IDs. |
| Requirement traceability | `REQUIREMENTS_TRACEABILITY.md` (after refresh) | domain acceptance matrices | Stable requirement ID → source → test → acceptance evidence → status. |
| Documentation navigation | `DOCUMENTATION_INDEX.md` | nested README files | Single root index; nested indexes remain local navigation. |

## 4. Conflict register

| ID | Conflict/risk | Resolution | Evidence still required |
|---|---|---|---|
| DOC-C01 | Root `MASTER_PLAN`, `ROADMAP`, dated execution roadmap and sprint/version statuses overlap. | PR #476 is merged: product identity/scope → `docs/product/PRODUCT_SCOPE_AND_USER_MODES.md`; foundational principles → `MASTER_PLAN.md`; package acceptance → `ROADMAP.md`; live work → `docs/REMAINING_WORK_INDEX.md`; delivery evidence → `docs/DELIVERY_STATUS.md`. Dated execution/sprint snapshots remain historical. | Validate remaining root sprint/version status files and all index links before marking the topic fully closed. |
| DOC-C02 | Root `ARCHITECTURE`, `SDD`, wiki architecture and SCE 3.0 design repeat architecture. | PR #478 is merged: `docs/architecture/` owns current source-boundary guidance; root/SDD/wiki preserve summary detail; SCE 3.0 design/map and module catalog are dated target/migration snapshots. Current source shows a large shared shell/composition root and active legacy paths. | Generate symbol/import/call-site graph; compare runtime registrations and test ownership before claiming full module isolation. |
| DOC-C03 | Product labels Shift Tools, SCE, Nightingale and Phakphum Calendar vary. | PR #477 is merged: Phakphum Calendar is canonical public product name; Shift Tools remains current README/installed/web display branding; SCE/Nightingale are historical/internal labels. Package/bundle identifiers are recorded as separate stable identities. | Review OAuth provider branding and remaining user-facing surfaces; no provider-side value is inferred or renamed by this documentation pass. |
| DOC-C04 | `BUSINESS_RULES` states mappings while `DATA_MODEL` calls fields proposed. | PR #479 is merged: both documents distinguish profile-specific examples and the legacy ShiftRecord sketch from the current Schedule/ShiftAssignment/ShiftType model; the bundled registry is a non-universal seed with confirmation-required lookup states. | Trace each category/time/color/relationship rule through user configuration, persistence, migrations and source-specific fixtures; no universal mappings are authorized. |
| DOC-C05 | Implementation/traceability snapshots have different dates and SHAs. | PR #480 is merged: the governance traceability matrix keeps dated rows and adds an exact-main live checkpoint; `REMAINING_WORK_INDEX.md` and `DELIVERY_STATUS.md` are the live work/delivery owners; root `IMPLEMENTATION_STATUS.md` and `REQUIREMENTS_TRACEABILITY.md` are historical snapshots. | Revalidate each requirement row against current source, tests, exact-head CI, review/merge and external acceptance; do not promote historical labels. |
| DOC-C06 | ADR identifiers 0012 and 0013 were duplicated across subjects. | The registry now has unique canonical identifiers: ADR-0012 (text-first roster comparison), ADR-0013 (block sync when shift time is unknown), ADR-0015 (timeline persistence; Proposed) and ADR-0016 (shift transaction lifecycle; Accepted). The former duplicate paths are short compatibility notices to ADR-0015/0016. | Registry, canonical ADR files and both compatibility notices were checked on current main. Inbound-reference scan completed 2026-12-27 at main 4411f0b7: 249 Markdown/MDX files, no ADR-0012A/0013A, compatibility notices intact, no broken relative links in root index/governance README. Preserve old paths; do not create A/B identifiers. |
| DOC-C07 | Security/testing/contribution/API docs overlap at root and nested paths. | PR #481 is merged: root SECURITY owns vulnerability disclosure/repository policy; application security/privacy and backend authorization own technical controls; root TESTING/CONTRIBUTING own detailed engineering policy; wiki pages are quick references; cross-system API contracts remain distinct from Laravel route docs and Google adapter foundation. | Exact-head CI passed 6/6. Remaining: verify every inbound/index link and unique requirements across all root/nested security and testing documents before closing the conflict. |
| DOC-C08 | Historical audits and delivery trackers remain indexed beside live docs. | PR #482 is merged: historical banners were added to 28 sprint/version/audit/plan/index documents and root/nested index roles clarified. | Remaining: verify dated banners and inbound links across the remaining audit/plan documents; a banner count is not proof that every historical claim is reconciled. |
| DOC-C09 | AI/Codex memory and prompt instructions may conflict with governed requirements. | PR #483 is merged: the precedence document makes agent memory/prompts advisory and links the main `.ai` memory/prompts and `.codex` guidance. A current-main audit found two missed paths; PR #488 adds precedence notices to `.ai/memory/hospital_profile.md` and `.ai/templates/adr_template.md`. | Verify all agent-note links resolve and no remaining prompt contradicts approved requirements, security, accepted ADRs or current evidence. PR #488 merged 2026-12-20. |
| DOC-C10 | Parser section failure may be misunderstood as a global roster lock. | PR #484 is merged: mixed valid PORTABLE + malformed X-OPD converter regression requires explicit valid inclusion and blocked-section exclusion while preserving diagnostics and provenance. | Exact-head CI passed 14/14. The regression is generated-fixture evidence; verify the permissioned original workbook journey and retain fail-closed behavior when section boundaries are ambiguous. |

## 5. Non-negotiable cross-document invariants

1. Preserve source workbook/sheet/row/column/cell/raw value provenance.
2. Validate date headers before assigning people or shifts.
3. A blank date column remains a source column with provenance; it is not a guessed date and is not silently dropped.
4. Invalid/ambiguous columns must never shift adjacent people or shift values onto another date.
5. A malformed roster section is isolated. Unrelated valid sections remain parseable, editable and usable. No global roster lock for a section-local defect.
6. Give/receive/exchange are explicit domain transactions. Google Calendar sync alone is not transaction fulfillment.
7. Preserve user settings, overrides and transaction history across re-import/re-sync.
8. External writes require preview, explicit confirmation, authorization, idempotency and auditable outcome.
9. Never infer owner, actual worker, pay or transaction state from color alone.
10. CI and release evidence are revision-specific; pending, skipped, missing or unknown are not pass.
11. Do not remove unfinished work, weaken tests or break public contracts to make a gate green.
12. Prefer zero-cost/local-first defaults where secure and reliable; disclose unavoidable external dependencies.

## 6. External research incorporated

Flutter's official architecture guidance recommends separating UI/data concerns, repositories as sources of truth, view models/views, immutable models, dependency injection and testing components separately and together. The guidance explicitly allows adaptation; apply incrementally rather than triggering a wholesale rewrite. Reviewed 2026-11-30: https://docs.flutter.dev/app-architecture/recommendations

Google Calendar incremental sync requires persisted sync tokens, pagination, deleted-entry handling and a full sync after invalidated tokens (HTTP 410). This describes the provider adapter contract; it is not evidence that the current app implements it. Reviewed 2026-11-30: https://developers.google.com/workspace/calendar/api/guides/sync

## 7. DOC-01 / DOC-02 completion state

- DOC-01 path enumeration: complete for the audited tree (207 Markdown/MDX paths).
- DOC-01 provisional purpose classification: complete for every enumerated path.
- DOC-01 content-level disposition and code/test verification: partial; not claimed complete.
- DOC-02 authority map: proposed for review, with one candidate owner per domain.
- DOC-02 conflict register: 10 conflicts recorded.
- Full reconciliation of product/domain/protocol/security/quality specs: not complete.
- Implementation status refresh: deferred until source, tests, migrations and exact-head CI are audited.

## 8. Next evidence work

1. Validate authority candidates against their full bodies and relevant code/tests.
2. Inspect all ADR statuses and resolve duplicate identifiers without destroying history.
3. Audit roster provenance, schedule persistence, shift transactions, shift pay, auth, calendar sync and backend API contracts.
4. Update root index to link this map and label dated status documents historical.
5. Refresh implementation status and traceability only after exact-revision evidence is collected.


## 9. ADR status review — 2026-11-30

The following status labels were read from the ADR files on the audited `main` snapshot. These are document-declared statuses, not independent proof that the implementation conforms.

| Registry key | Historical file | Declared status | Governance interpretation |
|---|---|---|---|
| ADR-0001 | `ADR-0001-project-structure.md` | Accepted | Accepted decision; verify dependency boundaries against current imports. |
| ADR-0002 | `ADR-0002-state-management.md` | Proposed | Not binding; package/version decision remains unconfirmed. |
| ADR-0003 | `ADR-0003-local-storage.md` | Proposed | Not binding; storage package/platform decision remains unconfirmed. |
| ADR-0004 | `ADR-0004-calendar-sync.md` | Accepted | Accepted diff-based sync decision. |
| ADR-0005 | `ADR-0005-google-authentication.md` | Accepted; cross-platform adapter migration in progress | Accepted target contract; migration completion must be evidenced per platform. |
| ADR-0006 | `ADR-0006-drive-file-selection.md` | Proposed | Interim browser is described; official Picker follow-up is not an accepted completed requirement. |
| ADR-0007 | `ADR-0007-sheet-normalization.md` | Accepted | Accepted provider-to-domain normalization boundary. |
| ADR-0008 | `ADR-0008-comparison-before-sync.md` | Accepted | Accepted preview/confirmation pipeline. |
| ADR-0009 | `ADR-0009-managed-calendar-events.md` | Accepted | Accepted managed-event identity contract. |
| ADR-0010 | `ADR-0010-sync-reliability.md` | Accepted | Accepted per-operation retry/history model. |
| ADR-0011 | `ADR-0011-durable-history-storage.md` | Accepted | Accepted bounded SharedPreferences sync-state decision; do not reinterpret as approval for all schedule persistence. |
| ADR-0012 | `ADR-0012-text-first-roster-comparison.md` | Accepted | Accepted text-first comparison; preserve color as metadata, not relationship authority. |
| ADR-0015 | `ADR-0012-timeline-persistence-and-drive-backup.md` | Proposed; implementation and migration gates required | Separate proposal; no production migration/storage change is authorized by this ADR. |
| ADR-0013 | `ADR-0013-block-on-unknown-shift-time.md` | Accepted | Unknown time blocks unsafe Calendar candidate creation. |
| ADR-0016 | `ADR-0013-shift-transactions.md` | Accepted for domain foundation; persistence and server integration pending | Domain lifecycle accepted; does not claim complete persistence/server integration. |
| ADR-0014 | `ADR-0014-multi-source-multi-period-review.md` | Accepted | Accepted multi-source/multi-period review scope. |
| ADR-CSPJ-001 | `CONDITIONAL_SCHEDULE_PERSISTENCE_AND_JOURNAL_DISCOVERY.md` | Proposed; not accepted for production implementation | Capability/prototype work only; no database package or storage engine selected. |

The registry keys above are unique stable references. Historical filenames and their original numeric labels remain unchanged; the former duplicate paths are compatibility notices that link to canonical ADR-0015 and ADR-0016; do not introduce A/B identifiers.

### ADR governance defects to fix

1. **Duplicate identifier 0012:** text-first comparison and timeline persistence both claim ADR-0012.
2. **Duplicate identifier 0013:** unknown shift time and shift transaction lifecycle both claim ADR-0013.
3. ADR-0002, ADR-0003, ADR-0006 and the conditional persistence ADR remain proposals; they must not be cited as accepted implementation mandates.
4. ADR-0011 is specifically about bounded synchronization state and must not be generalized into approval for full roster/schedule persistence.
5. ADR-0013 shift transactions accepts the domain foundation while explicitly leaving persistence and server integration pending. Documentation must preserve this distinction.
6. Keep existing filenames and references stable during remediation. Add a unique ADR registry key and explicit supersession/related-decision links before any renumbering.

**Next action:** migrate inbound references to the unique registry keys, then verify code references and accepted decision implementation in a separate reviewed change.


## 8. New canonical documents added by this reconciliation branch

The 207-file count above is the recursive Markdown/MDX inventory at the recorded `main` baseline SHA. This PR introduces the following six new canonical documents; they are intentionally not counted as baseline files:

| New document | Authority / purpose |
|---|---|
| `docs/domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md` | Observed Laravel transaction decision, sync, verification, fulfillment and authorization state machine |
| `docs/domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md` | Google identity checks, route authentication, organization role guards and tenant isolation |
| `docs/domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md` | Evidence boundaries for local Timeline, Grid import recovery, Drive revisions, canonical Schedule and full backup gaps |
| `docs/protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md` | Actual request-ID transport, diagnostics redaction, current error differences and target normalized contract |
| `docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md` | Product-critical requirement-to-source/test mapping and honest acceptance status |
| `docs/product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md` | Canonical contract for the initial documentation library; authenticated Flutter/Laravel implementation is present in merged PRs #257–#261 |

After merge, the recursive inventory count should be refreshed from the merged tree rather than manually assuming a fixed count. The new documents do not replace the existing canonical product, domain, workforce or protocol specifications; they provide source-level matrices and acceptance boundaries.


## Current main inventory addendum — 2026-12-01

The original inventory above is a dated classification snapshot. A fresh recursive Git tree at main `a6accebc5af256e73cb653817569b1bd57e493ad` contains **221 tracked Markdown/MDX files**, not 207. The eight paths below were added after or omitted from the categorized path list above and must be included in the live authority map:

- `docs/api/DOCUMENTATION_LIBRARY_API_V1.md` — canonical v1 documentation-library API behavior.
- `docs/domain/DOMAIN_RULES_AND_LIFECYCLES.md` — canonical domain lifecycle rules.
- `docs/engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md` — end-to-end execution protocol; subordinate to approved product/domain requirements.
- `docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md` — this inventory and authority map.
- `docs/governance/DOCUMENTATION_RECONCILIATION_BASELINE_2026-11-30.md` — historical reconciliation baseline and acceptance definition.
- `docs/governance/DOMAIN_RULES_RECONCILIATION_2026-11-30.md` — source-reconciled domain conflict register.
- `docs/protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md` — integration protocol and state-machine contracts.
- `docs/security/SAFE_MARKDOWN_RENDERER.md` — safe Markdown rendering security contract.

The original 207-file count remains valid only for its audited snapshot; it must not be repeated as the current count. The eight additions above bring the enumerated tree to 221 files. Re-run the recursive tree inventory after future documentation merges. A path inventory is not equivalent to a full content-to-source verification: DOC-03 through DOC-10 and the conflict register remain open until each document is reconciled with current code, tests, accepted ADRs and external acceptance evidence.


## 10. Current documentation inventory delta — 2026-12-06

The 207-file inventory above is a historical snapshot at `main@66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac`; it is not the current tree count. A fresh recursive tree read at `main@919a370c6242eeda6ac71bb83a610709a459b3c4` finds **236 Markdown/MDX documentation files, one standalone HTML guide (`docs/google-workspace-setup.html`), and one Flutter web app shell (`web/index.html`)** — 237 documentation files plus the app shell.

The 2026-12-02 reconciliation register contains 224 Markdown/MDX paths. The following 12 current Markdown paths were added after that register snapshot. Their initial status was **UNRECONCILED**; PR #341 partially reviews `docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md`, `docs/adr/ORGANIZATION_SCHEDULE_SHARING_AND_MIGRATION.md`, `docs/governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md`, this reconciliation register, `backend/PRODUCTION_DEPLOYMENT.md`, `docs/operations/PRODUCTION_ACCEPTANCE_RUNBOOK.md`, `docs/workforce/CENTRAL_SHIFT_CODE_REGISTRY.md` and `docs/workforce/CROPPED_IMAGE_ROSTER_IMPORT.md`. The remaining new paths stay UNRECONCILED until source, tests, contracts and status are checked:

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

The standalone HTML guide is outside the original Markdown/MDX register scope and requires content review: `docs/google-workspace-setup.html`. `web/index.html` is the Flutter web app shell, not documentation; review it under frontend shell/platform acceptance rather than the documentation register.

This delta is path inventory only. It does not claim that all 236 Markdown/MDX bodies, two HTML documents, or every legacy status snapshot have been reconciled. The current eight-document governance/import reconciliation PR addresses selected high-impact contradictions; row-by-row review remains open.


## 11. Current live inventory delta — 2026-12-20

- Exact inventory baseline: `main@2a180fdcba957d58e95b34b90ed77d40387836c3`.
- Recursive Git tree contains **247 Markdown/MDX files**: **188** under `docs/` and **59** outside `docs/`.
- This supersedes prior count snapshots (207, 221 and 236) for current-tree counting only. Those dated snapshots remain useful historical evidence and are not rewritten.
- The complete current path list is recorded below, grouped by first path component. Every entry is path-verified. **Path verification is not body review**: this addendum does not claim every document is authoritative, current, non-duplicative, or reconciled with implementation/tests.
- Initial content disposition for this fresh delta is `PENDING_CONTENT_AUDIT`. Existing authority candidates in this document remain provisional until the DOC-02 conflict review confirms ownership and DOC-03 links requirements to source/tests/CI/acceptance.
- Immediate audit order: (a) live status and master trackers; (b) product requirements and domain rules; (c) architecture/data/API/security contracts; (d) import/parser and OCR provenance; (e) Schedule/Calendar/transactions/pay; (f) notification/AI/UX; (g) deployment/operations/release; (h) historical snapshots, ADR duplication and navigation links.
- Current implementation checkpoint: PR #469 merged at `2a180fdcba957d58e95b34b90ed77d40387836c3`; PR #464 has new test/manifest fixes but no fresh exact-head CI yet. Open acceptance issues: #358, #417, #418, #419, #420, #421, #422, #423, #424, #425, #426, #427, #448, #457, #459, #460, #461.

### .ai (8)

- `.ai/memory/architecture.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/memory/business_rules.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/memory/decisions.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/memory/hospital_profile.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/prompts/create_feature.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/prompts/fix_bug.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/prompts/review.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.ai/templates/adr_template.md` — path inventoried; body-level reconciliation status unchanged/pending.

### .codex (5)

- `.codex/coding_rules.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.codex/domain.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.codex/project.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.codex/prompts.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `.codex/roadmap.md` — path inventoried; body-level reconciliation status unchanged/pending.

### .github (1)

- `.github/workflows/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### (root) (30)

- `AI_GUIDE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `ARCHITECTURE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `BUSINESS_RULES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `CHANGELOG.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `CODE_STYLE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `CONTRIBUTING.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `DATA_MODEL.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `DISKPATH.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `DOCUMENTATION_INDEX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `IMPLEMENTATION_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `MASTER_PLAN.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `PROJECT_CONSTITUTION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `PROJECT_RULES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `REQUIREMENTS_TRACEABILITY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `ROADMAP.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SDD.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SECURITY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_1_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_2_1_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_2_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_3_1_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_3_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_4_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_5_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `SPRINT_6_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `TESTING.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `VERSION_2_0_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `VERSION_3_0_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `VERSION_4_0_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.

### backend (5)

- `backend/API_DOCUMENTATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `backend/BACKEND_EVOLUTION_BLUEPRINT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `backend/DATABASE_SCHEMA.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `backend/PRODUCTION_DEPLOYMENT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `backend/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### docs (188)

- `docs/AI_ASSISTANT_END_TO_END_COMPLETION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/AI_PROVIDER_RESEARCH_FOUNDATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/AI_ROSTER_ANALYZER_LOGIC_TH.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/AI_SUPPORT_CHAT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/API_AND_INTEGRATION_CONTRACTS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/API_FOUNDATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/APP_WIDE_UX_REDESIGN.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/CALENDAR_PREVIEW_AND_SYNC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/CI_AUTO_DETECTION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/COMPARISON_FOUNDATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/COMPLETION_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/CONFIGURATION_CFG04_SHIFT_ROSTER_BACKEND.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/CONFIGURATION_CFG05_EMPLOYEE_DIRECTORY_BACKEND.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/DELIVERY_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/DOCUMENTATION_MASTER_INDEX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/DURABLE_HISTORY_AND_RESUME.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_ACCEPTANCE_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_COMPLETION_AUDIT_2026-11-23.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_COMPLETION_PLAN_2026-11-24.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_COMPLETION_PLAN_2026-11-25.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_REPOSITORY_AUDIT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_SYNC_COMPLETION_PLAN_2026-11-26.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/END_TO_END_WORKFLOW.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/GOOGLE_SETUP.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/GRID_IMPORT_RECOVERY_AND_CONCURRENCY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/GRID_IMPORT_REVIEW_WORKFLOW.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/HYBRID_ROSTER_AI.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/IMPLEMENTATION_BOUNDARY_AUDIT_2026-11-24.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/IMPLEMENTATION_EVIDENCE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/INSTALLATION_AND_USER_GUIDE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/INSTALLATION_RELEASE_READINESS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/INTEGRATION_STATUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/MODULE_CATALOG.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/NEW_APP_STRUCTURE_TH.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/NOTIFICATION_OUTBOX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ORGANIZATION_MEMBER_MANAGEMENT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PARSER_FOUNDATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PLATFORM_SUPPORT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PROJECT_AUDIT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PR_DELIVERY_TRACKER_2026-11-24.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PR_DELIVERY_TRACKER_2026-11-25.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/PUBLIC_GOOGLE_AUTH_READINESS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/REAL_ROSTER_PROFILE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/REMAINING_WORK_INDEX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/REPOSITORY_AUDIT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/RESEARCH_OS_CALENDAR_BRIDGE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/RI-02_NATIVE_SOURCE_FIDELITY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/RI-03_CONTEXT_SEMANTICS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/RI-04_REVIEW_UX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/RI-05_PDF_TEXT_LAYER_HYBRID.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_CONFIGURATION_AND_SYNC_ROADMAP.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_DATE_FIRST_GENERATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_IMPORT_CONTEXT_INTELLIGENCE_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_KNOWLEDGE_BASE_ARCHITECTURE_TH.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_PARSER_RELIABILITY_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_PHASE_0_SOURCE_AUDIT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_PROVENANCE_AND_RECONCILIATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ROSTER_VERTICAL_LAYOUT_IMPLEMENTATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SCE_3_0_DELIVERY_ROADMAP.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SCE_3_0_IMPLEMENTATION_MAP.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SCE_3_0_SYSTEM_DESIGN.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SCHEDULE_GENERATION_APPROVAL.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SCHEDULE_GENERATION_REVIEW_AND_COMMIT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SCHEDULE_PERSISTENCE_WRITER_INVENTORY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SHIFT_PAY_RULES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SHIFT_PAY_THREE_MODES_AND_PUBLIC_AUTH.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SHIFT_PAY_THREE_MODES_IMPLEMENTATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SMART_ROSTER_ANALYZE_GENERATOR.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SYNC_RELIABILITY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/SYNTHETIC_ROSTER_TEST_CORPUS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/TESTING_AND_RELEASE_ACCEPTANCE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/UNIVERSAL_GENERATOR_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/UNIVERSAL_ROSTER_INTELLIGENCE_MASTER_PLAN.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/USER_CONFIGURABLE_PLATFORM_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/WEB_PUSH_NOTIFICATIONS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0001-project-structure.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0002-state-management.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0003-local-storage.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0004-calendar-sync.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0005-google-authentication.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0006-drive-file-selection.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0007-sheet-normalization.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0008-comparison-before-sync.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0009-managed-calendar-events.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0010-sync-reliability.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0011-durable-history-storage.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0012-text-first-roster-comparison.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0012-timeline-persistence-and-drive-backup.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0013-block-on-unknown-shift-time.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0013-shift-transactions.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0014-multi-source-multi-period-review.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0015-timeline-persistence-and-drive-backup.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ADR-0016-shift-transactions.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/CONDITIONAL_SCHEDULE_PERSISTENCE_AND_JOURNAL_DISCOVERY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/ORGANIZATION_SCHEDULE_SHARING_AND_MIGRATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/adr/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ai-assistant/AI_ASSISTANT_CAPABILITY_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ai-assistant/AI_PRIVACY_AND_TOOL_GOVERNANCE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ai-assistant/AI_PROVIDER_AND_BACKEND_CONTRACT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ai-assistant/AI_RESEARCH_AND_REPORTS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ai-assistant/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/api/DOCUMENTATION_LIBRARY_API_V1.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/architecture/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/architecture/RUNTIME_AND_DEPLOYMENT_TOPOLOGY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/ci/SELF_HOSTED_WINDOWS_RUNNER.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/data/DATA_MODEL_AND_MIGRATION_POLICY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/data/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/domain/DOMAIN_RULES_AND_LIFECYCLES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/engineering/CHANGE_DELIVERY_PROTOCOL.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/engineering/CI_AND_QUALITY_POLICY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/engineering/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/ACCEPTANCE_TESTS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/ARCHITECTURE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/DATA_MODEL.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/REQUIREMENTS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/ROADMAP.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/flexible-workforce/TRACEABILITY_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/google/GOOGLE_FUNCTION_ACCEPTANCE_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/BRANCH_INVENTORY_2026-12-04.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/BRANCH_REFERENCE_INVENTORY_2026-12-10.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/DOCUMENTATION_RECONCILIATION_BASELINE_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/DOCUMENTATION_RECONCILIATION_REGISTER_2026-12-02.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/DOCUMENT_CONTROL_AND_STATUS_POLICY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/DOMAIN_RULES_RECONCILIATION_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/identity/PUBLIC_AUTHENTICATION_AND_ACCOUNT_LIFECYCLE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/identity/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/operations/PRODUCTION_ACCEPTANCE_RUNBOOK.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/operations/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/operations/ZERO_COST_OPERATIONS_AND_OBSERVABILITY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/platform/INSTALLATION_AND_RELEASE_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/platform/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/product/ADAPTIVE_FULL_SCREEN_WORKSPACE_ACCEPTANCE_MATRIX.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/product/ADAPTIVE_FULL_SCREEN_WORKSPACE_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/product/PRODUCT_SCOPE_AND_USER_MODES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/product/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/product/USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/project/LIVE_PROJECT_STATUS_2026-11-28.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/project/REMAINING_ACCEPTANCE_2026-11-28.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/quality/END_TO_END_TEST_STRATEGY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/quality/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/security/SAFE_MARKDOWN_RENDERER.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/universal-generator-calendar-adapter.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/ARCHITECTURE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/CODING_STANDARDS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/CONTRIBUTING.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/PLUGIN_SDK_V3.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/PUBLIC_API_V3.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/RELEASE_PROCESS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/RULE_ENGINE_SPEC.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/SECURITY_AND_PRIVACY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/TESTING_GUIDE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/VERSION_3_ARCHITECTURE.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/wiki/v2/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/ASSIGNMENT_CALCULATION_AND_MONTHLY_STATEMENT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/AUTHORITATIVE_TIMEZONE_CONFIGURATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/CALENDAR_EVENT_IDENTITY_AND_VERIFICATION.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/CENTRAL_SHIFT_CODE_REGISTRY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/CROPPED_IMAGE_ROSTER_IMPORT.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/MONTHLY_STATEMENT_API.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/PERSONAL_SHIFT_PAY_ESTIMATES.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/PERSONAL_SHIFT_PAY_STATEMENTS.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/RULE_CONFLICT_AND_PRECEDENCE_POLICY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/SHIFT_PAY_CALCULATION_HISTORY.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `docs/workforce/SHIFT_PAY_LIFECYCLE.md` — path inventoried; body-level reconciliation status unchanged/pending.

### integration_test (1)

- `integration_test/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### ios (1)

- `ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### lib (5)

- `lib/features/dashboard/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `lib/features/employees/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `lib/features/google_drive/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `lib/features/shift_exchange/README.md` — path inventoried; body-level reconciliation status unchanged/pending.
- `lib/features/shift_templates/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### scripts (1)

- `scripts/runtime/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### services (1)

- `services/roster_analyzer/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

### tool (1)

- `tool/schedule_cas_spike/README.md` — path inventoried; body-level reconciliation status unchanged/pending.

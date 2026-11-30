# Master Work Index — live status 2026-11-30

## Latest verified checkpoint — PR #249 merged

- Latest verified main SHA before this Shift Pay delivery branch: a35b8c9558b30550a4a5ba7e2185f310163b41d7.
- PR #249 Personal-only Shift Pay statements merged at this SHA. Exact-head CI passed 19/19; post-merge CI on this main SHA passed 18/18.
- PR #248 Personal Shift Pay estimates merged at parent SHA 94723d538e84a2fef47c0a17f80dcce7de367bba. Exact-head CI passed 19/19; post-merge CI passed 18/18.
- PR #251 is the current Shift Pay personal-statement delivery branch; no other open PRs were found before opening it.
- Main CI is green, but production release is not established: GitHub Pages deployment and deployed-SHA verification were SKIPPED because ORGANIZATION_API_BASE_URL is not configured as HTTPS. The Windows production release artifact was also SKIPPED by the backend guard. Android, iOS, Linux, and macOS production artifacts were not accepted by the Final Gate. Do not report a production deployment or installable production release.
- Main branch protection is disabled: GitHub reports protected=false and required_status_checks enforcement_level=off with no required contexts. This needs repository-owner/admin configuration; a green workflow does not protect main from unverified direct changes.
- Repository tree inventory at this checkpoint: 1,152 files, 207 Markdown files, 34 database migrations, 237 test files, and 23 GitHub Actions workflow files. This is a structural inventory, not a claim that every Markdown file has been reconciled.

## Workstream status

| Workstream | Status | Verified implementation | Remaining acceptance or gaps |
|---|---|---|---|
| Calendar and Duty Roster | Partially complete | Monthly/weekly/yearly UI foundations, schedule persistence, import/review workflows, parser and sync/transaction foundations exist in source and tests. | Real user workbook acceptance, six-month multi-department schedules, all date/parser edge cases, cross-month weekly/yearly acceptance, and override preservation across real Google sync. |
| Shift Pay and Workforce | Partially complete | Personal/Organization/Hybrid profiles and rules, approved work confirmations, assignment-bound immutable calculation snapshots, correction history, organization statements, personal estimates, and private Personal-only statement issue/history/correction API are implemented. | Personal statement CSV/PDF and correction UI, break/overtime/holiday policies, partial-month salary policy, recipient-linked per-task transfer evidence, production-database concurrency, and full offline/all-mode acceptance. |
| Authentication and Organization | Partially complete | Authenticated API, basic Google identity flow, organization membership/role authorization and tenant-scoped APIs exist. | Real public OAuth client IDs/origins/redirects/consent, ordinary non-owner account and device acceptance, and complete refresh/session/logout lifecycle acceptance. |
| Google Calendar and Drive | Partially complete | OAuth scope routing, Calendar sync workflows, durable sync history/retry foundations, Drive integration and local schedule provenance exist. | Live provider acceptance, conflict/recovery/resume against real accounts, Drive revision restore, real OAuth setup, and proof overrides survive real resync. |
| AI Assistant | Partially complete | Local deterministic/offline topic-answer foundation exists. | Authenticated server-side model/provider runtime, user-consented context, tenant authorization, prompt-injection controls, retention/privacy controls, and verifiable source citations. |
| Notifications and Background Services | Partially complete | Web Push subscription, VAPID encryption, outbox/delivery records, retry and expired-subscription handling have code/tests. | Real VAPID secrets, scheduler/worker operations, browser/device delivery acceptance, notification preferences, and native local/background notification acceptance. |
| UI and UX | Partially complete | Responsive application surfaces, roster/calendar views, settings workflows, and loading/error states exist. | Full mobile/tablet/desktop acceptance, accessibility, Thai/English completeness, and real-device performance/usability checks. |
| Backend, Database and API | Partially complete | Laravel API, migrations, tenant authorization, validation, idempotency, immutable snapshots, correction history, and API regression tests exist. | Production database locking/concurrency acceptance, backup/restore drills, operational observability, shared-backend deployment, and end-to-end error/recovery acceptance. |
| Documentation and Release | Partially complete | 205 Markdown files and platform/workflow documentation exist; recent Shift Pay contracts are documented. | Reconcile stale dated status documents, audit all Markdown for contradictions, complete admin/backup/restore guides, configure HTTPS backend, publish Pages, produce signed/verified production artifacts, and verify deployed SHA. |

Status definitions:
- Complete: source implementation and required automated acceptance are verified for the stated scope.
- Partially complete: implementation exists but one or more user, platform, security, integration, or production acceptance gates remain.
- Missing: no implementation was found for the stated requirement.
- Broken: source or tests demonstrate a regression/failure.
- Needs production acceptance: CI/build evidence exists but real credentials, providers, database, device, installation, or deployment have not been verified.

## Immediate execution queue

1. Continue reconciling stale dated project/status documents; retain older checkpoints as history, never as current status.
2. Complete offline PDF font availability for Personal-only statements and verify CSV/PDF/correction actions on supported platforms.
3. Complete recipient-linked per-task transfer evidence and statement reconciliation without trusting sender-side task quantities.
4. Design configurable break/overtime/holiday and partial-month salary policies. Do not hard-code statutory labor rules or infer policy without an explicit accepted rule.
5. Implement the authenticated AI backend/provider contract with offline fallback, privacy/consent, prompt-injection defenses, and verifiable citations.
6. Complete public Google OAuth configuration and ordinary-user acceptance on each supported platform.
7. Complete real Web Push delivery, notification preferences, backup/restore, and Drive revision recovery.
8. Configure a zero-cost HTTPS shared backend and production deployment, verify published SHA and artifacts, and enable main branch protection with exact required checks.

## Release and governance gates

- Exact-head CI must be re-fetched after every commit; historical green results never apply to a moved SHA.
- A successful build or a successful workflow containing a skipped deployment/artifact step is not a production release.
- Current main post-merge CI: 18/18 completed success on 38a81c7e64c22dcdb5bbe7af29021c11b33e8427. Final Gate explicitly reports Pages deployment and Windows production artifact as SKIPPED because no valid HTTPS shared-backend URL is configured.
- Do not merge when a required check is pending, failed, skipped, missing, or unknown.
- Branch protection is currently disabled. Repository owner/admin action is required to enable enforcement; do not represent this as completed.
- Keep this file as the live execution index. Dated checkpoints below are historical records only and must not override this live section.

---

## Historical checkpoint — PR #246 merged; correction-chain UI then in progress

- Current main baseline: `e305df209f7bb193482c693ccd25a25f13798b7e` (PR #246 squash merge); post-merge checks completed successfully 9/9.
- PR #246 provides append-only, owner-scoped correction links between immutable calculation snapshots, idempotency, and same-assignment/date context validation; exact-head checks passed 10/10 before merge.
- Existing PR #247 was opened in the previous execution for the initial read-only Flutter correction-history UI. This continuation adds multi-step chain navigation and regression tests on the same branch; no additional PR is being opened.
- Branch: `feat/shift-pay-correction-history-ui-2026-11-30`. The UI loads each adjacent correction edge lazily, navigates original → replacement → subsequent replacement, displays incoming links, and prevents revisiting a snapshot already in the current path. No snapshot mutation or correction-write action is exposed.
- Added widget coverage for a three-snapshot correction chain and for the unconfigured-backend state. Exact-head CI must be rerun for the latest branch SHA; earlier results do not apply.
- Remaining Shift Pay gaps: Personal-only statement issuance, all-mode/offline acceptance, recipient-linked per-task transfer evidence, break/overtime and partial-month salary policies, production-database concurrency acceptance, and deployed-backend/provider acceptance.
- Public OAuth configuration and non-owner login acceptance, live Google provider tests, AI server runtime, and production release acceptance remain open. Skipped production artifacts/deployment remain SKIPPED, not PASS.

## Historical execution checkpoint — PR #245 merged (2026-11-30)\n\n- PR #245 added authenticated employee-only statement history API, Settings card, CSV/PDF export, and privacy tests. Its post-merge checks for `20ec24e4f2cd85a6dc33761fafed959f14ea37aa` completed successfully: 18/18.\n- PR #244 bound calculation snapshots to independently approved canonical assignments; PR #243 added cross-tenant authorization regression tests.\n\n## Latest execution checkpoint — PR #228 merged (2026-11-28)

- Current baseline: `main` SHA `7e87c22f5dae803087f0b4463d0aa20a32193729`.
- PR #228 is merged at this SHA; its exact head passed 3/3 observed exact-head workflows (Dependency Security, Auto Detect CI, Cross-platform Runtime).
- Post-merge main CI is not yet fully complete at this checkpoint: Dependency Security passed; Auto Detect CI and Cross-platform Runtime were still running. Re-fetch exact SHA runs before declaring green.
- The previous PR #228-open checkpoint above is historical and superseded by this section.
- Next product priorities remain Shift Pay end-to-end UI and confirmed-assignment/monthly statement integration; public Google OAuth onboarding; AI Assistant runtime; and backend/deployment plus provider/device acceptance. See the detailed acceptance checklist.


- Current baseline observed: main `44a5c7814eb34eaaf79e807a93f56c1083ff9b8c` after PR #224 merged; PR #226 is also merged at parent main SHA `f1cfb6e20afd3d0130f3d8488759a76f2aa32137`.
- Main post-merge CI for `f1cfb6e20afd3d0130f3d8488759a76f2aa32137` completed successfully: 11/11 workflows, including Final Gate, Windows, Web build, Android, iOS, macOS, Linux, Cross-platform Runtime, Auto Detect CI, Dependency Security and Dart Format Baseline Audit.
- PR #228 is the remaining open documentation reconciliation PR; its current checkpoint and PR description must be refreshed to the new main SHA before merge.
- Use [Live Project Status](project/LIVE_PROJECT_STATUS_2026-11-28.md), [Completion Status](COMPLETION_STATUS.md), and [Remaining Acceptance](project/REMAINING_ACCEPTANCE_2026-11-28.md) for the current state.
- Historical PR lists and dated work-package snapshots below are retained as history; they are not a live statement of open PRs or current CI. Do not treat closed/superseded PRs or old green checks as current evidence.

---

# Remaining Work Index — 2026-11-27

This is the concise execution checklist. The detailed design and test criteria are in the linked documents.

## Live execution checkpoint — 2026-11-27

- Audited main SHA: `68ef85361c2d08e2970160a36475592010d908f7`.
- PR #192 is the integration branch for universal roster work: horizontal/vertical parser, XLSX scanner, source provenance, review and row correction are being kept in one workflow.
- PR #200 is superseded by the integrated implementation in #192; do not merge both parser branches.
- PR #199 orientation primitives and tests are being consolidated into #192; do not merge a duplicate foundation.
- PR #191 and #196 remain independent notification and Calendar Sync foundations.
- PR #201 adds deterministic equal-specificity Shift Pay rule conflict handling; it remains Draft until exact-head Dart/backend CI and review pass.
- Exact-head CI on the current #192 branch must be re-fetched after the latest commit; previous green results do not apply to a moved head.
- Original X-OPD November 2569, 16 Nov–15 Dec 2569 and US Clinic ภปร.4 workbooks are not available for actual-file acceptance.
- See `COMPLETION_STATUS.md` and `IMPLEMENTATION_EVIDENCE.md` for live status and evidence boundaries.


## Shift Pay delivery history — foundations merged; acceptance gaps remain

- Latest full working-branch CI checkpoint before the transfer-reconciliation locking hardening: `c49a577925596f38caaea2a2409215feac8b4656`, 13/13 check-runs passed including 967 Windows PowerShell runtime tests. Every subsequent commit must be revalidated at its own exact SHA; this is not evidence for the current head.

- [x] Add versioned personal/organization employment-compensation profiles with effective dates, idempotency, owner/admin authorization, and legacy rule-classification compatibility.
- [x] Keep employment relationship, employment term, compensation basis, payment frequency, and Personal / Organization / Hybrid rule-source mode separate.
- [x] Add the Flutter settings form for personal and organization profiles. Organization mode filters to owner/admin organizations, selects active members, and sends tenant/member scope to server authorization.
- [x] Add the Personal / Organization / Hybrid rule editor in Settings, including Hybrid priority, currency/precision, per-shift type/day-category/dimension rules, and manager-only organization rule editing.
- [x] Add inclusive effective-from/effective-to dates to personal and organization rule validation, calculation matching, and the Settings editor; API and Flutter tests cover date boundaries and reversed intervals.
- [x] Add `expected_version` fencing and transactional row locks to personal and organization rule-profile writes; stale updates return 409. Add tests for stale versions and incomplete compensatory-weekday rules.
- [x] Add fail-closed canonical roster assignment identity matching for ordinary (non-transfer) shifts. This is identity resolution only, not proof of work.
- [x] Add organization-scoped work-confirmation API: manager-owned canonical Schedule link, employee self-attestation, independent owner/admin review, append-only lifecycle events, idempotency, timezone/shift-end validation, and schedule-revision fencing.
- [x] Add Flutter Settings journey for organization selection, own-assignment filtering, member submission, manager queue, approve, and reason-required reject.
- [x] Add a Flutter evidence mapper and statement-builder safeguard for approved ordinary work confirmations with independent reviewer, exact schedule/date/employee/shift/location, UTC timestamps, and matching schedule generation/fingerprint.
- [x] Add organization monthly statement API and Settings UI: manager-only issue/list/detail, immutable snapshots, effective-dated profile resolution, decimal reconciliation, idempotency, and reasoned correction versions. See [Monthly Statement API](workforce/MONTHLY_STATEMENT_API.md).
- [x] Integrate recipient-side transfer evidence into statements only when all transaction legs are completed and fulfilled by the active recipient account, recipient audit chronology is valid, Google event mapping is verified, and the source Schedule fingerprint is unchanged. Incomplete or legacy evidence remains fail-closed.
- [x] Serialize statement issuance against concurrent transfer fulfillment, Calendar verification, recipient membership changes, and source Schedule updates by locking the relevant transaction/transfer, Schedule, membership, audit-event, and Calendar mapping rows during reconciliation. Production-database concurrency acceptance remains open.
- [x] Resolve per-shift-type rule dimensions and Personal / Organization / Hybrid source precedence into statement lines, including fail-closed source selection and immutable rule/version snapshots.
- [x] Add employee-submitted, manager-approved actual-hour evidence and hourly statement calculation; scheduled shift duration is never substituted.
- [x] Add manager-approved workday units, deduplication across multiple shifts on one date, and daily-rate aggregation capped at one full workday.
- [x] Add employee-reported task descriptions/units and independent manager-accepted task units; calculate per-task statement lines from accepted units only, with API, statement and Flutter review-flow tests.
- [ ] Add break/overtime policies and partial-month salary proration.
- [x] Add reason-required correction UI and copy-CSV export from the immutable statement snapshot with formula-injection-safe text cells.
- [x] Add downloadable CSV and Thai-capable PDF exports from the immutable statement snapshot, in addition to safe CSV copy.
- [ ] Complete full correction/reconciliation UI acceptance and deployed-backend export acceptance across supported platforms.
- [ ] Pass backend migration, concurrency, Flutter cross-platform, and live deployed-backend acceptance for the exact final branch SHA.

## P0 — Shift Pay end-to-end completion

Merged foundations: Personal / Organization / Hybrid domain model and source resolution (#181), profile/rule persistence (#183), calculation API and immutable snapshots (#186), and subsequent conflict/source-selection work. These are implementation foundations, not a completed user journey.

- [x] Add first-run Personal / Organization / Hybrid mode selection and a guided first-save flow in Settings.
- [x] Ensure Personal rule setup and persistence works without organization membership or backend organization context; Personal-only statement issuance/history is now merged in PR #249. Personal statement export formats and correction actions in the UI remain open.
- [x] Complete organization role checks and tenant-isolation negative tests across compensation profiles/effective lookup, work-confirmation queue/submission/approval, and monthly-statement list/read/correction endpoints.
- [x] Connect approved ordinary confirmations and fully verified recipient transfers to resolved rules for per-shift/monthly-salary calculations; hourly and daily use independent manager-approved actual-hours/workday units, while hourly/daily transfers remain fail-closed.
- [x] Bind existing immutable, idempotent calculation snapshots to verified canonical assignment identity and preserve the canonical Schedule generation/fingerprint.\n- [x] Add backend append-only correction links between immutable calculation snapshots, with owner-scoped reads, reason, idempotency, and same-date/assignment-context validation.\n- [x] Add Flutter correction-history UX and full correction-chain navigation.
- [ ] Complete production-database concurrency acceptance and deployed-backend verification.
- [x] Add organization monthly statement API and Settings issue/read/correction UI, verified transfer inclusion, duty-type rule resolution, Personal / Organization / Hybrid precedence, hourly and daily actual-work evidence, and CSV/PDF exports.
- [x] Complete ordinary hourly and daily actual-work evidence and manager-accepted per-task quantities/exports; Personal-only statement issue/history API and UI are merged in PR #249. Recipient-linked per-task transfer evidence and deployed acceptance remain open.
- [ ] Complete full end-to-end tests for all three modes, migrations, history, conflict handling and offline/sync behavior.
- [x] Persist employment relationship, engagement term, compensation basis, and payment-frequency dimensions with legacy `employment_type` compatibility; connect monthly-salary, hourly, daily, per-shift, and manager-accepted per-task bases to statement lines. Project fees and commission remain gated on missing evidence.

## P0 — Required for a genuinely usable AI Assistant

- [x] Re-audit current AI Support wiring and prove the local deterministic request path.
- [x] Implement initial local/offline topic answers with versioned source-document attribution; full dynamic documentation retrieval remains open.
- [ ] Add real server-side provider readiness and at least one owner-approved live provider integration if live AI is advertised.
- [ ] Add authenticated backend execution, organization/roster authorization, tenant isolation, quotas, timeouts, and safe errors.
- [ ] Connect only user-selected roster context with explicit consent and data minimization.
- [ ] Keep deterministic parsing authoritative; AI suggestions require source evidence and user review.
- [ ] Implement real external research retrieval and verifiable citations before advertising AI Research.
- [ ] Add bounded read-only tools, then preview/confirmation for any write action; never bypass calendar sync confirmation.
- [ ] Define conversation/report retention, deletion, privacy, audit, and prompt-injection defenses.
- [ ] Pass normal-user, offline, provider-failure, security, no-write, and deployed-runtime tests.

Detailed plan: [AI Assistant end-to-end completion](AI_ASSISTANT_END_TO_END_COMPLETION.md).

## P0 — Required for public-user access

- [x] Consolidate authentication behavior behind one `GoogleAuthGateway`; `GoogleAuthenticationService` delegates as a compatibility adapter.
- [x] Separate basic identity login from optional Google API scopes and request feature scopes at point of use.
- [x] Add fail-closed runtime diagnostics for missing/malformed Web, iOS, and macOS OAuth client IDs.
- [ ] Configure real OAuth client IDs, origins, and redirect URIs; iOS/macOS Info.plist values remain placeholders.
- [ ] Complete Google consent publication/verification steps as required.
- [ ] Verify login with a non-owner, non-tester Google account.
- [ ] Verify each platform's OAuth, refresh, sign-out, and secure-storage lifecycle.

## P0 — Required before claiming installable production releases

- [ ] Android production signing and clean-install verification.
- [ ] iOS signing/provisioning and real-device installation verification.
- [ ] Windows/Linux package and dependency verification.
- [ ] Web Pages deployment and exact deployed-SHA verification.
- [ ] Decide whether macOS is in supported release scope; document actual signing/notarization state.
- [ ] Publish versioned release notes, checksums, and install guide.

## P1 — Repository reconciliation and release hardening

- [x] PR #181 Shift Pay three-mode source-resolution foundation is merged; its later acceptance gaps remain tracked above.
- [ ] PR #178 was closed without merge. Compare its intended documentation changes with current `main`; reopen only if a specific still-missing requirement is found.
- [ ] PR #180 was closed without merge. The current documentation tree exists; verify whether any unique intended content was lost before proposing a replacement. Do not rebase the closed PR.
- [ ] Verify main branch protection/rulesets and required status-check policy.
- [ ] Ensure deployment gate verifies the Deploy job and published exact SHA, not only parent workflow success.
- [ ] Refresh README/docs index and current implementation/traceability/roadmap snapshots after each merged delivery unit. PR #223 (Google function acceptance matrix) and PR #224 (customizable navigation) are already merged; do not treat them as open work.

## Existing backlog outside the immediate shift-pay/public-auth release scope

These items were previously identified in repository audit documentation and should remain separately prioritized; they are not prerequisites to falsely mark shift-pay or Google Auth complete:

- [ ] Verify deployed Web Push delivery with real VAPID secrets, scheduler and browser/device tests; connect scheduled assignment reminders and delivery-history UI. Native local/background notifications remain unimplemented.
- [ ] Drive revision restore workflow (distinct from read-only history/timeline viewing).
- [ ] Complete cross-month weekly schedule behavior and the year overview.
- [ ] Organization member role changes, soft removal, and reactivation.
- [ ] Responsive UI/performance baselines and production runtime verification.
- [ ] Reconcile automatic GitHub Pages deployment and Final Gate behavior.

## Rules

- A skipped, absent, cancelled, or unknown CI check is not PASS.
- All CI results must match the exact PR head SHA under review.
- No direct push to main and no file deletion.
- Do not deploy or change external OAuth settings without explicit authorization.
- Do not add paid dependencies unnecessarily.

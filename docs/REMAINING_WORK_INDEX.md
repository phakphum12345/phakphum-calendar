# Current execution index — 2026-11-29


## Latest execution checkpoint — 2026-11-29

- Current baseline: `main` SHA `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1`.
- Main contains the verified Shift Pay work-to-payroll lifecycle: employment/compensation profiles, Personal / Organization / Hybrid rule resolution, organization work confirmation and independent review, verified recipient-transfer evidence, immutable organization monthly statements, correction versions, and CSV/PDF exports.
- Working-branch commit `9bb37d3876dffff9134338baef65964fc7dc58b2` has the same source tree as the current main commit and passed 28/28 exact-head check-runs, including Dart/Flutter, PHP/Laravel, Windows, Linux, macOS/iOS unsigned builds, Android APK, Web build, and dependency security.
- Post-merge checks for main SHA `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1` were still running at the latest observation (23 check-runs across overlapping workflows; 8 success, 14 in progress, 1 queued). Do not call post-merge CI green until every required check is terminal and successful.
- A new follow-up branch is based directly on this main SHA for remaining implementation and documentation reconciliation. No follow-up PR has been opened.
- Remaining product/acceptance gaps include break/overtime policy and partial-month salary proration, personal-scope monthly statements, deployed-backend and production-database concurrency acceptance, public OAuth with ordinary users, live Google-account E2E, live AI provider/runtime, real Web Push delivery, Drive revision restore, remaining roster scenarios, and production release/signing/deployment verification.
- [Employment relationship and compensation model](workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md) remains the canonical distinction between engagement relationship, compensation basis, payment frequency, and Personal / Organization / Hybrid rule-source modes.
- Older PR #240/#228 checkpoints below are historical and retained for audit; they are not the current baseline.

## Latest execution checkpoint — PR #228 merged (2026-11-28)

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


## Integrated Shift Pay implementation — current main

- The current main tree includes the implementation described below. Exact-head branch validation passed 28/28 check-runs on `9bb37d3876dffff9134338baef65964fc7dc58b2`; post-merge main checks remain separately pending as recorded above.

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
- [ ] Pass backend migration, tenant-isolation, concurrency, Flutter cross-platform, and live deployed-backend acceptance for the exact final branch SHA.

## P0 — Shift Pay end-to-end completion

Merged foundations: Personal / Organization / Hybrid domain model and source resolution (#181), profile/rule persistence (#183), calculation API and immutable snapshots (#186), and subsequent conflict/source-selection work. These are implementation foundations, not a completed user journey.

- [x] Add first-run Personal / Organization / Hybrid mode selection and a guided first-save flow in Settings.
- [x] Ensure Personal rule setup and persistence works without organization membership or backend organization context; personal-only monthly statement issuance remains open.
- [ ] Complete organization role checks and tenant-isolation negative tests.
- [x] Connect approved ordinary confirmations and fully verified recipient transfers to resolved rules for per-shift/monthly-salary calculations; hourly and daily use independent manager-approved actual-hours/workday units, while hourly/daily transfers remain fail-closed.
- [ ] Persist and read back immutable assignment calculation snapshots with idempotency and correction history.
- [x] Add organization monthly statement API and Settings issue/read/correction UI, verified transfer inclusion, duty-type rule resolution, Personal / Organization / Hybrid precedence, hourly and daily actual-work evidence, and CSV/PDF exports.
- [x] Complete ordinary hourly and daily actual-work evidence; per-task acceptance, personal-only statement issuance, and deployed acceptance remain open.
- [ ] Complete full end-to-end tests for all three modes, migrations, history, conflict handling and offline/sync behavior.
- [x] Persist employment relationship, engagement term, compensation basis, and payment-frequency dimensions with legacy `employment_type` compatibility; connect supported monthly-salary, hourly, daily, and per-shift bases to statement lines. Per-task/project/commission remain gated on missing evidence.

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

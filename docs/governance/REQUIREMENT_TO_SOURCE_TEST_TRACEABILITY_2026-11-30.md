> ## Live reconciliation checkpoint — 2026-12-20 21:20 ICT
>
> - Audited repository baseline: `main@885a750755c52f284d15427a8ace277149c0dc5e` (PR #472 merge followed by canonical DISKPATH refresh).
> - This matrix's original requirement rows and older addenda remain historical until each row is revalidated against current source, tests, exact-head CI, review/merge and external acceptance. Do not promote an old PASS/PARTIAL label automatically.
> - Open acceptance tracks: #358, #417–#427, #448, #457, #459, #460, #461 and #475 (DOC-02). DOC-01 path enumeration/provisional purpose classification is complete for the 247-file Markdown/MDX tree; body-level authority and requirement traceability remain partial.
> - Merged source slice: PR #472 adds generated PDF rotation/CropBox integration coverage; it does not close PDF geometry acceptance #420/#459.
> - Active code PRs: #471 RI-02 embedded XLSX media isolation (8 successes, 1 transient macOS artifact-upload failure due DNS resolution, 4 active/queued; failed job retry requested); #473 Documentation Library staged restore preview (9 successes, 0 failures, 5 active/queued). Re-fetch exact heads before relying on these counts.
> - Active documentation PRs: #474 live index/delivery/authority reconciliation; #476 DOC-C01 plan/roadmap authority; #477 DOC-C03 product/platform identity; #478 DOC-C02 architecture/source alignment; #479 DOC-C04 rules/data-model reconciliation. Their exact-head CI is queued/in progress at this checkpoint; none is merged.
> - The 247-file path count (188 under `docs/`, 59 elsewhere) is structural inventory only, not evidence that every body or requirement is current.
> - Status discipline: source presence, automated test, exact-head CI, review, merge, installed-app verification, live-provider acceptance and production deployment are separate states.
> - External acceptance still requires owner-controlled evidence for original roster files, installed apps, authorized Google Calendar read/write/read-back, deployed Laravel HTTPS/database/tenant operation, real notification receipt, signed clean-device installation, deployed SHA and disaster-recovery drills.
>
> ---
>
> ## Live reconciliation checkpoint — 2026-12-20
>
> - Audited code baseline: `main@2a180fdcba957d58e95b34b90ed77d40387836c3` (PR #469 merge).
> - This matrix's original rows and earlier dated addenda are historical baselines. Do not promote an old PASS/PARTIAL label without re-reading the current source, tests and exact-head workflow evidence.
> - Live open acceptance tracks: #358, #417, #418, #419, #420, #421, #422, #423, #424, #425, #426, #427, #448, #457, #459, #460, #461. Master execution tracker: #358.
> - PR #469 is merged and provides a bounded PDF text-layer geometry compatibility check; full rotation/CropBox/MediaBox anchor registration remains open in #459. PR #464 has attempted embedded-media anchor isolation fixes; latest exact-head CI has not yet surfaced, so RI-02/#448 remains open.
> - Current Markdown/MDX path inventory is 247 files (188 under `docs/`, 59 elsewhere). This is not evidence that all document bodies have been reconciled.
> - Requirement-level statuses must be revalidated against current source + regression tests + exact-head CI + review/merge + external acceptance. Keep installed-app, live-provider and production-deployment claims separate.

> ## Current reconciliation addendum — 2026-12-07 (PR #356 baseline)
>
> - Exact repository baseline: `main@09dc3e9160978eed09b5cd9d615e4b90ea6eb325` (PR #356 merge).
> - PR #356 post-merge checks: Dependency Security and Auto Detect CI succeeded; Cross-platform Runtime remained in progress at audit time. Linux/POSIX full quality and Windows CMD/Linux PowerShell launcher smoke tests succeeded; Windows/PowerShell full quality remained in progress. This is not an all-green post-merge result.
> - The GitHub open-PR search returned zero open PRs at this audit point. Branch protection is disabled.
> - OCR geometry from PR #355 is normalized to the cropped bitmap. The current cropper package returns the cropped image but does not document a final crop rectangle/transform result. The current capture stores a fingerprint of cropped bytes only; original-image identity/dimensions and crop-to-original transform remain missing.
> - The next IMP-03 slice must preserve original and cropped image identity/dimensions, and must not claim a crop-to-original transform unless the cropper provides the actual rectangle and orientation transform. Keep observation geometry in crop space otherwise.
> - Existing row-level traceability below remains historical until source/tests/migrations and acceptance evidence are revalidated against this baseline. This addendum does not promote broad requirements to PASS.
>
> ---
>

# Requirement-to-source and test traceability matrix


> ## Current reconciliation addendum — 2026-12-06 (PR #342 main baseline)
>
> - Exact production source baseline: `main@919a370c6242eeda6ac71bb83a610709a459b3c4` (PR #342 merge).
> - All 11 post-merge push workflows for this merge SHA completed successfully. GitHub Pages deployment was separately verified at `https://phakphum12345.github.io/phakphum-calendar/` on the exact SHA `919a370c6242eeda6ac71bb83a610709a459b3c4`, with `PUBLISH_MODE=local-only` and successful `/` plus `/deployment.json` SHA smoke tests. This does not prove Laravel backend deployment, organization/shared mode or live Google provider acceptance.
> - Repository snapshot during this audit: 362 branch refs; 342 PR records, 338 targeting main (295 merged, 42 closed without merge, 1 open: #341 documentation reconciliation). PR #342 merged at `919a370c6242eeda6ac71bb83a610709a459b3c4`. Main branch protection remains disabled.
> - PR #336 extends Request ID preservation across backend gateway transport failures. PR #339 serializes Shift Pay calculation against membership revocation; PR #340 serializes employment-profile/monthly-statement reads and idempotency replay against membership revocation.
> - PR #342 merged at `919a370c6242eeda6ac71bb83a610709a459b3c4` after 13/13 exact-head workflows passed. It removes unlabeled-row `GEN บ่าย` inference from both `MonthlyRosterSectionParser` and the legacy `ShiftParser` used by `AppController.loadRoster()`. Its monthly-parser regression retains the unlabeled worker cell `J4` in source evidence and emits a row warning; the legacy `parseAllPeriods` regression verifies that no date-9 `AG` shift is created. All 11 post-merge push workflows also completed successfully.
> - The Google Sheets `AppController.loadRoster()` path runs both the legacy parser and monthly scanner, then `SmartRosterAnalyzeGenerator` retains legacy candidates while adding monthly candidates. PR #342 now removes the heuristic from both paths; a monthly-only fix would not have removed a fabricated legacy shift.
> - Documentation inventory: 236 Markdown/MDX docs, one standalone HTML guide and one Flutter web app shell (237 docs plus app shell). The 2026-12-02 register lists 224 Markdown/MDX paths; 12 later paths were added, with eight marked PARTIAL in PR #341 and the remaining new paths still unreviewed. The HTML guide remains in separate content review; the web app shell is tracked under frontend acceptance. The selected 16-file reconciliation in PR #341 does not close the full documentation programme.
>
> **Evidence discipline:** the detailed requirement rows below remain PARTIAL/NOT VERIFIED unless their own source, tests, migrations, exact-head checks and acceptance are revalidated. This addendum does not upgrade broad roster, security, Calendar, production or deployment requirements to PASS.

> ## Current reconciliation addendum — 2026-12-06 (PR #330 baseline)
>
> - Exact source baseline: `main` `a5f0f647d3eef42c0385ad035393eb84895728cd` (PR #330 merged).
> - PR #330 adds regression coverage for a Google Calendar event deleted before server verification; its 4/4 post-merge push workflows completed successfully.
> - PR #317 remains open with an original base of `955939a242289cdc99c1a7eeb47afa0e58d65e09`; its changes are being reconciled against this newer main. No merge or acceptance is inferred from its older CI.
> - The last verified branch inventory count is 337 refs on 2026-12-05; it is historical, not a current count. Branch-tip classification remains incomplete. Main branch protection is disabled.
> - The 2026-12-05 traceability addendum below remains historical evidence. This new addendum does not claim every detailed requirement row has been re-run on the 2026-12-06 baseline; rows remain PARTIAL/NOT VERIFIED until exact source, tests and acceptance are verified.
>
> **Evidence discipline:** merge and post-merge CI establish only the regression slice described above. They do not establish live Google provider acceptance, deployed-SHA verification, or completion of broader CAL-01/GOV-01 requirements.
>
> ---

> ## Current reconciliation addendum — 2026-12-05 (PR #318 baseline)
>
> - Exact source baseline: `main` `fcc8c390235420b73cf0e7b732be9adfbc7ff25c` (PR #318 merged).
> - Live repository snapshot: one open PR (#317 GOV-01/API-01 documentation reconciliation); 337 branch refs were counted, but branch-tip classification remains incomplete. Main branch protection is disabled.
> - Main post-merge workflows for this SHA: 4/4 workflows and 10/10 check runs completed successfully. No checks remain pending, failed or skipped. This does not prove live production deployment or deployed-SHA verification.
> - Canonical task registry: [Project Work Breakdown and Dependency Map](../PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md).
> - Live execution summary: [Master Work Index](../REMAINING_WORK_INDEX.md).
> - ADR index: [Architecture Decision Records](../adr/README.md), reviewed against this baseline.
> - PR #306 is merged and contains shared Schedule/Calendar/Grid Import Journal correlation. PR #316 merged at `5070763299338e268a5a27807f0e506654788564` after 29/29 exact-head checks succeeded. PR #318 merged at `fcc8c390235420b73cf0e7b732be9adfbc7ff25c` after 12/13 exact-head checks succeeded (one retry helper skipped); it adds status-matrix, malformed/missing/oversized Request ID and Retry-After tests. Post-merge workflows are tracked separately.
> - PR #299–#303 and #314 are merged to main; PR #304 was stacked into #314 and its UI implementation is mainline through #314, but accessibility/device/performance acceptance remains open.
> - The detailed requirement rows below are inherited from earlier reviews. This addendum updates the baseline and current PR evidence; it does not falsely claim that every legacy row was re-run at this SHA. Each row remains PARTIAL/NOT VERIFIED until its listed assertions and external acceptance are evidenced on the target revision.
>
> | Domain | Current task | Mainline evidence at this baseline | Remaining acceptance |
> |---|---|---|---|
> | Governance | GOV-01 | PR #315 refreshed the live work index and dependency plan; PR #316 merged the API client parity slice; PR #318 merged Laravel error-envelope regression coverage; 337 branch refs counted | File-level classification of current branch tips; complete row-by-row traceability; branch rules proposal/owner approval; exact post-merge workflow evidence |
> | API contract/correlation | API-01 | Laravel envelope, bounded details, 5xx redaction, Request ID middleware and notification outbox/provider correlation; PR #306 and #316 merged shared Flutter client slices | controller-specific error variants; queue/scheduler/provider end-to-end propagation; live provider and retry/dead-letter correlation tests |
> | Tenant security | SEC-01 | Google identity verification and organization role guards | Route-by-route IDOR, cross-tenant access, revocation races, account recovery and non-owner OAuth journeys |
> | Roster import | IMP-01 | Monthly/grid/vertical parsers, provenance and synthetic X-OPD/long-range regressions | Real approved X-OPD/PORTABLE/Clinic workbooks, mixed/irregular layouts and source-coordinate E2E |
> | Shift-code registry | IMP-02 | PR #309 merged source-backed registry integration | Full real-workbook alias/collision/department acceptance and no-silent-normalization proof |
> | Image/crop import | IMP-03 | PR #310 merged vertical cropped-layout support | Rotated/skewed, multi-page, handwritten/printed, crop provenance and privacy/SSRF acceptance |
> | Schedule/offline | SCH-01 | Owner-scoped Laravel Schedule API and revision CAS | Local-to-server migration, offline outbox, crash recovery, multi-device conflict and override persistence |
> | Organization sharing | SCH-02 | Organization APIs; Schedule remains owner-scoped | Approved sharing contract, ownership/roles/conflict/revocation semantics and implementation |
> | Calendar provider | CAL-01 | ETag/If-Match, stable IDs, backend lease/ledger and retry foundations | Live provider read-back, syncToken/410, 412, timeout-after-success, cross-device and timezone tests |
> | Transactions | TXN-01 | Laravel transaction APIs, transfer legs, approvals/history and fulfillment matcher | Full lifecycle/concurrency matrix, two-account E2E, provider deletion/ETag and independent fulfillment evidence |
> | Shift Pay | PAY-01 | Personal/Organization/Hybrid modes, immutable snapshots/statements and Dart/PHP foundations | Employer-approved policy, rounding/timezone parity, recipient evidence and production DB concurrency |
> | Notifications | NOTIF-01 | VAPID sender, transactional outbox, worker and Request ID persistence/provider propagation | Production secrets/scheduler, real device delivery, throttling, preferences and native notification scope |
> | Documentation Library | DOC-01 | Safe Markdown, revisions, audit, folders and scoped integrity-checked backup/restore (#257–#261) | GFM parity, offline conflicts, staged restore, chunked/external backup, retention and disaster-recovery drill |
> | AI assistant | AI-01 | Local deterministic assistant/analyzer | Server provider, privacy/consent, prompt-injection controls, tenant authorization and grounded citations |
> | Workspace/platforms | UX-01 | #299–#303 merged to main; #304 was stacked into #314, which merged the compact-spacing implementation to main; responsive app bar, roster table/resizing, monthly toolbar and compact spacing | Accessibility, Thai localization, large-roster performance, device screenshots and platform release acceptance |
> | Operations/release | OPS-01 / REL-01 | Laravel deployment guide and CI workflows | Owner-controlled host/DB/secrets, monitoring, restore/rollback, signed artifacts and deployed-SHA proof |
>
> **Evidence discipline:** do not upgrade a status because a PR was opened or documentation was added. PR-branch code becomes mainline evidence only after merge and exact-SHA post-merge checks. External workbook, employer policy, OAuth, production secret and signing dependencies remain explicit blockers.

---

> ## Reconciliation addendum — 2026-12-04
>
> - Current source baseline: `main` `588a97e96ca8949963942f46106136b286f0e0ac` (PR #300).
> - Repository inventory: 307 PRs (9 open; 298 closed, including 259 merged and 39 closed-unmerged); 325 branches.
> - Complete branch ref inventory and selected orphan comparisons: [Branch Inventory and Reconciliation](BRANCH_INVENTORY_2026-12-04.md). 295 refs remain explicitly unreviewed at file level.
> - Canonical task registry: [Project Work Breakdown and Dependency Map](../PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md).
> - Current live summary: [Master Work Index](../REMAINING_WORK_INDEX.md).
> - This addendum corrects the baseline and maps remaining acceptance to current task IDs. It does **not** claim that the older row-level source/test assertions below were re-run on the Dec 4 SHA. The detailed matrix below is retained as the prior evidence checkpoint and must be revalidated before any requirement is marked ACCEPTED.
>
> | Traceability domain | Current task ID | Mainline evidence already identified | Remaining acceptance / blocker |
> |---|---|---|---|
> | Repository governance and branch/PR reconciliation | GOV-01 | `docs/REMAINING_WORK_INDEX.md`, repository branch/PR inventory | Complete file-level classification of all non-open-PR branches; refresh all ADR/source/test links; branch rules are not enabled. |
> | API error envelope and correlation | API-01 | Laravel Request ID middleware, shared error response, outbox correlation | Prove consistent envelope and correlation across every Flutter client, API, queue, scheduler, provider, and diagnostics surface. |
> | Authentication and tenant authorization | SEC-01 | Google ID-token verifier, organization membership/role guards | Route-by-route IDOR, account recovery/linking, nonce/replay, revocation races, and real non-owner OAuth journeys. |
> | Roster source fidelity and parser | IMP-01 | Monthly/grid/vertical parsers, provenance and synthetic X-OPD/long-range regressions | Real approved X-OPD/PORTABLE/Clinic workbooks, mixed/irregular layout corpus, cell-level provenance and full import-to-restore E2E. |
> | Shift-code registry | IMP-02 | PR #295 registry branch (not yet mainline at this baseline) | Reconcile PR and integrate as a non-destructive parser hint with alias/collision tests. |
> | Image/crop/URL import | IMP-03 | PR #296 crop-import branch (not yet mainline at this baseline) | Rebase, broaden layout/OCR support, crop provenance, privacy/licensing, SSRF-safe URL and Sheets access policy. |
> | Schedule persistence/offline recovery | SCH-01 | Laravel owner-scoped Schedule API and revision CAS | Local-to-server migration, offline outbox, crash recovery, multi-device conflicts and override persistence. |
> | Organization Schedule sharing | SCH-02 | Organization APIs; Schedule itself remains user-owned | Decide and implement organization ownership, roles, conflict rules, revocation and audit. |
> | Google Calendar provider sync | CAL-01 | ETag/If-Match gateway, stable sync IDs, backend lease/ledger, retry/reconciliation | Live provider read-back, syncToken/410, 412 conflicts, timeout-after-success, cross-device recovery and timezone matrix. |
> | Give/Receive/Exchange transactions | TXN-01 | Laravel transaction APIs, transfer legs, approvals/history, fulfillment matcher | Full lifecycle/concurrency matrix, two-account E2E, provider event deletion/ETag and independent fulfillment evidence. |
> | Shift Pay | PAY-01 | Personal/Organization/Hybrid modes, immutable snapshots/statements, Dart/PHP parity foundations | Approved employer policy, rounding/timezone parity, recipient-side evidence, correction/retroactive policy tests. |
> | Web Push operations | NOTIF-01 | Subscription API, VAPID/RFC 8291 sender, transactional outbox, retry/dead-letter worker | Production secrets/scheduler, real closed-tab device delivery, throttling, preferences/reminders/history and native notification scope. |
> | Documentation Library | DOC-01 | Safe Markdown, revisions, audit, folders, scoped integrity-checked backup/restore (#257–#261) | GFM parity, offline three-way conflicts, staged restore, chunked/external backup, retention and full disaster-recovery drill. |
> | AI assistant | AI-01 | Local deterministic assistant/analyzer | Server provider, privacy/consent, prompt-injection controls, tenant authorization and source-grounded citations. |
> | Adaptive workspace/platforms | UX-01 | #298 and #300 merged; PR #299 and #301–#304, workspace acceptance matrix | Exact-head CI/reviews, keyboard/screen-reader/accessibility, large-roster performance, responsive/device screenshots and Xcode evidence. |
> | Production operations and release | OPS-01, REL-01 | Laravel deployment guide and CI workflows | Hosting/API origin, production DB/secrets/OAuth/VAPID, monitoring, backup/restore, rollback, signed artifacts and deployed-SHA proof. |
>
> **Evidence discipline:** PR #294 merged as read-only import contract at `80a151f`; PR #298 merged as workspace navigation at `594d278`; PR #300 merged as Focus Mode at `588a97e`. PRs #295–#296, #299, and #301–#306 remain open at this refresh; their branch code is not mainline evidence. PR #305 is the documentation-only reconciliation PR; PR #306 is the API-01 implementation slice. Duplicate PR #307 was closed without merge after its shared request-ID helper was ported into #306. None of the open-PR branch code is mainline evidence until merged and post-merge checks are verified. Do not upgrade any status below to IMPLEMENTED based solely on this addendum or on PR-branch CI.
>
> ---
>
- Reviewed: 2026-12-01.
- Source baseline: `main` `a6accebc5af256e73cb653817569b1bd57e493ad`.
- Merged evidence: PR #255 (X-OPD source-column provenance regression coverage), #256 (documentation reconciliation baseline), and #257–#261 (documentation library API, safe Markdown renderer, audit history, managed folder tree, and integrity-checked scoped backup/restore) are merged.
- PR #263 refreshed the live work index; PR #264's restore-conflict coverage and deterministic P-256 Web Push test fixtures merged at `a6accebc5af256e73cb653817569b1bd57e493ad` after all four exact-head workflows passed. PR #265 is the current documentation reconciliation PR.
- This is a traceability checkpoint, not a declaration that the entire product is complete.

## 1. Status definitions

| Status | Meaning |
|---|---|
| IMPLEMENTED | Required behavior and applicable acceptance are verified on the exact target revision. |
| PARTIAL | Implementation/tests exist, but behavior, parity, provider scenarios or acceptance remain open. |
| MISSING | No implementation or test evidence was found in the inspected source tree. |
| BLOCKED | Work requires an external dependency, product decision or user-owned artifact. |
| NOT VERIFIED | Evidence is insufficient; do not treat as pass. |

A file, route, widget, test name or green check on a different SHA is not sufficient by itself.

## 2. Product-critical traceability

| ID | Requirement | Implementation evidence | Test evidence | Status | Remaining acceptance |
|---|---|---|---|---|---|
| CAL-ROSTER-001 | Read all date headers before assigning shifts; preserve source row/column/raw value; never slide values across blank/invalid dates | `monthly_roster_section_parser.dart`, `monthly_roster_workbook_scanner.dart`, `grid_roster_workbook_scanner.dart`, `grid_roster_import_provenance.dart` | `monthly_roster_all_dates_test.dart`, `monthly_roster_date_anomaly_test.dart`, `monthly_roster_section_parser_test.dart`, `grid_roster_merged_cell_provenance_test.dart` | PARTIAL | Original X-OPD/PORTABLE workbooks are not in the repository. PR #255 is merged. It corrects fixture A1 references and adds a two-row test that preserves blank weekday cell AA2, retains numeric day 26 at AA3, maps all 30 explicit numeric days to their original columns, and still reports duplicate 30/missing 17. The original X-OPD/PORTABLE workbook is still absent, so actual-workbook acceptance and exact source-coordinate verification remain blocked. |
| CAL-ROSTER-002 | Malformed section must not globally lock roster; unrelated valid sections remain previewable | `monthly_roster_section_safety.dart`, `grid_roster_workbook_scanner.dart`, `grid_roster_review_session.dart` | `monthly_roster_section_safety_test.dart`, `monthly_roster_section_parser_test.dart`, `grid_roster_workbook_scanner_test.dart` | PARTIAL | Verify the real X-OPD blank/duplicate/missing date columns, provenance and unaffected PORTABLE section using the original workbook. |
| CAL-ROSTER-003 | Multiple departments and schedule blocks spanning six months or more | Monthly/vertical parser, Thai period parser, grid scanner and canonical converter | `monthly_roster_cross_month_date_test.dart`, `monthly_roster_all_years_leap_test.dart`, `thai_roster_every_single_date_test.dart`, `grid_roster_canonical_converter_test.dart` | PARTIAL | Real multi-department workbook acceptance, large-block performance and import/restore E2E remain open. |
| CAL-SCHEDULE-001 | Canonical schedule persistence is owner-scoped, revision-aware and conflict-safe | `ScheduleController.php`, schedule-record migration, encrypted `enc:v1:` payload and expected-revision CAS | `ScheduleApiTest.php`, schedule repository and conditional writer tests | PARTIAL | Cross-device recovery, offline conflict resolution, full source-workbook fidelity and complete backup/restore remain open. |
| CAL-SCHEDULEGEN-001 | Automatic schedule generation uses immutable preview, exact approval, source/catalog/policy revalidation, deterministic rerun, revision-bound commit and read-back | `schedule_generation_review_workflow.dart`, `schedule_generator.dart`, `conditional_schedule_writer.dart` | `test/schedule_generation_review_workflow_test.dart` covers no-write preview, exact approval/CAS commit, stale revision, catalog/policy invalidation, incomplete preview and approval mismatch | PARTIAL | Dedicated review UI, durable approval/provenance journal, startup recovery, authoritative directory/catalog/policy revisions and cross-device/independent-process CAS acceptance remain open. See [generation approval contract](../SCHEDULE_GENERATION_APPROVAL.md). |
| CAL-TRANS-001 | Give-up, exchange and exchange-and-return have explicit participants, transfer legs, approval and append-only history | `ShiftTransactionService.php`, `ShiftTransactionController.php`, transaction migrations | `ShiftTransactionApiTest.php` and related transaction tests | PARTIAL | Exact observed matrix is documented in [transaction lifecycle matrix](../domain/SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md); exhaustive transition/concurrency tests and live two-account workflow remain open. |
| CAL-TRANS-002 | Calendar sync, event verification and actual-work fulfillment are separate facts | `ShiftTransactionCalendarEventVerifier.php`, `ShiftTransactionService.php`, fulfillment matcher, Flutter transaction projector/mapper | Transaction API, verifier and matcher feature/unit tests | PARTIAL | Live Google verification, event deletion/ETag changes, recipient fulfillment and multi-leg completion need acceptance. |
| CAL-PAY-001 | Personal/Organization/Hybrid selects exactly one rule source; no implicit sum; ambiguity and missing rule fail closed | `ShiftPayCalculationService.php`, Dart `ShiftPayProfile` and `ShiftPayCalculator` | `ShiftPayCalculationSnapshotApiTest.php` and Dart calculator/profile tests | PARTIAL | Exact PHP/Dart parity for rounding, floating-point boundaries, dates/timezones, treatments and source conflicts remains open. |
| CAL-PAY-002 | Keep relationship, term, compensation basis, payment frequency, rule classification and source mode separate | `ShiftPayEmploymentProfileController.php`, profile/calculation controllers, compensation migrations, `ShiftPayMonthlyStatementController.php` | Employment-profile, monthly-statement and profile feature tests | PARTIAL | API supports five bases (monthly_salary/hourly/daily/per_shift/per_task), six frequencies, free-form relationship/term. Three user-facing presets are not legal relationship types. Project/commission/mixed, salary proration, break/overtime and recipient-side hourly/daily/per-task evidence remain open. |
| CAL-ORG-001 | Organization data is scoped by active membership, employee identity and role | `OrganizationController.php`, Shift Pay, transaction, Schedule and work-confirmation services | Organization, membership, transaction, Shift Pay and work-confirmation feature tests | PARTIAL | Full owner/admin/manager/incharge/staff role matrix, route-by-route IDOR and membership-revocation race tests remain open. |
| CAL-AUTH-001 | Google auth establishes account identity without impersonation or unsafe auto-merge | `GoogleCertificateIdentityTokenVerifier.php`, `AuthenticateGoogleAccount.php`, Google account controller | Auth middleware and Google account feature tests | PARTIAL | Account linking/recovery, production client/redirect configuration, revocation, nonce/replay policy and non-Gmail third-party email policy remain open. |
| CAL-SYNC-001 | Preview, stable managed IDs, conditional writes, retries, resume and shared coordination | `GoogleCalendarSyncGateway.php`, plan builder, resilient executor, resume service, backend coordination gateway | Gateway, timeout, plan, executor, resume and coordination tests | PARTIAL | Current reads use bounded time-window listing with page tokens; Calendar `syncToken` incremental sync/410 recovery is not implemented. Engine gateway uses Asia/Bangkok wall-time conversion; live provider/multi-timezone acceptance remains open. |
| CAL-NOTIF-001 | Web Push subscriptions, transactional notification outbox, VAPID/RFC 8291 sender, worker retry/dead-letter and scheduled delivery | `WebPushSubscriptionController.php`, `NotificationOutboxService.php`, `NotificationOutboxWorker.php`, `WebPushSender.php`, `WebPushPayloadEncryptor.php`, `DeliverNotificationOutbox.php`, `lib/services/web_push_subscription_client.dart`, `web/push_notifications.js` | `WebPushSubscriptionApiTest.php`, `NotificationOutboxServiceTest.php`, `NotificationOutboxWorkerTest.php`, `WebPushSenderTest.php`, `WebPushPayloadEncryptorTest.php`, `test/web_push_subscription_client_test.dart` | PARTIAL / NOT VERIFIED | Production VAPID secrets and scheduler execution are not verified; no real deployed browser/device delivery; reminder preferences and scheduled assignment reminders are not connected; per-notification delivery history is not exposed in UI; native push/local notifications are not implemented/verified. See [Web Push contract](../WEB_PUSH_NOTIFICATIONS.md). |
| CAL-API-001 | Requests have correlation IDs and errors expose safe machine-readable outcomes | `AttachRequestId.php`, API bootstrap, `ShiftTransactionApiClient`, client diagnostics controller | `ClientErrorApiTest.php`, transaction request-correlation test | PARTIAL | Not proven across all Flutter clients, queues, logs and provider calls; framework/custom errors are not normalized to one envelope. |
| CAL-RECOVERY-001 | Preserve local Timeline history and restore reviewed Drive revisions safely | `TimelineArchiveService`, `RosterRevisionService`, `RosterHistoryRestoreWorkflow`, import journal and conditional Schedule commit | Timeline archive, history restore and grid import recovery tests | PARTIAL | Full encrypted cloud backup and restore of schedules, settings, transactions, Shift Pay, organization and audit data are missing. Drive revision API history is not guaranteed complete. |
| CAL-AI-001 | Offline deterministic help remains available; remote AI is real, secure and source-grounded | Local assistant/chat page, roster analyzer and provider-neutral interfaces | AI support page and hybrid analyzer tests | PARTIAL | Current AI completion document says NOT READY for live use. No live provider, roster-bearing AI backend endpoint or external research retrieval/citation path is enabled. |
| CAL-DOCS-001 | Browse documentation tree, manage folders, import/edit Markdown, inspect revisions/activity and perform scoped backup/restore | `DocumentationController.php`, `DocumentationFolderController.php`, `DocumentationBackupController.php`, documentation migrations, `documentation_api_client.dart`, `documentation_library_page.dart`, `safe_markdown_renderer.dart` | `DocumentationLibraryApiTest.php`, `DocumentationFolderApiTest.php`, `DocumentationBackupApiTest.php`, `documentation_api_client_test.dart`, `documentation_library_page_test.dart`, `safe_markdown_renderer_test.dart` | PARTIAL | Initial authenticated personal/organization library, managed folder tree, Markdown import/edit/preview, immutable revision history, append-only audit, and bounded integrity-checked merge-only backup/restore are implemented in merged PRs #257–#261. Remaining: full CommonMark/GFM parity, offline drafts and three-way conflicts, staged restore preview, chunked large backups, scheduled external backup, retention/deletion policy, collaborative editing, and complete application disaster recovery. Live owner/admin and device acceptance remain required. See [API v1](../api/DOCUMENTATION_LIBRARY_API_V1.md) and [library contract](../product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md). |
| CAL-UI-001 | Full-width roster UI and semantic state colors without inferring state from color | Existing roster widgets and legacy business color mappings | Widget tests exist; no single acceptance suite proving the full requested layout/palette was identified | NOT VERIFIED | Audit actual screens; prove Clinic/Normal-Major/Exten/Received/Canceled/Given states, responsive layout and accessibility. |
| CAL-PLAT-001 | Build and launch on advertised platforms | Flutter app and platform projects/CI workflows | PR #255 exact head: Linux, Windows, Android and Web checks passed; iOS was running and macOS queued at last poll | PARTIAL | iOS/macOS checks, install/launch/auth/Calendar journeys and release artifact verification remain outstanding. |

## 3. Current PR evidence is not main evidence

At review time:
- `main` remains `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- PR #255 head `73cc64533eaf0da0fe9107894a19a17ec3102e1c` contains the A1-coordinate fixture correction and the two-row blank-weekday/numeric-day provenance test. CI was re-running on this exact head at the latest check; do not treat the earlier head's results as evidence for this commit.
- PR #256 contains documentation reconciliation only. Its exact-head CI, review and merge gates must complete before the documents become canonical on main.

Do not copy PR-branch evidence into the main status column until the PR is merged and post-merge checks are verified.

## 4. Next implementation order after documentation review

1. Finish the complete Markdown/MDX inventory and conflict/authority reconciliation against the current tree; refresh all live SHA references without rewriting historical snapshots.
2. Complete original workbook acceptance and parser/source-provenance tests when the source X-OPD and clinic workbooks are available.
3. Close transaction transition/concurrency and live Google provider acceptance gaps.
4. Complete Shift Pay parity and recipient evidence; leave break/overtime and partial-month salary rules blocked until employer policy is supplied.
5. Complete public OAuth/non-owner account acceptance, AI server runtime/privacy controls, and Web Push scheduler/device delivery with owner-controlled credentials.
6. Extend scoped documentation backup only where required; do not describe it as complete application disaster recovery.
7. Close API error normalization, cross-feature request correlation, production database concurrency, signed artifacts, deployment and deployed-SHA acceptance.

No row becomes IMPLEMENTED merely because a document was added. Update this matrix with exact source SHA and assertion-bearing test or recorded manual evidence.

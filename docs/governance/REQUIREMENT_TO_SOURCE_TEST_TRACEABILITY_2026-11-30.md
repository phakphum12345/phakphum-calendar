# Requirement-to-source and test traceability matrix

- Reviewed: 2026-11-30.
- Source baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Related PR evidence: PR #255 head `73cc64533eaf0da0fe9107894a19a17ec3102e1c` (X-OPD fixture coordinate and blank-weekday provenance tests; not merged at review time); PR #256 is documentation-only and remains under review.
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
| CAL-ROSTER-001 | Read all date headers before assigning shifts; preserve source row/column/raw value; never slide values across blank/invalid dates | `monthly_roster_section_parser.dart`, `monthly_roster_workbook_scanner.dart`, `grid_roster_workbook_scanner.dart`, `grid_roster_import_provenance.dart` | `monthly_roster_all_dates_test.dart`, `monthly_roster_date_anomaly_test.dart`, `monthly_roster_section_parser_test.dart`, `grid_roster_merged_cell_provenance_test.dart` | PARTIAL | Original X-OPD/PORTABLE workbooks are not in the repository. PR #255 corrects fixture A1 references and adds a two-row test that preserves blank weekday cell AA2, retains numeric day 26 at AA3, maps all 30 explicit numeric days to their original columns, and still reports duplicate 30/missing 17; it is not merged. Validate the actual workbook and exact source coordinates. |
| CAL-ROSTER-002 | Malformed section must not globally lock roster; unrelated valid sections remain previewable | `monthly_roster_section_safety.dart`, `grid_roster_workbook_scanner.dart`, `grid_roster_review_session.dart` | `monthly_roster_section_safety_test.dart`, `monthly_roster_section_parser_test.dart`, `grid_roster_workbook_scanner_test.dart` | PARTIAL | Verify the real X-OPD blank/duplicate/missing date columns, provenance and unaffected PORTABLE section using the original workbook. |
| CAL-ROSTER-003 | Multiple departments and schedule blocks spanning six months or more | Monthly/vertical parser, Thai period parser, grid scanner and canonical converter | `monthly_roster_cross_month_date_test.dart`, `monthly_roster_all_years_leap_test.dart`, `thai_roster_every_single_date_test.dart`, `grid_roster_canonical_converter_test.dart` | PARTIAL | Real multi-department workbook acceptance, large-block performance and import/restore E2E remain open. |
| CAL-SCHEDULE-001 | Canonical schedule persistence is owner-scoped, revision-aware and conflict-safe | `ScheduleController.php`, schedule-record migration, encrypted `enc:v1:` payload and expected-revision CAS | `ScheduleApiTest.php`, schedule repository and conditional writer tests | PARTIAL | Cross-device recovery, offline conflict resolution, full source-workbook fidelity and complete backup/restore remain open. |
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
| CAL-DOCS-001 | Browse documentation tree and upload Markdown | Proposed contract: [Documentation library and Markdown import specification](../product/DOCUMENTATION_LIBRARY_AND_MARKDOWN_IMPORT_SPEC.md); no matching documentation-tree or Markdown-upload implementation path found in main tree | No matching feature test found | MISSING | Define ownership, path safety, versioning, permissions, sanitization and upload acceptance before implementation. |
| CAL-UI-001 | Full-width roster UI and semantic state colors without inferring state from color | Existing roster widgets and legacy business color mappings | Widget tests exist; no single acceptance suite proving the full requested layout/palette was identified | NOT VERIFIED | Audit actual screens; prove Clinic/Normal-Major/Exten/Received/Canceled/Given states, responsive layout and accessibility. |
| CAL-PLAT-001 | Build and launch on advertised platforms | Flutter app and platform projects/CI workflows | PR #255 exact head: Linux, Windows, Android and Web checks passed; iOS was running and macOS queued at last poll | PARTIAL | iOS/macOS checks, install/launch/auth/Calendar journeys and release artifact verification remain outstanding. |

## 3. Current PR evidence is not main evidence

At review time:
- `main` remains `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- PR #255 head `73cc64533eaf0da0fe9107894a19a17ec3102e1c` contains the A1-coordinate fixture correction and the two-row blank-weekday/numeric-day provenance test. CI was re-running on this exact head at the latest check; do not treat the earlier head's results as evidence for this commit.
- PR #256 contains documentation reconciliation only. Its exact-head CI, review and merge gates must complete before the documents become canonical on main.

Do not copy PR-branch evidence into the main status column until the PR is merged and post-merge checks are verified.

## 4. Next implementation order after documentation review

1. Merge PR #255 only after all exact-head required checks and platform jobs complete.
2. Complete original workbook acceptance and parser/source-provenance tests.
3. Close transaction transition/concurrency and Google provider acceptance gaps.
4. Complete Shift Pay parity, compensation and recipient evidence rules.
5. Implement the missing docs tree/Markdown upload after its access/sanitization contract is accepted.
6. Complete live AI provider/backend only after privacy, cost and consent requirements are accepted; keep local help usable.
7. Close full backup/restore, API error normalization, cross-feature request correlation and release/device acceptance.

No row becomes IMPLEMENTED merely because a document was added. Update this matrix with exact source SHA and assertion-bearing test or recorded manual evidence.

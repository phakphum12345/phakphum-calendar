## Live closeout checkpoint — 2027-01-02 (main @ ac646f7c2b4d3029144df6bd02bcd5c36212651c)

- Verified latest `main` HEAD: `ac646f7c2b4d3029144df6bd02bcd5c36212651c`. Its parent is PR #529 merge commit `7ff2092535ca2f907b5544465d2ae9cba7e7d3a5`; the canonical DISKPATH maintainer refresh is the current tree head.
- PR #526 merged as `e567c7eddc0f66218a4dd9d64c5a8f4aa4b517c6` after all observed exact-head workflows passed on `bb19fa35d56b7362f9c29502ec87d25a489216bf`. It adds regression coverage that changed source dates cannot inherit prior reviewer decisions and semantic changes at a stable coordinate require reconfirmation.
- PR #529 merged as `7ff2092535ca2f907b5544465d2ae9cba7e7d3a5` after all observed exact-head workflows passed on `12efadbae77c7a5b1e54a1b087893645baa2599c`. It adds fail-closed mock-provider tests for update/delete when the managed Google event identity changes after preview; the provider mutation is not sent.
- PR #530 is open against current main, exact head `904865c17fa7e404d41976e64b766c6c6dbddc1b`. It extends guest import E2E to recreate the app/dependency graph between first commit and unchanged repeat import, requiring durable source identity/Journal recovery and explicit duplicate rejection. Exact-head CI is running; no pass or merge is claimed.
- PR #517 remains Draft and intentionally unmerged. Its exact-head CI passed, but the available redacted workbook does not establish the correctness of the original owner's US Clinic B56 heading. Keep the source period, missing-date anomaly and I59/I60/I61 coordinates unchanged unless the original unredacted workbook or owner-confirmed extract resolves them.
- The open implementation PR inventory is #517 (Draft/source-evidence hold) and #530 (CI running). Parent acceptance issues remain open; implementation slices do not close them.
- Post-merge CI is a separate evidence class. Some workflows triggered by the #526 merge were cancelled as later main updates were processed, and the current canonical DISKPATH refresh has no associated push workflow runs in the retrieved run list. Do not claim complete post-merge green until the current main SHA has a complete terminal-success workflow set.
- Continue distinguishing exact-head CI, post-merge main validation, installed-app acceptance, live Google provider acceptance, owner-source acceptance and production deployment. In particular, mock Google tests do not prove authorized OAuth/provider write/read-back, and Flutter widget E2E does not prove installed-device/browser acceptance.

> Historical checkpoints below are retained for audit only and must not override this live checkpoint.

## Live closeout checkpoint — 2027-01-01 (supersedes stale 2026-12-31 snapshot)

- Verified `main` at the start of this checkpoint: `8b0c7fa4bd2ab25385041df009c1ebe4778465c6`. PR #518 merged as `211a602a51c3936cd3c1db85505c8b5c6af4b2dd`; PR #519 merged as `7310e41458e2f1174a7ba0b4ea891add9cfd20ff`; the subsequent canonical DISKPATH maintainer refresh produced `8b0c7fa...`.
- Live GitHub inventory on 2027-01-01: 19 open issues and one open PR (#517); PR #518 and #519 are merged. The issue set includes #358, #516, #448, #459, #423, #419, #427, #425, #460, #475, #457, #418, #417, #420, #422, #461, #421, #426 and #424.
- PR #517 head `91d1faa7b571b8520c3c5f2c73a07124ed39eb1a` is Draft, open and mergeable. Exact-head pull_request workflows are terminal success: Pull Request Gate, Dart/Flutter Quality, Cross-platform Runtime (Windows CMD/PowerShell and Linux POSIX), Windows, Linux, Flutter Web, Android, macOS, iOS, Dependency Security and Dart Format. This is CI evidence for the test-only change, not original-source acceptance.
- PR #517 remains intentionally unmerged pending owner acceptance of the original unredacted roster workbook. The available redacted fixture supports section-local assertions but cannot establish that the original owner's B56 US Clinic heading is correct or incorrect. Preserve the missing-date and I59/I60/I61 coordinate anomalies; do not infer or shift assignments.
- Current UI source audit is `docs/UX_UI_AUDIT_2026-12-31.md`, but its recorded baseline `0d12cc57...` is stale relative to current main. Treat its findings as a source-level inventory only until revalidated against `0247481...`; it is not installed-app acceptance.
- Remaining external acceptance is still separate from CI: authorized live Google OAuth/provider read-write-read-back; original roster source through installed app; production Laravel HTTPS/database/tenant and recovery; actual device notifications; signed clean-device install; production deployment SHA; and owner-controlled restore drills.
- No merge or issue closure is inferred from this checkpoint. Continue with dependency-aware source/test audits and update this section with new exact SHAs and terminal evidence.

## Current live checkpoint — 2026-12-31 (UX/UI audit started)

- Verified `main` HEAD: `0d12cc57fe16fca6489b0c82d59b23e92122b19a` (post-merge tree after PR #509 and subsequent canonical manifest refresh).
- PR #509 is merged at `19e1429f4af3cdd67ba90061af31eb46d30e6da3`; its merge SHA is not the current `main` HEAD. Preserve that distinction.
- Live open Issue inventory returned by GitHub API: 18 issues — #358, #417–#427, #448, #457, #459–#461 and #475. These remain acceptance tracks; implementation and CI evidence do not automatically close parent acceptance.
- Phase 1 source-level UX/UI audit has started. Existing UI is present for the app shell/navigation, monthly schedule, Excel/PDF/image import, Grid review, Shift Exchange, Shift Pay cards and controlled Google Calendar Sync.
- Initial audit note: `docs/UX_UI_AUDIT_2026-12-31.md`. It records source evidence and follow-up checks; it is not installed-app or production acceptance.
- Shift Pay profile/rules/work-confirmation/statement cards and Google Account Sync are composed in the settings/workspace content rather than exposed as standalone `AppShellDestination` entries. Validate discoverability and role journeys before adding navigation or duplicating pages.
- Next: complete destination-to-task mapping, trace import/review/confirm/read-back, Shift Pay personal/manager states and Google Sync preview/commit/read-back; inspect the exact existing tests before implementation. Update the audit with viewport screenshots only after running the app.
- Production/live acceptance still requires owner-controlled backend HTTPS origins and credentials, authorized Google OAuth accounts, real device/browser testing and signed release evidence. None are inferred from CI.

## Current live checkpoint — 2026-12-20 22:00 ICT

## Current live checkpoint - 2026-12-27 ICT

- Verified main HEAD before this docs refresh: `4411f0b7891146865ec73885768436e184f200b8`.
- Merged since the 2026-12-20 checkpoint: #488 DOC-C09 agent guidance links; #500 RI-06 PDF replacement test; #501 Thai PDF text-layer geometry; #502 mixed scanned/text PDF, pre-cancelled extraction and 40-page bounded time; #503 picker cancellation/retry and authenticated-vs-guest namespace isolation; #504 peak RSS evidence for long-document PDF extraction; #505 review-page keyboard traversal. Each merged only after exact-head checks passed.
- Audit evidence recorded 2026-12-27 on #448 (embedded XLSX media), #418 (context/region isolation), #457 (auth-transition/repeat-import), #419 (keyboard/semantics/responsive) and #459 (PDF geometry/memory). Remaining items on those issues are representative-source, installed-app, live-provider or parent sign-off acceptance, not missing unit/widget coverage.
- DOC-C06 inbound-reference scan 2026-12-27: 249 tracked Markdown/MDX files scanned; no ADR-0012A/ADR-0013A references; canonical ADR-0012/0013 and ADR-0015/0016 plus both compatibility notices intact; bare historical ADR-0012/0013 mentions in CHANGELOG/SPRINT status files refer to the canonical subjects. Root index and governance README relative links: no broken targets found.
- Open acceptance issue inventory remains 18: #358, #417-#427, #448, #457, #459, #460, #461, #475. Closing an implementation slice does not close its parent acceptance issue.


- Repository: `phakphum12345/phakphum-calendar`; production branch: `main`.
- Verified main HEAD: `3240563be8faabc72ae04ed7a9c1c46b67b46c03` (PR #471/#473, #480 and #482 merged; canonical DISKPATH refresh completed after the code merges).
- PR #470 is merged and its post-merge manifest refresh, DISKPATH validation, Final Gate and Dependency Security workflows succeeded on the prior merged tree; PR #472 is now merged as `81478d60366ca8dd65211d2e7f897272cfdeea04`. Its exact-head checks passed across PDFium integration, Windows/Linux/Web/Android/iOS/macOS, runtime, format, DISKPATH, Auto Detect, security and Pull Request Gate. The canonical manifest refresh produced the current main SHA above.
- PR #471 (RI-02 embedded XLSX media OCR isolation) is merged at `c5d2e408192e9401f737eef676c75c25f012f3b7`; its exact-head CI passed 13/13 before merge. do not count previous-head results as current-head PASS.
- PR #473 (Documentation Library staged restore preview) is merged at `5071810c6be4baca38e37fd1e1ce7d541100623f`; its exact-head CI passed 14/14 before merge. Do not count previous-head results as current-head PASS.
- Both #471 and #473 had no unresolved review threads or submitted reviews and were mergeable before merge. Post-merge main Final Gate and platform workflows are still being verified.
- Documentation PRs #476 (DOC-C01), #477 (DOC-C03), #478 (DOC-C02) and #479 (DOC-C04) are merged after all exact-head checks passed. Merged: #480 DOC-C05 traceability refresh and #482 DOC-C08 historical audit navigation. Active: #474 live index/authority (checks restarted on current main); #481 DOC-C07 policy/API owners (4 success, 1 active); #483 DOC-C09 AI/Codex precedence (3 success, 1 active); #484 DOC-C10 mixed-section acceptance regression (5 success, 8 active). No active PR is merged until its exact-head checks succeed.
- DOC-02 issue #475 has 10 conflict rows. Evidence review: DOC-C06's ADR identifier collision is remediated in source (canonical ADR-0012/0013 and compatibility notices to ADR-0015/0016); DOC-C01/C02/C03/C04 implementation slices are merged, with residual graph/link/rule/metadata audits still open. No other conflict is considered resolved until its evidence review is complete.
- Open acceptance issue inventory (18): #358 master E2E; #417 RI-02 native source fidelity; #418 RI-03 context semantics; #419 RI-04 review UX; #420 RI-05/06 PDF/OCR semantics; #421 RI-07/CFG template governance; #422 Schedule persistence/offline/sync/backup; #423 Google Calendar OAuth/sync; #424 shift lifecycle/pay; #425 Laravel API/security/tenancy; #426 notifications/AI/UX; #427 install/release/deployment; #448 embedded XLSX media acceptance; #457 guest auth-transition/repeat-import durability; #459 PDF rotation/CropBox geometry; #460 multi-entity workspace backup; #461 Documentation Library offline conflict and disaster recovery; #475 DOC-02 authority/conflict resolution. DOC-01 path enumeration and provisional purpose classification are complete; content-level verification remains partial. DOC-02 authority/conflict review is tracked in #475. These are separate acceptance tracks; closing one implementation slice does not close its parent acceptance issue.
- Documentation inventory: 247 Markdown/MDX files (188 under `docs/`, 59 elsewhere) in the verified main tree at this checkpoint. This is a path count only; content authority, freshness and code/test alignment require separate classification.
- Status discipline: IMPLEMENTED, TESTED, exact-head CI PASS, REVIEWED, MERGED, INSTALLED-APP TESTED, LIVE-PROVIDER ACCEPTED and PRODUCTION-DEPLOYED ACCEPTED are distinct. Queued, in-progress, skipped, stale, missing or prior-head checks are not PASS.
- External acceptance remains separate: owner-supplied original roster files through installed apps, live Google Calendar OAuth read/write/read-back, deployed Laravel HTTPS/database/tenant operation, actual device notification receipt, signed clean-device installation, production deployment SHA and disaster-recovery drills require owner-controlled evidence.
- Next dependency order: complete exact-head #471 then continue RI-02/#448 and RI-03/#418 + RI-04/#419/#457; keep RI-05/#420/#459 acceptance distinct from the merged generated fixture; progress CFG/#421 before expanding #460 workspace restore; then #422/#423/#424/#425/#426/#427 and #461 DR. Parallelize only work that does not share mutable contracts/files or scarce CI runners.

> Historical checkpoints below are retained for audit only and must not override this live checkpoint.

# Master Work Index

## Historical checkpoint — 2026-12-20 08:10 ICT (superseded by the live checkpoint above)

- Verified production `main` HEAD: `2a180fdcba957d58e95b34b90ed77d40387836c3` (PR #469 squash merge).
- PR #469 is merged at `2a180fdcba957d58e95b34b90ed77d40387836c3`. Its exact-head checks were terminal success for Dart/Flutter quality, Windows/Linux full quality, platform activation, Windows/Linux launcher smoke tests, Web/Android/iOS/macOS artifacts, Dependency Security/OSV, formatting, Cross-platform Runtime, Pull Request Gate and canonical manifest regeneration. Reviews and review threads were empty; mergeability was true before merge. Post-merge workflows for this main SHA were queued at the latest poll and are not yet post-merge PASS.
- PR #464 remains open on exact head `c249d475c5ac720d4642a508c93d75fb925cdd80`, based on the pre-#469 main SHA `34b8680377db1f93048c752bd427b9d1ebe1d924`. Earlier exact-head CI failed for two actionable regressions (embedded-media journal fixture missing exact anchor identity; review widget test tapped a confirmation outside the viewport) and stale DISKPATH entries. Both test fixes and manifest refresh were committed, but no workflow runs have surfaced for the new head yet. It is not merge-ready; reconcile it with current main and obtain fresh exact-head CI.
- PR #466 is stale/superseded by merged #469; do not merge. PR #468 is stale (base `d747fe9d9bb337cf8e17e2e0b5cd5db9f2fb2f68`); this documentation branch supersedes its checkpoint and must be reviewed against current main before any merge.
- Open master/workstream issues: #358, #417, #418, #419, #420, #421, #422, #423, #424, #425, #426, #427, #448, #457, #459, #460, #461. These are distinct acceptance tracks; an issue remains open until its source/test/CI/review/merge and external acceptance boundaries are evidenced.
- Live CFG/#421 audit: append-only roster template revisions retain actor/time and support explicit migration, local/remote conflict choice and approved restore-as-new-revision; only personal/organization scopes are supported. Clinic/unit/department remain blocked on #425 tenant authorization. Workspace archive #460 still covers Schedule/tombstones only; templates, employees, settings and pay remain out of archive scope pending per-record CAS/ownership contracts in #421/#424/#425. #461 still requires offline conflict, staged restore, resumable integrity and a successful DR drill.
- Live API/SEC/#425 audit: health/readiness and client-error ingestion are public; the remaining declared v1 routes use the Google-account middleware and throttle group. The protected-route test guards anonymous 401 behavior, but authenticated IDOR/cross-tenant/role matrix, nonce/replay, account-linking/recovery, revocation races and production evidence remain open. See the live addendum in `docs/domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md`.

- Dependency-aware execution order: (1) rebase/fix/validate #464 and complete RI-02/#448; (2) complete RI-03/#418 and RI-04/#419/#457 acceptance; (3) RI-05/#420/#459 rotation/CropBox anchor geometry and page-local fallback; (4) RI-07/CFG/#421 immutable templates/rules/pay configuration; (5) Schedule/#422/#460 workspace backup/restore; (6) Calendar/#423; (7) TXN/PAY/#424; (8) Laravel/API/SEC/ORG/#425; (9) NOTIF/AI/UX/#426; (10) Documentation Library/DR/#461; (11) OPS/REL/#427. Independent work packages may proceed in parallel when they do not share mutable paths/contracts or runner capacity.
- Documentation inventory at this exact main tree: 247 Markdown/MDX files (188 under `docs/`, 59 elsewhere). This is a path inventory only; it does not imply every document body has been reconciled with code/tests. See the 2026-12-20 addendum in `docs/governance/DOCUMENTATION_INVENTORY_AND_AUTHORITY_MAP_2026-11-30.md`.
- Status vocabulary remains strict: PLANNED / PARTIAL / BLOCKED / UNKNOWN / IMPLEMENTED / TESTED / exact-head CI PASS / REVIEWED / MERGED / INSTALLED-APP TESTED / LIVE-PROVIDER ACCEPTED / PRODUCTION-DEPLOYED ACCEPTED are separate states. A queued, skipped, missing, stale, cancelled or action_required check is not PASS.
- External acceptance still requires owner-controlled evidence: authorized original roster files through installed apps, live Google Calendar OAuth read/write/read-back, deployed Laravel HTTPS/database/tenant operation, real device notification receipt, signed clean-device installation, and backup/restore drills.
- Next immediate actions: obtain a fresh exact-head validation for #464 after bringing it to current main; finish DOC-01 path classification and DOC-02 conflict/authority review; then continue the dependency queue without waiting for unrelated PRs.

> Earlier checkpoints below are historical evidence only; revalidate every SHA and workflow before relying on them.

> Earlier checkpoints below are retained as historical evidence and must not override this live inventory.

## Historical checkpoint — 2026-12-20 (reconciled against earlier GitHub heads; superseded)

- Repository: phakphum12345/phakphum-calendar; production branch: main.
- Verified main HEAD: a8c251568290c183034c7c1a794517ac6d876818 (PR #453 merge).
- The first complete post-merge workflow set for that exact main SHA passed: Windows, Linux, Android, iOS, macOS, Web deployment, Dart Format, Dependency Security, Auto Detect CI, Cross-platform Runtime and Final Gate. A later duplicate trigger for the same SHA had Runtime cancelled and Security/Auto Detect re-queued; treat that duplicate separately, not as a failure of the complete successful set.
- Verified merges on this main line: #451 (d95f149432b60c7289b6899eca0f70ea645ad08d), #449 (b92ab5b560084744cbeb32390e77e4e3695e7d14), #452 (348a0eedee8c1d0bea708eaedea3abc866d9e15f) and #453 (a8c251568290c183034c7c1a794517ac6d876818). #453 binds reviewer contexts to source revision, region, date scope and shift-rule semantics; RI-03 remains open for durable snapshots/audit/read-back.
- PR #450 — guest personal import E2E: exact head 41116829bfe9d6a383d4abbdd3d35a89f64b2c0b, base current main, ahead 6 / behind 0, three files. The prior exact head ab2871a reached the Guest mode chooser but failed to open Grid Review: its generic Date/Shift/Employee fixture was not a supported Grid scanner layout. It has been replaced with a source-shaped workbook (month heading, date axis and shift row with Anan on July 24). Fresh current-head CI is queued/pending across Windows, Linux, Android, Web, iOS, macOS, Runtime, Format, Security, Auto Detect and PR Gate. No PASS or merge is claimed until these settle. The slice includes guest-local employee isolation, reviewer confirmation, Schedule commit and Journal read-back after dependency graph recreation.
- PR #456 — RI-03 persisted context provenance: exact head 43fbe5e06b36208c58dee42b5e5ddab05784f2ca, base current main, ahead 8 / behind 0, six files. It serializes immutable per-section context snapshots through prepared/committed provenance and journal recovery, with schema-one compatibility, source/date/employee/template allow-list checks. A further fail-closed audit found that included assignments under context isolation could have a missing assignment date; the latest head now rejects that shape and includes a codec regression. Fresh exact-head CI is queued/pending; no merge.
- PR #458 — RI-05 PDFium text-layer extraction and page OCR fallback: exact head edfff705406e232b5357222fcb4b90d10e86093e, based on current main, 27 files. Adds bounded page-scoped text extraction, normalized fragment geometry, OCR fallback, PDF input guard and Linux native PDFium integration. Exact-head workflows (platforms, Runtime, Format, Security, DISKPATH, Auto Detect and PR Gate) were queued at last poll; no merge or product acceptance is claimed.
- PR #454 — SDK-pinned lock-refresh workflow helper: exact head 86d11172359a7b94c1219ee431bbefde4e292195, base current main. Windows/Linux/Web/Android and Dependency Security succeeded; PR Gate remained in progress; Runtime and Auto Detect remained queued. Do not merge until every required exact-head check settles successfully.
- PR #455 — this documentation reconciliation: current reconciliation-branch head, limited to the two canonical status documents. Its earlier exact-head Auto Detect, Runtime and Security workflows succeeded, but this follow-up refresh creates a new exact-head CI run.
- PR #415 was closed unmerged as superseded by #458. It remains a stale, old-base branch with action_required workflows and is not a validated merge candidate; the current RI-05 implementation/CI path is #458.
- PR #459 — new acceptance issue under #420 for proving PDF text geometry against raster pages across rotation and CropBox/MediaBox offsets, plus safe fallback, Thai/mixed-page fixtures, journal lineage and measured resource use.
- Issue #460 — SCH follow-up under #422: extend the merged Schedule/tombstone-only workspace backup to employees, personal template revisions, settings, clinic/location and pay evidence, with per-record ownership/revision contracts, cross-reference validation, CAS restore preview, idempotent recovery and read-back. Cloud/multi-device work remains blocked behind #421/#424/#425 contracts.
- RI-02 remains partial: #417/#448 still require source-derived XLSX fixtures, semantic reviewer image-to-cell mapping, real Web/iOS OCR acceptance and resource/performance evidence. PR #449 is an implementation slice, not final product acceptance.
- RI-04 remains open: #419 owns review UX/confirmation/accessibility/responsive acceptance. PR #450 verifies initial guest personal import/save/read-back. Issue #457 is a distinct follow-up for authentication transitions during in-flight local import, guest/account isolation, repeat-import durability/idempotency and stale-source invalidation; do not duplicate #450's initial save/read-back.
- Master E2E tracker: #358. Workstream mapping: #417 RI-02; #418 RI-03; #419 RI-04; #420 RI-05/06; #421 RI-07/CFG; #422 Schedule; #423 Calendar; #424 TXN/PAY; #425 API/SEC/ORG; #426 NOTIF/AI/UX; #427 OPS/REL; #448 embedded XLSX media acceptance; #457 guest auth-transition/repeat-import acceptance; #459 PDF geometry acceptance; #460 multi-entity workspace backup/restore.
- Dependency order: finish exact-head #450 and #456; keep #454 lockfile workflow and #458 dependency/PDF branch coherent; complete #417/#448 source-derived XLSX and #459 PDF transforms; then advance RI-04/#457, RI-07/CFG, Schedule, Calendar, TXN/PAY, Laravel security/tenancy, notifications/AI/UX and OPS/REL. Continue to split work into narrow PRs with explicit dependency and acceptance boundaries.
- Status vocabulary remains strict: IMPLEMENTED, TESTED, CI-PASS, REVIEWED, MERGED, INSTALLED-APP TESTED, LIVE-PROVIDER ACCEPTED and PRODUCTION-DEPLOYED ACCEPTED are separate. Queued, pending, cancelled, skipped-required, action-required, failing or unknown checks are not PASS.
- External acceptance remains unverified without owner-controlled evidence: permissioned original roster files through installed apps, authorized live Google Calendar OAuth read/write, deployed Laravel HTTPS/database/tenant acceptance, actual device push receipt, signed clean-device installation and deployed-SHA verification.

> This checkpoint supersedes earlier live-status summaries below. Older dated checkpoints remain historical audit evidence only.


## Historical checkpoint — 2026-12-19 (superseded)

- Verified `main` HEAD: `8ed377d73ccb8355251712b11db19dae1194b85b` (PR #440 squash merge). This replaces all earlier main-SHA references in historical snapshots below.
- Current open PR inventory: #415 (PDF text-layer/OCR hybrid; old base SHA `7a44a9d...`, no current check-runs reported and mergeability not yet clean), #443 (this documentation reconciliation), #444 (RI-02 drawing image media-part provenance), #445 (local workspace Schedule backup/restore), #446 (clean RI-03 organization department identity + responsive review replacement), and #447 (personal shift-template revision history/restore). PRs #434–#436 and original stacked #441/#442 are closed/superseded; #435 was not merged and its clean replacement is #446.
- Exact current code heads and CI:
  - #444 `d17dd57fbb7b65b4984115a29c8723153bc08f72`: platform builds/tests, format and several runtime/gate checks have succeeded; Dart/Flutter quality and iOS are active, Dependency Security is queued. No merge until all required exact-head checks are terminal success.
  - #445 `b58a95dc6dbcb51e79fe246fb141e5c3d43d6406`: latest head contains constructor wiring corrections for `expectedDestinationRevision` and the private repository field after an earlier Windows analyzer failure. The earlier Android build failure was caused by Maven Central HTTP 429 responses, not a confirmed source error. Fresh exact-head workflows are queued; the earlier failures are not evidence for the new head.
  - #446 `5300bc1987e45384003eefe49067eba4b977c9c2`: clean replacement based directly on current main, ten intended changed files (eight identity bridge + two responsive review files); exact-head checks are queued.
  - #447 `4c33ccfd1da649a44b3c4b0fea7e191c20bfbc00`: immutable shift-template revision history and explicit append-only CAS restore; exact-head platform checks are queued/in progress, no completed failure observed at this poll.
  - #443 documentation head `bdc23dd8bd588f7f01a01874405c7e9e8e528e91`: documentation/security workflows queued; this update creates a new exact-head validation run.
  - #415 `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`: based on older main `7a44a9d...`; no check-runs currently exposed for its head. Treat as blocked/stale pending workflow activation and rebase/revalidation, not as PASS.
- No PR is merged while required checks are pending, queued, cancelled, skipped-required, failing, or unknown. A previous-head failure does not transfer to a newer head; verify the exact current head.
- Product acceptance remains separate from CI: deployed Laravel/database tenant acceptance, live Google Calendar OAuth write/read-back, original roster-source import through the installed app, real notification delivery, signed clean-device installation and deployed-SHA verification remain unverified without owner-controlled evidence.
- Scope boundaries: #444 preserves image media-part provenance but does not yet claim embedded-image OCR or full original-workbook-to-journal extraction. #445 covers local canonical Schedules and tombstones only, not employees/templates/settings/pay, cloud/multi-device sync or a full workspace UI. #446 preserves local Department identity and maps server identity only through exact unique employee-code membership matches. #447 restores old templates by appending a new CAS-protected revision; it does not overwrite immutable history.

> This checkpoint is the current execution reference. Earlier dated checkpoints below are retained as historical audit evidence and must not override these facts.

## Live reconciliation checkpoint — 2026-12-19 (latest live reconciliation)

> This checkpoint supersedes earlier inventory snapshots below where they conflict. Historical entries remain for audit only.

- Verified production branch: `main`; exact HEAD: `7a44a9dd832d7e4df31335c5828e47e23bccb3b6`.
- Verified merges on this main line: #433 (tenant-scoped Laravel departments), #438 (account-bound Google Calendar OAuth clients), #431 (merged-range source evidence), #416 (project acceptance specifications/E2E protocol), #437 (revision-safe backup/restore preview), and #439 (mandatory provider read-back validation before Calendar mutations).
- Post-merge workflows for exact `main` SHA `7a44a9dd...` have settled successfully: Final Gate, Web build/deploy, Auto Detect CI and Dart/Flutter quality are successful; Windows, Linux, Android, macOS, iOS, format audit, Dependency Security and Cross-platform Runtime are also successful. Steps explicitly skipped by change-scope conditions are not counted as PASS.
- Open implementation PRs: #415 (PDF text-layer/OCR hybrid; `action_required`, owner activation required), #440 (department admin UI; platform builds/tests and format audit successful; PR gate is collecting evidence, security/Auto Detect/runtime suites still open), #441 (organization department identity bridge stacked on #440; clean eight-file diff, page/revision-safe context identity; all platform tests/builds and runtime tests successful, gate/security/Auto Detect still open), #442 (department-aware review UI stacked on #441; current head includes explicit semantics container + semantic-label test fix, exact-head platform CI running/queued), #444 (RI-02 drawing image media-part provenance; all platform builds/tests, format, Auto Detect, PR Gate and Cross-platform Runtime successful; Dependency Security queued), and #445 (SCH local workspace Schedule backup/restore; current head `af5594a...`, clean single-definition service, conflict/tombstone hardening; exact-head CI queued). Open documentation PR: #443.
- PR #440 current head: `b96411dbea191795f00bacc28bb985399d937e74`; PR #441 current head: `4419ef39da74402ecb246a126f269ab3313c5e50`; PR #442 current head: `cb193dba53660cbacb3cde4a59ec690355505a93`; PR #444 current head: `129952622f5dcf564b07b53e897eff34caae478d`; PR #445 current head: `af5594a6646692adf228c36d7d5eae959d6dce3f`. The clean dependency chain is #440 → #441 → #442. #444 and #445 are independent branches from current main.
- PR #437 and #439 are merged, not open. #437 covers one Schedule per artifact. PR #445 adds local workspace enumeration, live Schedule + tombstone manifest, preview and resumable create-only restore with exact-field manifest validation and verified tombstone retries, but does not include templates/config/pay/cloud/multi-device or export UI. Its service currently contains one declaration per type after a duplication/root-parser repair; exact-head CI is still pending. #439 enforces fail-closed bounded provider read-back; this does not establish live Google account acceptance.
- PR #415 exact head remains `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`; all recorded runs are `action_required` with no jobs. This is a workflow-activation blocker, not a pass or a code test failure.
- Superseded PRs #434–#436 remain closed; their clean replacements are #440–#442 and do not replay #433 backend/API changes.
- Status vocabulary remains strict: IMPLEMENTED, TESTED, CI-PASS, REVIEWED, MERGED and LIVE-ACCEPTED are distinct. Pending, queued, skipped-required, cancelled, `action_required` or unknown checks are not PASS.
- External acceptance remains outstanding: deployed Laravel origin/database and tenant acceptance, live Google Calendar write/read-back on authorized accounts, permissioned original roster-source acceptance through installed app, real push delivery, clean-device signed installation and deployed-SHA verification.

## Superseded reconciliation checkpoint — 2026-12-19 (updated 12:40 ICT)

> This checkpoint supersedes older inventory snapshots below where they conflict. Historical entries are retained as history, not current status.

- Verified production branch: `main`; exact HEAD: `cf1dd180a72fa15e58616f2ff7f1a8a1b9afc664`.
- Active PRs at the latest reconciliation: [#415 — PDF text-layer geometry with OCR fallback](https://github.com/phakphum12345/phakphum-calendar/pull/415) (head `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`), [#416 — RI-02/03/04 specifications and protocol](https://github.com/phakphum12345/phakphum-calendar/pull/416) (head `084f3beb822f789c1850f8ab3987f707a172cac7`), and [#428 — exact merged-range inventory](https://github.com/phakphum12345/phakphum-calendar/pull/428) (head `62f41a02dca4c90cc47ea146886592dd3b3674e5`). All target `main`; none is marked merged in this checkpoint.
- PR #415 has no submitted reviews and no inline review threads in the latest inspection. Do not infer approval from the absence of review threads.
- PR #415 at head `c41a01f...`: workflow runs currently report `action_required` with no jobs; this is not a pass and requires workflow activation/approval through the repository's Actions controls. Prior-head failures included Android Maven Central HTTP 429 and Linux PDFium integration test `firstWhere` on an empty fragment list. PR #416 at head `084f3beb...`: Dependency Security and Retry unstarted Xcode jobs passed; Auto Detect CI and Cross-platform Runtime remain queued. PR #428 at head `62f41a...`: exact-head workflows have just been re-triggered and are queued/pending; no test pass is claimed. Fetch each exact head again before any merge decision.
- Live work register at this checkpoint: open PRs #415 (RI-05/06), #416 (specifications/protocol/docs) and #428 (RI-02 merged-range inventory); master tracker #358; workstream Issues #417–#427 cover RI-02, RI-03, RI-04, RI-05/06, RI-07/CFG, SCH, CAL, TXN/PAY, API/SEC/ORG, NOTIF/AI/UX and OPS/REL respectively. Re-run inventory before every subsequent scope/status update.
- `DELIVERY_STATUS.md` previously carried a 2026-12-10 historical banner and old references. This checkpoint is the current evidence snapshot; older sections remain historical.
- RI-02/03/04 detailed acceptance specifications and the one-pass completion protocol are introduced alongside this checkpoint. Their existence does not imply implementation acceptance.
- Status vocabulary: IMPLEMENTED (code exists), TESTED (named tests passed on exact SHA), CI-PASS (required exact-head workflows passed), REVIEWED (review gate satisfied), MERGED (verified on main), LIVE-ACCEPTED (real account/provider/device/production evidence). Never collapse these states.


> **Historical repository snapshot (verified 2026-12-19, Asia/Bangkok):** production `main` is `aad758309326a3d4abf9c94a86073300972f123e`. PR #401 and PR #403 are merged. The current open PRs are **#402**, **#405**, and **#406**, all targeting `main` from this exact base. PR #406 is this live-index documentation refresh itself; it is included in the inventory to keep the snapshot complete. PR #402 is the guest personal file import path; PR #405 is RI-01b selectable mixed-region review. Their latest heads and exact-head CI snapshots are recorded below. No PR is approved for merge until all required checks and review findings pass on its current immutable head. Issue #358 remains the master E2E tracker. Older dated checkpoints below are historical evidence only and must not override this live baseline.

## Historical repository inventory — verified 2026-12-19 (superseded by the live checkpoint above)

- Repository: `phakphum12345/phakphum-calendar`; production branch: `main`.
- Verified production `main` SHA: `aad758309326a3d4abf9c94a86073300972f123e`.
- Main exact-SHA check-run snapshot at refresh: 10 success, 4 queued, 16 skipped, 0 failures (30 total); this is a CI snapshot only, not installed-app or production acceptance. Re-fetch before treating queued checks as complete; skips are not product acceptance.
- Current open PR inventory: **#402, #405 and #406**.
- [PR #402 — personal file import without Google sign-in](https://github.com/phakphum12345/phakphum-calendar/pull/402): current head `04503ffb3b8ca6b9635c6bc4267a9a631ed989c6`; base `aad758309326a3d4abf9c94a86073300972f123e`. The branch adds guest-local personal import, account-aware template selection, mixed Grid+legacy recovery, queued-write repository isolation, no implicit upload after later sign-in, and regressions for empty conversion, Unicode checkmark variants and exact identity matching (e.g. Ann vs Annette). A previous head `39ef9ab...` exposed two test-fixture failures; those were corrected on later commits. The latest head's exact check snapshot at 05:17 ICT was 21 success and 3 skipped, with no failures. Two current, non-outdated Codex findings remain open: marker filtering for the configured legacy parse and gating imports until account Schedule loading completes. Do not merge until both are fixed, reviewed, and every required exact-head check passes. Three actionable review findings have been addressed and their threads resolved. Do not merge until all required checks pass on `04503ff...` and the latest review has no unresolved findings.
- [PR #405 — selectable and groupable mixed Grid regions](https://github.com/phakphum12345/phakphum-calendar/pull/405): current head `4d6ff519e4c58ec5399f45092d02cf63b34a5519`; base `aad758309326a3d4abf9c94a86073300972f123e`. RI-01b adds per-region selection, select-all/clear, explicit confirmed merge/grouping, original cell coordinate/raw/formula evidence, duplicate-source safeguards, unselected-region parsing, strict context isolation and review-decision reset only after successful validation. Grouped sections are now bound to a matching synthetic region candidate in the review/provenance evidence, while original region IDs remain in grouped evidence. The latest exact-head check snapshot at 05:17 ICT was 16 success, 5 failure and 3 skipped. The five failing checks include three platform/full-suite gates caused by the same three failing Grid review widget tests on Linux and Windows (1432 passed, 3 failed, 1 skipped), plus the dependent core gate and Auto Detect CI. Fix the three widget regressions and rerun all exact-head checks before merge. Do not merge until all required checks and review pass on `4d6ff51...`.
- [PR #406 — refresh live E2E work index](https://github.com/phakphum12345/phakphum-calendar/pull/406): current head `6e7abd56b56fd33862ee5966a51febfa3ba95adf`; base `aad758309326a3d4abf9c94a86073300972f123e`. This documentation PR is included in the open-PR inventory. Its current check snapshot at 05:17 ICT was 8 success and 5 skipped, no failures; the review findings about inventory completeness and timestamp were addressed by this update. Re-fetch checks and obtain a clean review before merging.
- PR #401 and PR #403 are merged and included in the current main history. Earlier main snapshot `8ce3c307...` is historical, not the current main baseline.
- Issue #358 is the master E2E tracker. Keep its live SHA, PR heads, exact-head check results, review state, workstream inventory and external acceptance blockers synchronized.
- Keep CI, installed-app acceptance, permissioned original-source acceptance, live provider acceptance, production deployment and signed release acceptance separate. A green CI gate is not proof of a working installed app or production integration.
- No live Google Calendar provider write/read-back, ordinary non-owner OAuth, production Laravel/database deployment, real notification delivery, signed clean-device installation or deployed public SHA acceptance is claimed without direct evidence.

## Immediate execution order

1. **PR #402 — guest personal file import without Google sign-in:** finish exact-head CI and review for `04503ff...`; fix any failing tests/workflows with regression coverage; merge only when every required check passes; verify actual post-merge main SHA and workflows.
2. **PR #405 — RI-01b selectable mixed-region selection/group/merge:** finish exact-head CI and review for `4d6ff51...`; verify merged source-region provenance binds to accepted section IDs/bounds; address any findings; rebase onto the post-#402 main if required; merge only after all required checks pass and verify post-merge main.
3. **RI-02 / RI-03 / RI-04 — native source fidelity, context-scoped semantics and review UX:** complete workbook metadata/drawings/formulas/multi-level headers/blank gaps and section context; preserve uncertainty and reviewer decisions; add accessibility and responsive tests.
4. **RI-05 / RI-06 — image/PDF semantic acceptance and source revision reconciliation:** keep coordinate spaces page/crop/source-bound; reconcile selected OCR observations to date/person/shift values; invalidate stale geometry on text/source changes; retain revision lineage, explicit conflict resolution and Journal recovery.
5. **RI-07 / CFG — template/catalog governance:** local personal templates plus authorized shared catalog; Laravel persistence, role/tenant controls, versioning, audit, rollback and non-destructive suggestion/promotion.
6. **SCH — Schedule persistence/recovery/sharing:** export/migrate/restore local data safely before backend mode; CAS, tombstones, offline drafts, overrides, Given/Received/Cancelled and cross-device/MySQL concurrency.
7. **CAL — Google Calendar lifecycle:** OAuth for ordinary non-owner accounts, least-privilege scopes, preview/explicit confirm, deterministic event IDs, ETag conflict handling, serialized writes, ledger/journal, read-back and delete/update safety.
8. **TXN/PAY — Shift Pay evidence and statements:** contractor modes, rule configuration, verified work evidence, approval, snapshot history and monthly/personal statements through Laravel APIs.
9. **API/SEC/ORG — backend readiness, security and organization:** deployed HTTPS Laravel, health/ready/auth/CORS, tenant isolation, migrations, backups, restore, audit, secret handling, rate limits, operational alerts and production rollback.
10. **NOTIF/DOC/AI/UX — notifications, documentation, optional intelligence and UI:** real device delivery/acknowledgements; complete traceability; analysis stays behind the scenes; UI remains a normal user-facing project control panel; no AI-generated shift assignment without reviewer confirmation.
11. **OPS/REL — installed and release acceptance:** repeatable clean install/upgrade/uninstall, web deployment, Windows/macOS/iOS/Android as supported, platform-specific signed-release credentials only from the owner, performance/accessibility, data migration and real-user workflow verification.

## Execution and evidence protocol

`READ → INVENTORY → DOCUMENT INGESTION → RECON → GAP ANALYSIS → DEPENDENCY PLAN → IMPLEMENT → TEST → SECURITY AUDIT → CREATE/UPDATE PR → CI → REVIEW → MERGE → POST-MERGE VERIFY → NEXT DEPENDENCY → FINAL DELIVERY`

- Tie every code/test result to an immutable exact SHA. A skipped, pending, cancelled, failed, stale or unknown required check is not PASS.
- On each failure, inspect the first actionable job log, source and coupled tests/workflows; fix root cause and add a regression before retesting.
- Preserve user data, source provenance and confirmed user-defined configuration. Imports may suggest changes but must never silently overwrite confirmed shift/template/time/pay rules. Keep history, actor/time audit, rollback and conflict detection.
- Routine personal file import must work without Google sign-in. Group/Drive/Sheets/Calendar actions remain separately authenticated and authorized. Signing in later must never implicitly upload a local personal schedule.
- Do not merge an unreviewed or failing exact head. After every merge verify the actual main SHA and post-merge workflows before starting the next bounded dependency slice.
- Record external blockers (original source permission/de-identification, live backend URL/credentials, Google OAuth consent/scopes, Apple signing, real devices) without stopping independent implementation.
- CI/test success does not equal installed-app, original-source, live provider, production deployment, or signed release acceptance.

## Active execution record

### Roster import — current evidence and remaining acceptance
- Issue #358 now carries the expanded no-fixed-structure acceptance scope and dependency-ordered work packages RI-01 through RI-08. The normative spec adds Section 21 for workbook variability, OOXML metadata and variation-based acceptance.
- **Live PR work in progress:** PR #402 implements personal file import without Google sign-in and protects local Schedule persistence; its current exact head and check state are in the repository inventory above. PR #405 implements RI-01b candidate selection/grouping/merge; selected and unselected regions retain source-coordinate evidence, and grouped sections now reference a matching synthetic candidate in the review/provenance session. Both remain pending fresh exact-head CI and review; neither is marked complete or merged.
- RI-01a implementation on `main` adds an OOXML metadata reader for worksheet visibility (visible/hidden/veryHidden/unknown), hidden row indexes and hidden column indexes; WorksheetInfo/WorkbookInfo retain this evidence and scanner summaries/warnings keep hidden worksheets in the inventory rather than dropping them.
- Regression fixtures cover hidden/veryHidden sheets, hidden rows/columns, unknown metadata and scanner retention. Exact-head validation is required before this slice can be marked accepted; the preceding code head had dependency resolution, static analysis and formatting baseline successful, while unit tests and platform workflows were still running. Re-fetch the PR's current head and checks before assigning status.
- RI-01a remains **implementation present / acceptance pending**. The review UI currently surfaces scanner warnings; explicit reviewer policy for including/excluding hidden rows/columns is still required. Formula cached values, named ranges, comments/notes, drawings/images and full OOXML fidelity are not claimed.
- Next dependency order: RI-01b arbitrary mixed-region selection/group/merge; RI-02 remaining native-source fidelity; RI-03 context-scoped semantics; RI-04 review UX/accessibility; RI-05 multi-page image/PDF semantic acceptance; RI-06 source revision reconciliation; RI-07 template catalog governance; RI-08 cross-channel E2E/security/recovery. Do not mark any package complete from documentation alone.


### Implementation evidence already merged to main
- Measured crop geometry maps cropper coordinates back to EXIF-normalized source-image pixels, including cropper quantization, quarter-turn transforms and decoded-image scaling; missing geometry remains explicitly unknown.
- Structured OCR word/line observations and normalized bounds/confidence are carried through review and privacy-minimized durable provenance on `main`. The Grid Review path passes the exact OCR crop bitmap in memory to a reviewer-drawn three-role cell editor (date/person/shift); each role rectangle is fingerprint/coordinate-space bound, must contain its selected observations, and the shift rectangle becomes the assignment source bounds. No rectangle is inferred from word boxes or alignment bands. Historical exact-head CI on the 2026-12-11 integration head is not current-main CI evidence; permissioned real-image acceptance remains blocked on source material and approval.
- Region candidates propagate through source adapters, review and canonical provenance. Grid Review supports explicit per-sheet splitting, cancellation and independent reparse with source coordinates; one blank spacer/date column remains within a candidate.
- Source-first personal templates are connected after source parsing as suggestions only, with explicit promotion, hashed per-user device-local storage, account-switch revalidation and serialized saves. Shared organizational catalogs remain open.
- Notification preference APIs and delivery-history API/UI have deterministic Laravel/client tests. Provider acceptance is not equivalent to device display.
- Exact-head CI status is tracked in Issue #358 and must be re-fetched after every branch update; do not attribute prior green checks to a newer head.
- PR #389 adds source-derived multi-worksheet workbook E2E through canonical journal read-back. Earlier integration work also provides PREPARED→COMMITTED region-candidate retention, accepted region identity/bounds preservation, conditional Calendar gateway capability guards, per-Schedule import commit/recovery serialization within one Dart isolate, and deterministic backend journal tie ordering. Multi-process/MySQL concurrency and original-source acceptance remain separate.

### Remaining work — dependency order

1. **GOV-01 — repository and documentation reconciliation (inventory pagination complete; content reconciliation remains open)**
   - Verified all 358 PR records, 378 branch refs and 259 Issues-endpoint records; repository Issues are enabled and #358 is the sole non-PR issue.
   - Compared every closed-unmerged PR head with current main and classified all 26 unlinked branch refs; see the 2026-12-10 inventory. Preserve every ref and do not merge divergent historical commits without a current requirement.
   - Remaining: row-by-row canonical document/body review, closed-PR unique-content verification where no later source evidence is conclusive, and reconciliation of work-package IDs, traceability, delivery status and acceptance evidence.
   - Map each requirement to source paths, migrations/routes, tests, PR/head SHA and external acceptance.

2. **IMP-03 — crop geometry and image provenance (implementation present; acceptance partial)**
   - The cropper path now captures its measured image-coordinate rectangle and converts it to EXIF-normalized original-image pixels, accounting for cropper integer quantization, user quarter-turns and decoded-image scaling.
   - Adapter tests cover bounds, quantization, all four quarter-turns and scaling. Do not infer a rectangle from output dimensions.
   - Remaining: verify every supported capture path/platform, keep geometry explicitly unknown when no measurement is supplied, and accept permissioned/de-identified real images.

3. **IMP-04 — OCR observations to semantic roster cells (implementation present; acceptance partial)**
   - Preserve provider observation IDs, text, confidence and geometry independently through review and redacted provenance/journal.
   - Reviewer-selected date/person/shift observations are bound to each assignment; canonical conversion compares selected OCR date, employee and original shift text against the parsed assignment and fails closed on mismatch. Selected observations and section-layout changes invalidate affected mappings.
   - Reviewer-drawn date/person/shift cell regions are checked against role-specific observations; shift-cell source-location and page provenance are persisted. Unit tests cover semantic mismatch, Thai Buddhist short-year evidence, PDF page geometry and mapping persistence.
   - Positive PDF assignment inclusion → canonical Schedule → Journal commit/recovery/read-back E2E is now merged in PR #393. PR #395 is adding widget regression coverage and production invalidation for stale OCR selections/cell bounds after date correction or Section replacement; do not mark that slice complete until its exact-head CI passes and it is merged.
- Remaining: image/PDF OCR edit invalidation and fresh-geometry recomputation/fail-closed tests beyond the covered review transitions; original-source transform verification for every capture path; permissioned/de-identified X-OPD/PORTABLE/US Clinic real-image/PDF acceptance through the installed app. Never generate shifts from alignment bands or ambiguous text.
4. **IMP-01/02 — universal source-backed import acceptance**
   - XLSX/source-derived multi-sheet workbook has an E2E regression path through Grid scan → reviewer decisions → canonical conversion → Schedule persistence → Journal read-back (PR #389).
   - Remaining: run a permissioned/de-identified derivative of the original X-OPD/PORTABLE/US Clinic files through the installed app's actual intake path; complete Google Sheets, image/OCR, PDF and supported URL/delimited acceptance; test merged/multi-level headers, mixed regions, blank date columns, source coordinates, sheet/section identity and anomaly diagnostics. Markdown exports are not substitutes for workbook provenance.
   - Never infer missing dates or unlabeled shifts.
5. **SCH-01/02 — Schedule persistence, sharing and recovery**
   - Verify canonical Schedule approval, persistence, revision/CAS, offline drafts, conflict resolution, tombstones, cross-device recovery and Journal read-back. `main` includes per-Schedule import commit/recovery serialization in one Dart isolate, returns all committed remote candidates, breaks equal-timestamp ties by backend record ID, prefers the candidate whose accepted fingerprint matches the live Schedule, and revalidates the exact importRunId at confirmation. Workflow/gateway tests cover concurrent commits, newer losing candidates, exact-run recovery and mismatched fingerprints. Remaining: real multi-device/MySQL concurrency acceptance, journal pagination/retention and cross-process behavior.
   - Preserve Given/Received/Cancelled/user overrides across reload and resync.
   - Complete organization sharing and tenant isolation.

6. **CAL-01 — Google Calendar provider lifecycle (production engine implemented; live acceptance pending)**
   - The production composition in `AppDependencies` wires `calendar_engine`: deterministic provider event IDs, ETag-bound conditional PUT/DELETE with provider-identity checks, 412 stale-precondition handling, insert/update/delete ambiguous-outcome reconciliation, bounded provider timeouts, per-event results, and a server lease plus durable operation ledger with recovery.
   - Focused gateway, resilient-executor, ledger, workflow and roster-to-calendar E2E tests cover ETag races, deterministic insert adoption, interrupted-operation recovery, lease rejection and provider event IDs.
   - Incremental `syncToken` / HTTP 410 recovery is implemented in `IncrementalGoogleCalendarSyncGateway` and wired through production `AppDependencies`; the provider cursor and managed-event snapshot are persisted together per authenticated account and Calendar ID. Exact PR #377 CI passed, but live Google OAuth/provider acceptance remains separate and open.
   - `lib/features/calendar_sync` is a separate generic adapter and is not wired by the production `AppDependencies` composition. Its Google repository currently has unguarded update/delete methods; keep this alternate path out of production and harden or retire it before wiring.
   - Remaining: authorized live Google Calendar account write/read-back and ordinary non-owner OAuth acceptance, including post-write provider verification. Keep deterministic HTTP mock tests separate from live-account acceptance.

7. **TXN/PAY — duty transactions and compensation**
   - Complete Give/Receive/Exchange lifecycle, authorization, revocation races, fulfillment evidence, Shift Pay parity, immutable statements and approved employer-rule acceptance.
   - Do not invent compensation policy.

8. **API/SEC/ORG — shared backend and identity**
   - Complete route-by-route error/Request ID matrix, ordinary non-owner OAuth/session lifecycle, tenant/role/IDOR/revocation matrices and multi-user shared-backend acceptance.
   - Verify Laravel migrations and operational database behavior in the deployed environment.

9. **NOTIF/DOC/AI/UX — supporting product workflows**
   - Verify actual Web Push/VAPID delivery and device receipt; notification preferences and history remain distinct from provider acceptance.
   - Complete Documentation Library audit, managed folders, integrity-checked backup/restore and offline conflict recovery.
   - Harden AI permissions, privacy, prompt-injection boundaries, safe actions and observability.
   - Complete responsive, accessibility, localization, performance and clean-install journeys for every claimed platform.

10. **OPS/REL — production and release**
    - Owner-controlled HTTPS configuration, secrets, database, monitoring, backup/restore, rollback and deployment.
    - Verify the public deployed SHA, production health and post-merge workflows.
    - Keep production-only items BLOCKED/UNKNOWN until direct evidence is available.

## CFG-04 — configurable shift and roster settings persistence (PARTIAL)

- CFG-04A safety foundation, CFG-04B Shift Templates backend repository, and CFG-04C personal Roster Template Catalog backend repository are merged in PR #382.
- The Laravel API stores versioned personal and organization configuration documents with CAS, immutable revisions and active-membership / owner-admin authorization for organization writes. Flutter uses an account-scoped local cache, explicit first migration, read-back validation, and conflict/ambiguous-write states.
- Confirmed settings must never be silently overwritten by import or migration. Local data is preserved while awaiting explicit approval. Pending migration digests are not server-confirmed digests, and the approval requirement must survive repeated loads/restarts.
- Remaining CFG-04D: user-facing migration preview/approval; explicit conflict resolution for use-remote / keep-local and ambiguous-write recovery; organization-scope catalog repository and user-facing scope selection; tests for offline restart, account switching, CAS 409, ambiguous writes, migration and organization membership revocation; exact-head cross-platform validation.
- Keep CFG-04D and the full release gate open until its migration, organization-scope, conflict/recovery and cross-platform acceptance is complete.

## Execution protocol

- Use dependency-ordered, reviewable PR slices against the latest `main`; each slice must have a bounded claim, source-linked tests and an explicit list of remaining acceptance. Do not keep obsolete integration branches or Draft PRs as the assumed source of truth.
- Before every change, re-fetch the current branch head and file blob SHA. Preserve source/API/schema/business behavior unless a compatible requirement requires change.
- CI is a continuous diagnostic feedback loop, not a source-edit freeze. Keep every result tied to its exact SHA. As soon as a job fails, collect its logs, identify the first actionable/root failure and trace dependent files, callers, models, serializers, persistence, APIs, migrations, platform implementations, tests and workflows. Fix confirmed causes in dependency-aware batches while unrelated workflows continue; do not wait for every workflow in the round.
- Continue observing newly arriving checks and rerun validation on each new exact head. Only the final merge/release decision waits for every required check to reach terminal success on the exact final SHA. Missing, pending, failed, skipped-required, cancelled, stale or unknown required evidence is not PASS.
- CI green is not acceptance. Each work package needs source-linked tests and user-journey evidence.
- Before final merge, verify exact base/head SHA, full diff, reviews, unresolved threads, mergeability and all required checks. After merge, verify merge SHA equals actual main SHA and inspect post-merge workflows.
- Do not claim background work, live provider acceptance, production deployment or signed installation without direct evidence.

## External acceptance blockers

- Actual original-workbook app-pipeline acceptance (the source workbook is available privately in the Library; keep staff-identifying bytes out of the repository).
- Authorized live Google Calendar test account and ordinary non-owner OAuth account.
- Owner-controlled production Laravel HTTPS origin, database and secrets.
- VAPID configuration and real browser/device notification test.
- Public deployment and exact deployed-SHA verification.
- Signed clean-device installation evidence for platforms claimed as supported.

## Canonical authority

- This file is the live work index; historical snapshots below are retained for audit only.
- `docs/PROJECT_WORK_BREAKDOWN_AND_DEPENDENCIES_2026-12-04.md` owns detailed work-package IDs and dependencies but requires a fresh row-by-row reconciliation against current main.
- `docs/engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md` owns the execution and evidence rules.
- `docs/DELIVERY_STATUS.md` owns CI/CD and release policy; its live snapshot requires refresh.
- Source/configuration establishes implementation; tests establish only the cases they execute; accepted ADRs establish decisions; exact-head CI/runtime evidence establishes delivery status.

---

## Historical snapshots retained below

## Latest verified repository baseline

- Repository: `phakphum12345/phakphum-calendar`; production branch: `main`.
- Current main SHA: `568dc004229257ca4e446881395b0b69fcf33f7e` (PR #282 squash merge).
- PR #271 exchange-and-return fulfillment coverage is included in main history.
- PR #274 bounded retry for same-repository Xcode jobs cancelled before runner start is merged at `46b0cf8036cbf983ac02e736d348c29d00901069`.
- PR #277 stale Xcode retry cancellation and fail-closed origin handling is merged at `a3273d126ef172aaf17578194852f933728af87e`.
- PR #281 cancellation of obsolete queued Xcode runs is merged at `7313034d8dfa8351c27e92e0345a1571c7e1d315`.
- PR #280 shared Laravel JSON error envelope, safe bounded details, 5xx redaction and Request ID middleware is merged at `f2c99c206cce208080af332c9f0fc665e2d5c6ac`.
- PR #282 persists Request ID on notification outbox intents and propagates it to the Web Push provider as `X-Request-ID`; merged at `568dc004229257ca4e446881395b0b69fcf33f7e`.
- PR #273 was closed without merge; its macOS runner-label experiment did not establish Xcode availability.
- Current open PR count: **6** — #270 structured transaction errors, #275 live index/ADR reconciliation, #276 Web Push HTTPS and request correlation, #278 Documentation API error details/correlation, #279 Shift Pay rounding parity, and #283 native macOS Google OAuth wiring.
- Current exact PR heads after synchronizing branches with main `568dc004229257ca4e446881395b0b69fcf33f7e`:
  - #270: `044e9e22fd0802effbfc914378a24c06d8f6c3a7` — exact-head CI has started; Windows, Linux, Android, Web and core gate evidence is still running or queued.
  - #275: `f99f22a87cef3e2738832e090cf7a2f38f045293` — documentation/ADR-only remaining diff; no exact-head workflow run was emitted after the branch update. Its status text and historical references still require reconciliation before merge.
  - #276: `a527238afd25c1149d2c3289b81ac649a8f411ff` — exact-head CI has started; Web Push HTTPS validation and request-correlation tests are awaiting completion.
  - #278: `6c70a74a44a91306d5a405783b82d8f2084dc13e` — exact-head CI has started; Documentation API structured-error and correlation tests are awaiting completion.
  - #279: `13ca9cdbb1125970abd30979471ef7b963bfedcb` — exact-head CI has started; Dart/PHP half-up rounding tests and platform checks are awaiting completion.
  - #283: `a4001ed23b0483fcddcb46d9f4b4a91189f3f620` — exact-head CI has started; native macOS OAuth configuration must be verified by a successful Xcode build.
- PR #282 exact-head Laravel, dependency-security, Dart/Flutter quality and cross-platform checks passed before merge. Post-merge verification on main SHA `568dc004229257ca4e446881395b0b69fcf33f7e` completed: all 11 applicable check runs passed. Four retry/cancel helper check-runs were skipped because no retry/cancellation action was needed; they are not counted as passes.
- Xcode jobs cancelled before acquiring a runner are not build passes. The retry/cancellation workflows address runner queue failures, but each current PR head still needs its own applicable Xcode evidence. A skipped retry helper is not a successful Xcode build.
- The current main recursive tree contains 1,533 tracked entries, including **221 Markdown files**.
- Production deployment and deployed SHA are **not verified**. A workflow named Build and Deploy Web is not proof of successful publication or deployed-SHA verification.
- The previous full-platform Final Gate on `7313034d8dfa8351c27e92e0345a1571c7e1d315` is historical evidence only; it skipped release artifacts and Pages publication behind the backend configuration guard.
- ADR identifiers are being reconciled: ADR-0015 is the canonical Timeline persistence/Drive backup record, ADR-0016 is the canonical Shift Transaction lifecycle record, and historical ADR-0012/0013 paths remain compatibility notices.
- Reviews and review threads must be rechecked on each exact head immediately before merge. No pending, failed, skipped, cancelled or unknown applicable check may be counted as PASS.

## Unlinked branch audit

- The repository currently lists 299 branches across three GitHub branch pages.
- More than 50 high-priority branches have been compared against current `main`
  across roster parsing/import, Calendar sync and verification, shift
  transactions, Shift Pay, Timeline, notifications, Google integration,
  organization, AI, UI, security and CI.
- In the reviewed set, branch-only changes were either already identical to
  current `main`, had no commits ahead, or were older snapshots superseded by
  newer mainline implementations. Examples include the X-OPD fidelity test
  branch, roster display customization, universal roster axis parser,
  transaction Calendar verification, notification outbox foundation, and
  Timeline retry/recovery branches.
- File-level comparisons confirmed that multiple high-priority orphan branches are already integrated or superseded: the X-OPD row-33/blank-column test branch, roster display settings and year overview, multi-sheet scanner, Calendar sync coordination controller/migration and resume executor, transaction effective-Sync-ID resolver, personal Shift Pay statement/estimate/correction controllers and migrations, and Google scope-routing client/tests are identical to or older than main. Several old transaction, organization, notification and parser branches contain earlier implementations than the current mainline versions.
- No reviewed orphan branch has been merged wholesale. Old branches often lack later security, tenant, sync-identity or lifecycle changes; cherry-picking them without a file-level audit would risk regression.
- This is a high-priority branch audit, not yet an exhaustive review of all 299
  branches. No branch has been deleted or force-updated as part of this audit.
  Any remaining branch with genuinely unique tree changes must be reviewed
  against current source and tests before it becomes a PR.

## Current workstream status

| Workstream | Current evidence | Remaining work |
|---|---|---|
| Calendar and Duty Roster | Horizontal/vertical Grid parsing, reviewer-selected orientation, source provenance and recoverable persistence are on main. PR #255 merged X-OPD blank-column provenance tests; #309 shift-code registry integration; #310 vertical cropped-image layouts; #320 XLSX-to-backend persistence/journal-readback/Calendar-preview E2E; #322 OCR date-order diagnostics; #324 camera/gallery capture. | Original X-OPD/PORTABLE/Clinic workbooks remain external acceptance blockers. `main` exposes an explicit Google Sheets Grid review route through `GoogleSheetsGridRosterAdapter` and `GridRosterImportWorkflow.scanGoogleSheets`, while retaining the legacy column-mapping route. The Drive lookup and file check are read-access based (not owner-only), so a Sheet shared with the active Google account is eligible; picker copy is being corrected to say this. Hidden-sheet metadata, formula-empty/style fidelity, arbitrary merged/multi-level layouts, large-file pagination/performance and live Calendar override-preservation remain open. |
| Shift Transactions | Laravel transaction service, approval/history, transfer legs, Calendar event verifier and fulfillment matcher exist; #270 structured Flutter API error preservation and #271 exchange-and-return fulfillment coverage are merged. | Complete lifecycle/concurrency matrix; exchange-back and multi-leg cases; real giver/receiver accounts; event deletion/ETag conflicts; recipient fulfillment; ensure Calendar sync is never mistaken for fulfillment. |
| Shift Pay and Workforce | Personal/Organization/Hybrid profiles, immutable snapshots, corrections and monthly statements exist. PR #279 merged Dart/PHP half-up rounding parity; #338 timezone/profile access serialization; #339 calculation/membership-revocation serialization; #340 monthly statement/employment-profile read and idempotency replay serialization. | Recipient-side per-shift/hour/day/task evidence; offline/all-mode acceptance; production DB concurrency; employer policy for breaks/overtime/holidays and partial-month salary; exhaustive tenant/role matrix. |
| Authentication and Organization | Laravel Google identity verification, membership and role guards, organization APIs exist; PR #325–#328 and #337–#340 cover multiple tenant and revocation boundaries including Shift Pay. | Public OAuth clients/origins/redirects/consent; ordinary non-owner account/device acceptance; linking/recovery/revocation/session lifecycle; nonce/replay; exhaustive route-by-route IDOR and membership-revocation race tests. |
| Google Calendar and Drive | Scoped OAuth gateways, stable event identity, sync coordination/retry, ETag-guarded mutations and deleted-event verification tests (#329/#330) exist. | Controlled live provider acceptance; incremental sync token and 410 recovery; ambiguous timeout and ETag conflict recovery; timezone acceptance; prove given/received/canceled/user overrides survive resync. |
| AI Assistant | Local deterministic/offline help and analyzer foundations exist. | Authenticated server-side provider runtime; roster endpoint; consent/context minimization; tenant authorization; prompt-injection defenses; privacy/retention; source-grounded citations and external retrieval; safe outage/quota handling. |
| Notifications | Web Push subscription, VAPID sender, transactional outbox and worker foundations exist. | Owner-provisioned VAPID secrets; scheduler/worker operation; real browser/device delivery; preferences/reminders/history; expired endpoint cleanup; native push/local notification acceptance. |
| Documentation Library | Authenticated API/UI, safe Markdown preview, immutable revisions, audit history, folder tree and scoped integrity-checked backup/restore exist (#257–#261). | Full CommonMark/GFM parity; offline drafts and three-way conflicts; staged restore preview; chunked large backups; scheduled external backup; retention/deletion policy; collaboration; full application disaster recovery. |
| Backend/API/Security | Laravel API, migrations, tenant authorization, CAS, idempotency, immutable snapshots and Request ID middleware exist. | Shared normalized error envelope across all endpoints; Request ID propagation across every Flutter client, queue and provider call; safe redaction/diagnostics; production DB concurrency; migration/rollback/restore and per-domain security acceptance. |
| UI/UX and Platforms | Flutter app and CI workflows exist; PR #274's retry policy is merged. | Full-width roster and semantic colors; responsive mobile/tablet/desktop; accessibility and Thai/English completeness; clean install/launch/auth/device journeys; signed release artifacts; genuine Xcode build and distribution acceptance. |
| Release/Operations | CI, Linux/Windows runners and backend foundations exist. | Owner-controlled HTTPS backend origin; production DB/secrets; migrations; backup/restore drill; scheduler/worker; monitoring/alerts; signed artifacts; Pages/backend deployment; HTTP health and deployed-SHA verification. |

## Immediate continuous execution queue

1. PR #342 is merged at `919a370c6242eeda6ac71bb83a610709a459b3c4`; all 13 exact-head checks and all 11 post-merge push workflows passed. GitHub Pages is published on that exact SHA in local-only mode. Continue original-workbook/source-provenance acceptance and finish PR #341's documentation reconciliation/checks before merging it.
2. Implement the shared normalized API error contract and complete Request ID propagation across Flutter clients, Laravel endpoints, queued work and provider boundaries. Preserve backward compatibility and add cross-layer tests.
3. Re-run the existing row-33, X-OPD duplicate/missing-date and 181-day multi-department regression coverage on the exact release head; run the original workbook acceptance when the actual source files are supplied. Do not invent missing dates or replace blank source columns.
4. Close transaction lifecycle/concurrency and Shift Pay PHP/Dart parity/evidence gaps with deterministic tests; keep employer-specific policy blocked until authoritative policy is supplied.
5. Complete Google provider recovery (syncToken/410, ETag, ambiguous outcomes, timezone and overrides) and real-account acceptance using controlled test accounts.
6. Complete public-user OAuth/account lifecycle, tenant/IDOR/race security, AI server runtime/privacy, and Web Push scheduler/device delivery.
7. Complete responsive/accessibility/localization and clean install/launch journeys for each claimed platform; separately verify iOS/macOS Xcode and signing.
8. Reconcile the full Markdown tree against source, tests, migrations, API contracts and accepted ADRs. Preserve historical snapshots; update live baselines only after evidence is re-fetched.
9. Complete operations only with owner-controlled configuration: HTTPS production endpoint, OAuth credentials, VAPID secrets, database, scheduler/worker, signing and deployment ownership.
10. After every code change, fetch exact-head checks; after every merge, fetch all post-merge runs for that exact merge SHA. Keep PASS, FAIL, PENDING, SKIPPED and UNKNOWN distinct.

## External acceptance dependencies

These items cannot be truthfully completed by repository code or CI alone:

- Original X-OPD, PORTABLE and Clinic source workbooks for parser acceptance.
- Employer-approved compensation policy for breaks, overtime, holidays and partial-month salary.
- OAuth client IDs, authorized origins/redirect URIs, consent publication and controlled Google test accounts.
- Production VAPID key material and permission to configure it.
- HTTPS backend origin, production database/secret custody, scheduler/worker and deployment ownership.
- Platform signing/provisioning credentials and real-device acceptance where distribution is claimed.

## Evidence and merge policy

- Current `main`, PR base/head, changed files, review threads and exact-head checks must be re-fetched before each merge.
- No direct push to `main`; use reviewed PRs.
- Do not merge Draft PRs or any PR with failing, pending, skipped, cancelled, missing or unknown required checks.
- A skipped production guard is a safe block, not a release pass.
- Exact-head PR checks do not replace post-merge checks. CI does not prove live provider acceptance, production deployment, or deployed SHA.
- Historical checkpoints below remain immutable records of what was known at their dates; they are not current status.
## Historical closed-but-unmerged PR disposition — audited at main `a6accebc5af256e73cb653817569b1bd57e493ad` (pre-PR #266)

GitHub reports **35 closed PRs without a merge commit** at this checkpoint. The 34 historical branches were compared with current main source, tests and later merged PRs; PR #265 was then closed as a duplicate whose full contents are included in PR #266. These are not pending merges; the entries below are superseded, integrated, or historical branches. Reuse current mainline code rather than merging stale stacked branches.

| Closed PR | Disposition | Current main evidence / superseding work |
|---:|---|---|
| #265 | Superseded/duplicate | Complete documentation reconciliation is included in PR #266 together with regenerated DISKPATH manifests; no work was dropped. |
| #241 | Superseded | Employment/compensation model and Shift Pay employment profile are present in main; later #242 integrated the workforce model and API. |
| #218 | Superseded | Seven-package roadmap is present in main through #219; retain one canonical roadmap. |
| #209 | Historical docs replaced | Old project completion package is not current; later #216, #253, #256 and #263 provide the current live status, E2E protocol, governance baseline and work index. No unique application source change in #209. |
| #205 | Integrated | Reviewer-selected orientation and date correction are present in `monthly_roster_section_parser.dart`, `grid_roster_review_page.dart` and their tests; #210 is the current-main follow-up. |
| #204 | Integrated | Reviewed Drive revision restore is present in `roster_history_restore_workflow.dart` and tests; #211 reconciled the implementation on main. |
| #200 | Integrated | Vertical date-axis parser and tests are present through #192; current implementation is `vertical_monthly_roster_section_parser.dart`. |
| #199 | Integrated | Explicit axis mapping is present in `roster_grid_axis_mapping.dart` and tests through #192. |
| #198 | Integrated | Grid import, source provenance, Schedule CAS and backend journal foundations are on main through #192; restart-recovery coverage was extended in #252. |
| #196 | Integrated | Conditional Google Calendar updates/deletes use ETags and `If-Match` in `google_calendar_sync_gateway.dart`; `google_calendar_sync_gateway_test.dart` covers stale ETags and conditional mutations. Later sync integration superseded the old branch. |
| #191 | Integrated | Web Push subscription, VAPID sender, outbox, worker and tests are on main through #212 and subsequent notification integration. |
| #185 | Integrated | Backend Calendar Sync reconciliation is represented in the current transaction/sync services and tests; later reconciliation work superseded the branch. |
| #184 | Integrated | Immutable Shift Pay calculation snapshots and profile API are on main through #186; #242 extends employment, assignment and statement lifecycle. |
| #180 | Superseded | Domain documentation tree and navigation are on main through #188 and later #256; do not restore the old bulk documentation branch. |
| #178 | Historical docs replaced | Status and traceability edits were superseded by #188 and the newer #256 governance baseline. |
| #175 | Superseded | Independent iOS Xcode workflow is on main through #179 and later workflow maintenance. |
| #174 | Superseded | Independent macOS Xcode workflow is on main through #179 and later workflow maintenance. |
| #172 | Historical docs replaced | Old implementation-status/traceability snapshot is superseded by #188, #216 and #256; historical SHA evidence remains historical. |
| #170 | Integrated | Organization membership audit gateway, panel and tests are on main through #171. |
| #163 | Integrated | Responsive yearly schedule overview and widget tests are on main through #165. |
| #150 | Historical docs replaced | Repository inventory/status material was superseded by #166 and the current #256 governance inventory. |
| #146 | Superseded | Current `.github/workflows/laravel.yml` configures the Laravel test environment and SQLite; verify current workflow, not the stale CI branch. |
| #143 | Integrated | `.github/dependabot.yml` and `test/dependabot_config_test.dart` are present on main. |
| #142 | Superseded | Current `.github/workflows/laravel.yml` and backend README contain the maintained Laravel CI setup. |
| #141 | Integrated | November/December roster selection regression is present in `test/app_controller_november_december_roster_e2e_test.dart`. |
| #140 | Integrated | Strict Google ID-token audience validation and unit tests are present in the current backend verifier. |
| #36 | Superseded | GitHub Pages deployment is maintained by current `.github/workflows/web.yml`, including exact deployment metadata. |
| #35 | Integrated/refactored | Owner-scoped saved-sheet identity and selection are present in `SavedSheet`, Google API client and current tests; the old picker branch is not needed. |
| #33 | Superseded | GitHub Pages deployment is maintained by current `.github/workflows/web.yml`. |
| #30 | Replaced by current repair | The old count-only manifest branch is superseded by PR #266, which regenerates both canonical manifests from the repository generator and validates every entry. |
| #28 | Integrated/refactored | Selected-period filtering is implemented in current roster settings/controller logic and November/December E2E tests; the old standalone range model is no longer present. |
| #24 | Integrated | Edition-aware first-run selection and setup are present in `app_shell.dart`, `AppEdition` and first-login setup UI. |
| #23 | Duplicate/superseded | Duplicate first-run setup branch; current edition-aware flow is maintained on main. |
| #19 | Empty historical PR | No changed files were returned for the closed PR; no implementation is available to recover. |
| #2 | Integrated/refactored | Google API requests and response streams have bounded 30-second timeouts in `google_api_client.dart`, covered by timeout tests. |

**Disposition rule:** do not merge any of these closed branches directly. If a current requirement is still unmet, create a focused PR from current main with a regression test and evidence; preserve the historical PR as audit context.

---
## Release and governance gates

- Do not merge when an applicable check is pending, failed, skipped, missing or unknown.
- Branch protection is currently reported disabled by the GitHub branch API; manual exact-head review and check verification remain mandatory.
- macOS/iOS Xcode workflows are separate platform evidence unless a current branch ruleset proves otherwise; queued is not PASS.
- Do not push directly to main; use focused PRs and preserve existing user data, APIs, schemas, business rules and tests.
- A successful PR merge is not proof of post-merge CI, production deployment or a working user installation.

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

## Immediate execution queue

1. Complete the queued iOS check on PR #260 exact head. Verify all jobs, reviews and threads; rebase/reconcile #260 with current main and rerun CI before considering merge.
2. After #260 merges, rebase stacked PR #261 onto the new main SHA, retarget it to main, rerun exact-head CI including iOS and macOS, then merge only when every applicable check succeeds.
3. Rebase PRs #252 and #254 onto the resulting main SHA; rerun all exact-head workflows. Resolve any real failures and do not treat cancelled/queued checks as successful.
4. Refresh this live index after every merge and keep dated historical checkpoints clearly subordinate to this live section.
5. Continue remaining product workstreams in dependency order: roster parser/real-workbook acceptance; shift-pay policy and production concurrency; public OAuth/non-owner acceptance; Calendar/Drive live provider acceptance; AI server runtime/security; notification delivery; operational deployment and release acceptance.

## Release and governance gates

- Exact-head CI must be re-fetched after every commit; historical green results never apply to a moved SHA.
- A successful build or a successful workflow containing a skipped deployment/artifact step is not a production release.
- Current main baseline for this live index: `d515c166d6f024c16c0255821bb009dd3a6a3ab0`. Post-merge workflow results for this SHA were not independently retrieved in this audit; do not infer post-merge PASS from PR workflow results.
- Do not merge when a required check is pending, failed, skipped, missing, or unknown.
- Branch protection status is UNKNOWN to this connector because the branch-protection API returned HTTP 403; obtain an authorized admin-level read before making a current claim.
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

### Execution checkpoint — 2026-12-11: exact-head recovery and OCR acceptance boundary

- Re-fetched PR #359 metadata and compared `completion/full-e2e-2026` with `main`: integration is 506 commits ahead / 0 behind; base/main SHA remains `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`. Current PR head is `650a46f55e87accb71c926407e0afcb0a25f0e78`; PR #359 remains Draft/Open, mergeable, and unmerged. No review submissions or inline review threads were returned.
- All 14 workflow runs returned for exact head `650a46f55e87accb71c926407e0afcb0a25f0e78` completed successfully: Cross-platform Runtime, Dependency Security, Dart Format Baseline Audit, Flutter Web, macOS/Xcode, Windows, Pull Request Gate, iOS, iOS Advisory Evidence, Xcode retry helper, Laravel Backend CI, Linux, Auto Detect CI and Android. No pending, failed or cancelled run was returned for this SHA. This is CI evidence only.
- The prior exact-head failure sequence was investigated from job logs: Carbon 3.15.1 advisories and `league/commonmark` advisory findings were addressed in later lockfile updates; the template-dialog disposed-controller lifecycle regression was fixed with route-completion ownership and cancel/reopen/approve widget coverage; the PREPARED journal path was removed from the COMMITTED-only DB transaction after MySQL exposed `SAVEPOINT trans2 does not exist`. The final fix is `650a46f55e87accb71c926407e0afcb0a25f0e78`, and its MySQL plus full workflow results are green.
- Source audit confirms reviewer-drawn date/person/shift rectangles over the exact OCR crop are implemented, normalized, bound to selected observations, validated in canonical conversion, and persisted in redacted provenance/journal. A dedicated `roster_image_cell_bounds_editor_test.dart` exercises drawing normalized rectangles and clearing them. This closes the earlier gap where the PR summary still described only geometry candidates; it does not close multi-page/PDF or real-source acceptance.
- Text edits currently invalidate provider geometry rather than reusing stale coordinates. The import UI warns that fresh OCR is required; automatic geometry recomputation is not implemented and must not be inferred from edited text.
- Historical checkpoint (2026-12-11): Library search returned Markdown exports/text extracts rather than original XLSX/XLS/CSV files. This availability statement is superseded by the 2026-12-12 recovery below; the remaining blocker is actual application-pipeline acceptance, not source-file availability.
- No live Google OAuth/provider write/read-back, deployed Laravel public SHA/health, real notification device display, or signed clean-device installation is claimed. Mock-provider tests and CI build/deployment jobs do not satisfy those runtime gates.
- Next dependency-ordered implementation: add page-scoped multi-page image/PDF OCR review and provenance without merging page coordinates or observations across pages; add regression coverage for repeated headers, page breaks, per-page crop transforms, section isolation and stale mapping invalidation. In parallel, run the available redacted workbook through the actual Excel-to-grid pipeline and obtain permissioned/de-identified original image/PDF fixtures for real-image acceptance. Do not merge until all exact-final-head and project acceptance gates pass.

### Real-source workbook audit — 2026-12-11

- User-provided original workbook: `ตารางเวร จนท.xlsx`; SHA-256 `56e2d5f178114defc413cfa2072067d459d22805c87b715c78e38c59d6a8cffb`. Original file remains private and is not committed to the repository because it contains staff-identifying roster data and the repository explicitly ignores local `.xlsx` exports.
- Workbook structure inspected directly with an XLSX reader: 8 worksheets; 7 populated and one empty (`ชีต482`); populated worksheets cover June 2569 through January 2570; worksheet dimensions range from 68x33 to 82x33, with one 71x56 sheet whose far-right extent is caused by a merged range through BD rather than additional date columns. Multiple merged headings and multi-section monthly grids are present.
- Date headers are not at a fixed row and the adjacent A-column labels are not reliable: numeric date rows occur at different positions, some day-of-week rows are labelled `วันที่`, and some numeric date rows are labelled `เวร`. Detection must follow numeric date evidence plus the nearest section heading, not a fixed row or label template.
- Confirmed source anomaly: in worksheet `16 ธค 69 - 15 มค 70`, the US clinic date header at Excel row 58 has a blank I58 between 22 and 24 while I59:I61 contain assignments. The missing day is 23. Those cells must remain unassigned and the section must be blocked for reviewer resolution; they must never shift to 24 or another neighboring date.
- Confirmed source-period conflict: the same December–January worksheet contains a US section heading that declares 16 July–15 August 2569. This is disjoint from the worksheet period. The section heading remains the source evidence; it must not be silently overwritten by the worksheet title, but when the section also has date-grid anomalies, the conflict is surfaced as a reviewer warning while retaining the section's explicit period. A disjoint title alone does not warn or block, because explicit section periods can legitimately differ from tab titles. The missing day and assignments under I58 remain the blocking issue in this source.
- An empty worksheet must be retained as a zero-block sheet summary, not treated as a workbook failure or populated with inferred data.
- A redacted local derivative was generated and structurally compared with the original: sheet names/order, dimensions, merged ranges, non-empty cell counts, and formula counts are unchanged; all staff-name strings were replaced with stable STAFF pseudonyms. The derivative is for safe review only and is not yet a CI fixture or proof that the application parser accepts the original workbook.
- Acceptance remains pending until the source-derived regression tests pass on exact HEAD and the original workbook is imported through the app's actual Excel-to-grid pipeline with reviewer-visible diagnostics and source-cell provenance.


- Follow-up to the first regression run: a disjoint section/worksheet period is not a blocking anomaly and is not warned on its own, because valid multi-section workbooks can intentionally contain month sections that differ from the tab title. When the same section has date-grid anomalies, surface the period conflict as additional context. Existing November/December E2E fixtures prove the section period must remain authoritative; missing or unmapped date columns still block canonical conversion.


### Execution checkpoint — 2026-12-11: RI-02, RI-05, RI-06 and RI-08 implementation slices

- Branch head at checkpoint: `f11998faffe76b3f00d35c13d089459f60a3e1ec` on `completion/full-e2e-2026`; PR #359 remains Draft/Open and unmerged. Base `main` remains `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`.
- RI-02 PARTIAL: formula text/cached values, raw OOXML cell type, `date1904`, defined names and unsupported-part warnings added. Missing cached formulas are not roster values. Metadata extraction is capped at 2 MiB/entry, 16 MiB total, 512 metadata XML entries and 2048 archive entries. Remaining style-aware formula dates, non-empty drawing/media object interpretation and original workbook app-pipeline acceptance remain OPEN. Cell-note/threaded-comment metadata is reduced to source coordinates/counts without comment text or author IDs, and empty drawing containers do not trigger unsupported-drawing warnings.
- RI-05 PARTIAL: page-scoped PDF rasterizer and UI intake added; per-page OCR/text correction; changed text invalidates stale OCR geometry; page image is retained in memory for section-level semantic bounds review; page index/fingerprint are retained in section/assignment/OCR provenance and JSON. Cross-page OCR mapping is rejected. Remaining PDF text-layer/hybrid extraction, rotation/crop transforms, repeated-header continuation and full PDF canonical journal recovery remain OPEN.
- RI-06 PARTIAL: added `RosterRevisionDiffService` and workflow entry point to classify unchanged/added/removed/changed/ambiguous source assignments. Stable keys exclude the changed content fingerprint; missing/duplicate source identity is ambiguous. No prior decision is automatically applied. Durable lineage, UI integration, context migration, tombstones/overrides and multi-channel E2E remain OPEN.
- RI-07: existing source-first personal catalog remains device-local, per-user isolated, exact-semantic suggestion-only and explicit-promotion-only. Clinic/unit/department/organization shared catalog authorization and Laravel persistence, catalog backup/restore and historical replay remain OPEN.
- RI-03/RI-04: existing strict section-context isolation and reviewer-confirmed OCR evidence remain in place. PDF review now scopes observation selection and page image by section. Mixed-orientation subset/group/merge UX, broad context-collision tests, accessibility and real-source reviewer acceptance remain OPEN.
- RI-08 PARTIAL: PDF and OOXML resource budgets added; broader ZIP/OCR/URL/SSRF/tenant isolation/crash-recovery/performance adversarial corpus remains OPEN.
- Exact-head workflows for `f11998faffe76b3f00d35c13d089459f60a3e1ec` are running; Auto Detect, Web, platform builds, runtime, Laravel, security, format audit and PR gate have not yet all reached terminal success. No pass is claimed at this checkpoint.
- CI failure propagation applied: previous exact head `69d2a1a216f3158de26aa40ed43099cd7555bda3` failed on missing imports and nullable field-formal promotion in PDF page-scope code; root causes were fixed in `bbc99b6`, `c37b67e`, `5d6d9ce`, `d45d704`. Previous exact head `a642b78ad0d48a2bcc1b3ada7a8a7fbb22a4dab6` had a Dart fixture parse error from unescaped `$B$2`; fixed in `0be9d7e`. Those historical runs do not validate current head.
- Next: inspect current exact-head CI failures as they arrive, fix coupled code/tests immediately, then continue RI-02 style/date fidelity and original workbook E2E; integrate revision diff into re-import review; complete shared catalog backend governance; continue RI-08 adversarial and recovery coverage. Do not merge until all RI-01–RI-08 and project acceptance gates pass.


### Execution checkpoint — 2026-12-11: OCR semantic evidence boundary (supersedes the earlier 2026-12-11 OCR status above)

- Revalidated PR #359 exact head `8fe011b11c7a113688ee8f10e6b52ba7d5579306`: all 14/14 pull-request workflows completed successfully. This is CI evidence only; no product acceptance or external provider acceptance is inferred.
- Audited the actual source path across `cropped_image_roster_import_page.dart`, `pdf_roster_import_page.dart`, `grid_roster_import_workflow.dart`, `image_roster_grid_parser.dart`, `roster_ocr_result.dart`, `roster_ocr_layout_candidate.dart`, `grid_roster_review_page.dart`, `grid_roster_canonical_converter.dart` and `grid_roster_import_provenance.dart`.
- Confirmed: provider geometry is retained as independent word/line observations; layout rows/alignment bands remain heuristic evidence only; the reviewer can select observation IDs and draw date/person/shift rectangles over the cropped image; canonical conversion checks fingerprint, coordinate space, section ownership, observation containment, reviewer/time attestation and crop transform; journal/provenance preserve only redacted text plus source IDs/geometry.
- **Open correctness gap:** roster values (date, worker label and shift label) are parsed from the editable OCR text string by `ImageRosterGridParser`. The reviewer-selected observation IDs and semantic rectangles are separately attached as evidence. Canonical conversion does not yet reconcile selected observation text with the assignment's parsed date, worker label and shift label. Therefore, the evidence is explicitly selected and geometrically bounded, but semantic equality between the source observation and canonical assignment is not proven. Keep OCR-to-canonical acceptance open.
- **PDF finding/correction:** page raster images were already retained by the import caller and passed to Grid Review keyed by zero-based page index; each section selects its own page image and page-scoped observation set. The actual defect was that the UI commit gate and canonical converter required drawn semantic bounds only when image `imageProvenance` existed, so PDF assignments could pass without the three drawn date/person/shift rectangles. Fixed on the integration branch: the UI and converter now require all three bounds for page-indexed OCR assignments; provenance validates that PDF assignment geometry exactly matches the reviewer-drawn shift rectangle in that page's coordinate space, without applying image-crop transforms. Added a positive/negative PDF converter regression test. Exact-final-head CI is still required.
- Next dependency-aware slice: define a source-bound reviewer confirmation record for each assignment's date/person/shift values; validate the record against the parsed assignment, selected observations, source fingerprint, coordinate space and section/page; preserve privacy-minimized IDs and geometry in provenance/journal; add mismatch, cross-assignment reuse, stale-source, multi-page PDF, and recovery tests. No proximity-based inference or automatic assignment is permitted.
- PR #359 remains Draft/Open and unmerged; production `main` remains `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`. Original X-OPD/PORTABLE/US Clinic workbook acceptance, live Google Calendar write/read-back, deployed Laravel verification, real device notification and signed-device release remain separate acceptance gates.


### Execution checkpoint — 2026-12-11: PDF OCR semantic bounds enforcement

- Corrected the earlier PDF audit wording: page-scoped PDF raster preview and per-page section review already exist in the current source; the missing control was mandatory semantic bounds at commit/conversion/provenance boundaries.
- Commits on `completion/full-e2e-2026`: UI gate `282f814e2831eda7dae490e8310638e10cb0b0e7`; converter and PDF provenance validation `7415fa2c1b1a16b5aafc835406426ed6b66fcdb0`, `db1779e936d0fd76d07c8c4ad1cc42cf193b624e`, `8cdcdddc78105335236c09c9f2f5a815917f6ba6`; PDF positive/negative regression test `74f9f7f947b54dca1e2d1918c431d80b9db5cea6`.
- The gate now requires date, employee and shift rectangles for every included page-indexed OCR assignment; the canonical converter checks all selected observations are contained; durable provenance allows PDF page geometry only for `pdfTextGeometry` and verifies the stored assignment bounds equal the confirmed shift-cell rectangle. Image crop transforms remain unchanged.
- Remaining OCR correctness gap is semantic value equality: selected date/person/shift observations are not yet compared against the parsed assignment's date, worker label and source shift label. This remains the next RCI dependency. The current code changes are not accepted until exact-head CI and regression tests pass.


### Execution checkpoint — 2026-12-11: Xcode queue cancellation race and PDF journal read-back

- Exact head `9a50d5effd3ed54d880ef681ec3c2b09729a474a`: Flutter quality passed 1,273 tests, including the new PDF semantic-cell converter test; Build Web, Linux, Android, Windows, Laravel Backend CI, Dependency Security, Dart Format Baseline Audit and Cross-platform Runtime all completed successfully. iOS and macOS were cancelled before jobs were created; these are unresolved checks, not build failures and not passes.
- Root cause verified in the Xcode cleanup logs: a delayed `pull_request` helper event for the prior head `8cdcdddc...` used its event SHA `PR_HEAD_SHA` to classify newer `9a50d5ef...` iOS/macOS runs as obsolete and cancelled them. The workflow-run retry could not recover them because cancellation happened before any job existed.
- Fix: `.github/workflows/retry-unstarted-xcode.yml` now reads the current PR state/head SHA live from GitHub, logs event-vs-live SHA, and re-reads the PR head immediately before each cancellation. A run matching the live PR head is explicitly kept. The retry path continues to use live PR state and only retries cancelled jobs with zero executed steps.
- PDF acceptance hardening now also includes provenance JSON encode/decode read-back assertions for page index, `pdfTextGeometry`, shift-cell bounds and redacted source observations. The source row fixture is aligned to its shift row label.
- New exact-head CI must run after this workflow/test commit. PR #359 remains Draft/Open; no merge or external production acceptance is claimed.

### Execution checkpoint — 2026-12-12: source workbook recovered; US Clinic source anomaly regression

- The original user workbook `ตารางเวร จนท.xlsx` and a redacted derivative `ตารางเวร_จนท_redacted_test_fixture.xlsx` are available in the Library. The original remains private and must not be committed because it contains staff-identifying roster data. The derivative matches the original's worksheet names/order, dimensions, merged ranges, non-empty cell counts, formula counts and target source coordinates; staff-name strings are replaced with stable `STAFF_*` pseudonyms.
- Direct XLSX inspection confirms 8 worksheets (7 populated, 1 empty), dimensions from 68x33 to 82x33, 16–26 merged ranges on populated sheets, no formulas, and a single missing date header with values beneath it: `I58` is blank while `I59:I61` contain assignments on worksheet `16 ธค 69 - 15 มค 70`. The US Clinic section at `B56` explicitly declares 16 July–15 August 2569, disjoint from the worksheet period. Missing day 23 remains unassigned; do not shift these assignments to day 24.
- The original XLSX contains eight empty drawing XML containers and a legacy/threaded comment at A1. Metadata handling ignores empty drawing containers and retains comment locations/counts only; it must not use comment text or author identity as roster data. Non-empty drawing/media interpretation remains open.
- Thai period tokenization now filters date candidates to recognized month names. This prevents the clinic sequence number `4` followed by `ประจำเดือน` from being mistaken for a date and prevents the month-range hyphen from creating a false second date range. Added direct parser and US Clinic section regression coverage.
- First exact-head run `52bd1a967e335ec3237d292f2ca175bc14506481` reported 1,275 tests passed / 1 failed. The failure was in the new test fixture: the leading `U.S.` cell made the generated data-column index one position too large. Corrected the fixture to align H/I/J with the original workbook in commit `89b909eca1dddb2b43ec6df89e48dbe6bd8c3fae`.
- Exact-head status on `89b909eca1dddb2b43ec6df89e48dbe6bd8c3fae`: Static Analysis passed; Dart Format Baseline Audit and Dependency Security passed; Laravel PHP 8.4, Linux release and Flutter Web builds passed. Unit tests, Windows, Android, iOS/macOS, cross-platform runtime and Pull Request Gate are still running. Re-fetch all workflows after this checkpoint; no final pass is claimed.
- Acceptance remains PARTIAL until the exact-head suite passes and the redacted derivative is exercised through ExcelReaderService → Grid workbook scanner → reviewer diagnostics → canonical conversion → durable journal read-back. The original workbook is not uploaded to the repository. Live Google Calendar write/read-back, deployed Laravel runtime, real notification device delivery and signed clean-device installation remain separate unverified gates.


## Live execution checkpoint — 2026-12-13 (verified against GitHub)

### Repository and release state
- Repository: `phakphum12345/phakphum-calendar`; production branch: `main`.
- Current `main` SHA: `93065d42189bec569b3c5b390b002872d62a380a`.
- PR #359 merged at `7df0a7c764026fb6e5afbe7ac7f46e5d5f1bcb96` (2026-12-13); PR #367 merged at the current `main` SHA above (2026-12-13).
- Only open PR at this checkpoint: #366, Draft, head `32cac11dd2813d1c3ccd069aaa90ed33301a26cf`, base current main. Exact-head CI: 14/14 workflows PASS; no review submissions were returned.
- Open non-PR issue: #358 (master execution tracker). No other open PRs or non-PR issues were returned by the current GitHub inventory.
- Post-merge main workflows on `93065d...`: 11/11 completed successfully. GitHub Pages verified its deployed commit, but the published mode was explicitly `local-only`.

### PR #367 — source-derived workbook regression
- Merged successfully; exact PR-head CI completed 18/18 workflows successfully.
- The de-identified regression fixture exercises two source worksheets through XLSX decoding and Grid workbook scanning. It preserves source coordinates and checks PORTABLE's valid 16–30 then 1–15 date sequence, X-OPD's November period, and the US Clinic heading/date-range mismatch and missing-day assignment evidence.
- This is not full original-workbook acceptance: the fixture is a two-sheet, rebuilt workbook and omits five populated source sheets, the empty sheet, original styling/comments/drawing relationships and other OOXML details. Keep full 8-sheet native-source fidelity open.

### PR #366 — Shift Pay backend configuration and frontend wiring
- Adds the dedicated `SHIFT_PAY_API_BASE_URL` origin and routes seven Shift Pay Settings feature areas through the existing Laravel API client, while leaving Schedule persistence on local SharedPreferences unless `ORGANIZATION_API_BASE_URL` is separately configured.
- Exact-head CI on `32cac11...`: 14/14 workflows completed successfully, including Flutter analysis/tests, platform builds, Laravel SQLite/MySQL, dependency security, formatting and PR Gate.
- The live backend verification step emitted a warning that no backend origin was configured through GitHub Actions Variables or Secrets. Live `/api/v1/health`, `/api/v1/ready`, protected-route authentication and CORS are therefore UNKNOWN/SKIPPED, not PASS. PR #366 remains Draft and unmerged until a real HTTPS origin is configured and the exact-head live gate passes.
- Latest Pages publication is local-only. Do not claim the compensation cards are connected until a deployed build includes the verified origin and authenticated read/write/read-back flows are exercised.
- Do not set `ORGANIZATION_API_BASE_URL` merely to activate Shift Pay: it switches the Schedule repository and may hide existing local schedules. The Schedule export, conflict-aware migration, remote read-back, backup and restore gate remains a separate prerequisite.

### Next dependency order
1. Resolve the real Laravel HTTPS origin and configure `SHIFT_PAY_API_BASE_URL`; rerun exact-head live readiness/auth/CORS verification, then review and merge #366 only when no required evidence is skipped or unknown.
2. Continue Roster Import RI-01b: source-faithful arbitrary mixed-region grouping/merging and native XLSX metadata review, preserving all sheet/row/column/cell provenance without fixed templates.
3. Close OCR semantic equality between reviewer-selected source observations and canonical date/person/shift values; retain page-scoped PDF and crop-coordinate provenance and recovery tests.
4. Implement and test safe local Schedule export/migration/recovery before enabling shared Schedule backend mode.
5. Keep live Google Calendar provider write/read-back, non-owner OAuth, notification device delivery, responsive/accessibility/performance, production Laravel operations and signed clean-device release as distinct external acceptance gates.

### Evidence rules
- CI PASS is tied to the exact immutable SHA; older results never validate a newer head.
- A skipped live-backend step is not a live integration PASS, even when the parent workflow is green.
- A successful Pages deployment does not imply shared-backend mode; record the exact published mode and deployed SHA.
- Generated/de-identified fixtures do not replace the original workbook or prove all source OOXML fidelity.
- No local canonical Schedule data, production secrets or backend deployment configuration were changed in this checkpoint.


### PR #415 follow-up observation — 2026-12-19 12:20 ICT

- PR #415 advanced after the earlier checkpoint. Current head is `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`; base remains `cf1dd180a72fa15e58616f2ff7f1a8a1b9afc664`; PR remains open and mergeable.
- The earlier exact head `dd8cc885...` had a Linux PDFium integration failure at `integration_test/pdf_roster_text_layer_integration_test.dart:53`: the test used `firstWhere` and threw `Bad state: No element` because the generated PDF yielded no fragments. The Android failure on that earlier head was Maven Central HTTP 429 while resolving Kotlin/Gradle dependencies.
- The current `c41a01f...` source test has replaced the brittle `firstWhere` lookup with topmost/bottommost reductions, but this is not yet validated by a completed current-head workflow. Current-head workflow records returned `action_required`; treat them as unresolved, not running or passing. Re-evaluate activation and rerun the exact current head before merge.
- No review submissions or inline threads were present at the latest inspection. Review state remains unapproved/unverified.


### Workstream issue register — 2026-12-19

- #358 is the master E2E tracker.
- #417 RI-02 Native source fidelity; #418 RI-03 Context semantics; #419 RI-04 Review UX; #420 RI-05/06 PDF/OCR/revision; #421 RI-07/CFG template governance; #422 SCH Schedule; #423 CAL Google Calendar; #424 TXN/PAY; #425 API/SEC/ORG; #426 NOTIF/AI/UX; #427 OPS/REL.
- PR #416 carries the RI-02/03/04 acceptance specifications, one-pass protocol and documentation reconciliation. PR #415 remains the active RI-05/06 implementation PR. Neither PR is marked merged in this checkpoint.

### RI-02 source audit — main SHA cf1dd180a72fa15e58616f2ff7f1a8a1b9afc664

- Existing OOXML reader already records sheet visibility, hidden rows/columns, formula cache metadata, cell type, workbook date system, defined names, drawing-anchor summaries and privacy-preserving comment/note locations. Do not reimplement these features without checking the current tests.
- Excel reader uses the `excel` package's `spannedItems` to expand merged cells into per-cell merged/anchor flags; a first-class immutable source merge-range inventory is not exposed in `WorksheetInfo`/workbook metadata. Validate whether downstream provenance retains exact range endpoints before claiming merge-range fidelity.
- Formula metadata currently retains formula text and a parsed cached value; ordinary cells are normalized through the package model. Full raw OOXML value/style/number-format preservation for all cell types is not established by these two files alone.
- Drawing anchors are summarized as geometry/object kinds; drawing payloads and media bytes are not surfaced as a durable source artifact in this model. This is inventory evidence, not image-based shift inference.
- Metadata extraction limits are applied after `ZipDecoder().decodeBytes(bytes)` has decoded the archive. A decompression/resource-boundary audit is required; do not claim ZIP-bomb protection from the post-decode metadata byte limits alone.
- These are audit gaps requiring focused regression/source-derived fixtures; they are not yet confirmed production vulnerabilities or proof that other layers do not preserve the data.


### Latest execution snapshot — 2026-12-19 12:40 ICT

- PR #415: head `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`; all listed workflow runs conclude `action_required` and have no jobs. No workflow result is a PASS. Available GitHub connector actions cannot approve these runs; inspect repository Actions UI for the required approval/activation.
- PR #416: head `084f3beb822f789c1850f8ab3987f707a172cac7`; Dependency Security and Retry unstarted Xcode jobs passed; Auto Detect CI and Cross-platform Runtime are queued. No review submission is present.
- PR #428: head `62f41a02dca4c90cc47ea146886592dd3b3674e5`; exact-head workflows are queued/pending. A pre-CI test review caught and corrected a `.single` assertion after the fixture was expanded to two merged ranges; the final head includes the corrected `.first` assertions. No test pass is claimed until exact-head CI completes.
- All three PRs remain open and unmerged; review submissions have not yet been recorded.


### E2E execution checkpoint — 2026-12-19 (PR queue reconciliation)

This checkpoint supersedes the earlier 12:40 ICT snapshot for current PR heads. Historical SHA/status entries above are retained as history and must not be used as evidence for current heads.

| PR | Workstream | Current head | Base | Latest observed state | Merge |
|---|---|---|---|---|---|
| #415 | RI-05/06 PDF + OCR | `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22` | `main` | `action_required`, no jobs | No |
| #416 | E2E specs/protocol/docs | `0bdeda236dad73ba350a5be740b8a544d7ea67fd` | `main` | CI successes were observed; no review submission | No |
| #428 | RI-02 merged-range source model | `0c66fbbac44f0afdacf80f1be065b10e229f4cbc` | `main` | Exact-head CI matrix previously returned success; no review submission | No |
| #430 | RI-04 responsive/accessibility UI | `9269d920449d6cce6179710a89110d54b03a890c` | `main` | Exact-head jobs queued/pending at latest inspection | No |
| #431 | RI-02 merged-range evidence through Review | `f71f9ba0ba1407379004aa0aa79e1e57b1b4490d` | #428 branch | Propagates `sheetSummaries` through every reconstructed Review report; adds orientation-reparse regression. Exact-head CI queued/pending; previous review was COMMENTED on an older SHA | No |
| #433 | API/SEC/ORG department boundaries | `97c2fe2f6d7858230cb814b6c8c7de93cd381f3e` | `main` | Laravel and platform workflows queued; one-time Composer dependency-refresh job queued | No |
| #434 | Organization department admin UI | `84aa24f10b36baa8126c9bb2d71c5d7bec56e0e1` | #433 branch | Dialog controller lifecycle and lazy-list widget-test fixes pushed; exact-head workflows queued/pending | No |
| #435 | RI-03 organization department identity bridge | `dd88349aea12cb969d81177d0e47b3fec341a791` | #434 branch (base SHA is older than #434's latest head; reconcile before merge) | Analyzer test assertion corrected; Android/Windows/Gate in progress at latest inspection; old-head review COMMENTED | No |
| #436 | RI-03 department-aware Section UI | `f32c1db728b27ae6923d4f559ddbb9c55b97e30d` | #435 branch | New PR; exact-head workflows queued; no review submission yet | No |

- PR #429 and #432 were closed as superseded, not merged. #435 supersedes #429's local-only model with an organization UUID namespace; #436 supersedes #432's local-only UI by wiring the correct local/organization ID namespace into the normal Section context.
- #431 addresses the old Codex review finding that merged-range worksheet summaries disappeared after date-axis/orientation reparse. The current regression verifies the merged range remains visible after reparse. A new independent review is requested on the current head.
- #435's old review finding that the standard Grid page did not populate department scope is addressed by the stacked #436 UI branch. Do not claim the combined behavior is validated until #436 exact-head CI/review completes.
- #433 Composer security findings are being resolved with Composer's dependency solver in CI; no `composer.lock` versions or hashes are edited manually. The refresh job has not yet completed.
- No PR in this checkpoint has merged. No production deployment, live Calendar write/read-back, real notification delivery, signed release or live Laravel acceptance is inferred from PR CI.

## Verified execution checkpoint — 2026-12-19 19:53 ICT

- Verified production `main` remains `7a44a9dd832d7e4df31335c5828e47e23bccb3b6` (PR #439 merge). PR #437 merged at `523d607eb722c460b304e100073bdea638078656`; PR #439 merged at the current `main` SHA.
- PR #415 remains open at `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`; its workflow state was previously `action_required` with no jobs. Do not call this a pass; workflow activation / owner approval remains a blocker.
- Organization department chain remains open and stacked: #440 `b96411dbea191795f00bacc28bb985399d937e74` → #441 `4419ef39da74402ecb246a126f269ab3313c5e50` → #442 `cb193dba53660cbacb3cde4a59ec690355505a93`. #440 and #441 had successful platform builds but Auto Detect CI / Dependency Security and Pull Request Gate remained queued or running; #442 had its validation matrix in progress. No reviews or inline review threads were recorded at this checkpoint.
- PR #444 (RI-02 drawing media provenance) was hardened: image relationship IDs must be unique across the entire DrawingML `.rels` part, including conflicts with non-image relationship types. A regression test covers an image and hyperlink reusing the same ID. Current exact head: `f2ef92f835bae1ee55dcf2693d338e9ee5d9f905`; fresh CI had started but was not complete.
- PR #445 (SCH workspace backup) was refactored: codec and immutable artifact / preview models now live in a Dart `part` file, preserving private library boundaries and the existing import API. Service file: 351 lines; part file: 381 lines. Current exact head: `af5594a6646692adf228c36d7d5eae959d6dce3f`; fresh exact-head CI was queued / pending, not a pass.
- PR #443 is the documentation reconciliation branch. Its prior snapshot is superseded by this checkpoint and must pass current-head documentation validation before merge.
- Main post-merge workflows on `7a44a9d...` had an original successful run set, including Auto Detect CI, Dependency Security, Cross-platform Runtime, Windows, Web deployment and Final Gate. Later duplicate Auto Detect / Runtime reruns were cancelled and a subsequent Dependency Security run was queued; record these outcomes separately and do not treat cancelled reruns as successful.
- Product acceptance remains separate from CI: live Google Calendar account write/read-back, ordinary non-owner OAuth, deployed Laravel/database, real push delivery, original-source import through the installed app, signed clean-device installation and deployed-SHA verification remain unverified until owner-controlled evidence is available.

## Follow-up repair checkpoint — 2026-12-19

- PR #442's prior head `cb193dba53660cbacb3cde4a59ec690355505a93` failed Windows tests at `grid_roster_review_page_test.dart:143`: the semantics label was wrapped at a 360px viewport with 2x text scaling. The heading matcher was corrected to accept responsive whitespace/newlines. Current head: `e5e004248df4af15ffabb0a1e4653521390fa88f`; a new 13-workflow matrix was pending/queued at the latest poll.
- PR #444 current head: `d17dd57fbb7b65b4984115a29c8723153bc08f72`. The DrawingML relationship resolver now fails closed if `..` traversal would escape the package root. Regression coverage includes an image target that traverses above root then re-enters `xl/media`, as well as duplicate relationship IDs across image and non-image types. Its new exact-head CI matrix was 13/13 queued or pending at the latest poll.
- PR #445 current head: `90b0ebb4078e52d1dbdd9d306a249510b0946de5`. Workspace backup models/codec are split from the service; restore preview/restore now verify the destination tombstone's exact `deletedFromRevision` before reporting `alreadyDeleted`. Added tests for a different existing tombstone and idempotent re-restore. Its new exact-head CI matrix was 13/13 queued or pending at the latest poll.
- PR #440 and #441 each had 10/13 workflows successful, with Dependency Security queued, Pull Request Gate in progress and Auto Detect CI queued; no failure was observed at that poll.
- PR #443 current docs head before this follow-up: `6e78cf1ac0490a87c916628087679001aa5acc2c`; its four documentation/security workflows were queued/pending. This appended update will trigger fresh validation on a new head.
- No merge is authorized from these observations: every current code PR has queued/pending exact-head checks; #442's prior failure is superseded but its new head has not completed; #415 remains blocked by `action_required`.

## Latest head delta — 2026-12-19

- PR #445 has advanced to `83444a1ae467c6c109bfc24d2cdf544d6ebe6531`. Its tombstone matching now also compares the collection revision with the revision read for the Schedule and the revision captured in the preview; a destination tombstone that changed after preview is reported as `revisionChanged`, not `alreadyDeleted`. Its fresh 13-workflow matrix is queued/pending.
- PR #444 remains at `d17dd57fbb7b65b4984115a29c8723153bc08f72`; its 13 exact-head workflow runs are queued/pending.
- PR #442 remains at `e5e004248df4af15ffabb0a1e4653521390fa88f`; its 13 exact-head workflow runs are queued/pending after the responsive semantics test repair.
- PR #443 itself is a docs-only branch and its own CI is re-triggered by this update. The tracker #358 and the individual RI-02 / SCH issues have been updated with the exact heads and remaining acceptance boundaries.

## Queue refresh — 2026-12-19

- PR #440 exact head `b96411dbea191795f00bacc28bb985399d937e74` now has 12/13 workflows successful. All build/platform checks, Cross-platform Runtime, Auto Detect CI and Pull Request Gate are successful; only Dependency Security remains queued.
- PR #441 exact head `4419ef39da74402ecb246a126f269ab3313c5e50` has 10/13 successful; Pull Request Gate is still in progress and Auto Detect CI / Dependency Security remain queued.
- PR #442 `e5e004248df4af15ffabb0a1e4653521390fa88f`, #444 `d17dd57fbb7b65b4984115a29c8723153bc08f72`, and #445 `83444a1ae467c6c109bfc24d2cdf544d6ebe6531` each have 13 exact-head workflows queued/pending and no completed checks at this poll.
- PR #443 docs head before this queue refresh: `629136fc65e5b97e09a3ad5fbcc56b29c8ba45c4`; its four exact-head workflows were queued/pending. This queue refresh triggers new documentation validation.
- PR #415 remains `action_required` with no executed jobs; owner approval/activation remains unresolved.

## Department chain reconciliation — 2026-12-19

- PR #440 merged after 13/13 exact-head workflows succeeded; merge commit and current `main`: `8ed377d73ccb8355251712b11db19dae1194b85b`.
- Original stacked PRs #441 and #442 were closed as superseded after retargeting revealed five duplicate #440 admin/API files in #441's diff due squash-merge ancestry.
- Clean replacement PR #446 (`feat(roster): bridge organization departments into responsive review`) is based directly on current main, exact head `5bf9edba5960e034b9006b8653beba6930167192`, and contains exactly ten intended files: eight identity bridge files plus two review UI files. It does not replay #440 admin/API files. Fresh CI: 12 workflows queued/pending at the first poll.
- PR #444 current head `d17dd57fbb7b65b4984115a29c8723153bc08f72`: Dart Format Baseline Audit passed; remaining 12 platform/runtime/security/gate workflows were running or queued after base refresh to `8ed377d...`.
- PR #445 current head `45fa3eef3c2df746cf4690280da1b63c74268b64`: added post-write tombstone collection read-back validation and a tampered-readback regression test; fresh 13-workflow matrix queued/pending.
- PR #443 documentation head in this checkpoint is `f9b01a079adbd2a850b1ef085842a4111bf082ae`; this update will create a fresh docs head and validation run.
- PR #415 remains action_required pending an owner-approved workflow start.

## Latest validation repair — 2026-12-19

- PR #445 exact head `104840d5ff8758e41937e2dc43621f2144fd4fb3`: Windows static analysis exposed constructor wiring, nullable promotion, explicit capability typing and missing test import issues after the artifact split. Fixed the restore item private constructor call, changed the preview constructor to accept the public `repository` parameter while retaining its private field, made tombstone promotion explicit, added the missing tombstone-writer import and explicit key-enumerator cast. Also verifies the newly-written tombstone by enumerating it and matching `isDeleted`, exact `deletedFromRevision` and the persisted revision. Added a tampered-read-back regression test and exact successful-read-back assertions. Fresh 13-workflow matrix queued/pending; not yet passed.
- PR #444 exact head `d17dd57fbb7b65b4984115a29c8723153bc08f72`: Dart Format Baseline Audit success; platform builds/tests and Gate still in progress/queued at last poll.
- PR #446 clean department identity + responsive review replacement: exact head `5bf9edba5960e034b9006b8653beba6930167192`, 10 intended changed files and 12 workflows queued/pending. Old #441/#442 closed as superseded.
- Current main `8ed377d73ccb8355251712b11db19dae1194b85b`; post-merge main workflows after #440 merge remain queued/pending.

## Latest workstream delta — 2026-12-19

- PR #446 clean department identity/review branch advanced to `10223d31bc59954dce0f0913f2dba25d85384e2c`. Its previous test file was 5,083 lines and contained duplicated/broken test sections; it has been rebuilt from the main baseline (2,466 lines) plus one 107-line responsive/accessibility test, now 2,575 lines. A fresh exact-head 13-workflow matrix is queued/pending.
- PR #447 CFG personal shift-template revision history and explicit CAS restore is at `4c33ccfd1da649a44b3c4b0fea7e191c20bfbc00`, based on current main. It displays immutable version/actor/timestamp and restores older payloads only with explicit confirmation by appending a new version; pending/conflict/stale remote state fail closed. Fresh 13-workflow matrix queued/pending.
- PR #444 has 7/13 checks successful, zero failures. Pull Request Gate, iOS Advisory and Cross-platform Runtime are active; iOS, Auto Detect CI and Dependency Security remain queued.
- PR #445 has a fresh exact-head 13-workflow matrix queued/pending after analyzer and tombstone read-back fixes.
- Issues #417–#427 have been source-reconciled with implementation evidence and explicit remaining acceptance gaps; owner-controlled production/OAuth/device evidence remains separate from code CI.

## Exact-head status reconciliation — 2026-12-19

- Production `main` remains `8ed377d73ccb8355251712b11db19dae1194b85b`. Its primary post-merge run set is successful for Android, Dart format, Linux, Windows, iOS, macOS, Web, Auto Detect CI, Final Gate and Cross-platform Runtime. Dependency Security runs remain queued; duplicate Auto Detect/Runtime reruns were cancelled and are not counted as failures or passes.
- #444 RI-02 is at `d17dd57fbb7b65b4984115a29c8723153bc08f72`: 11/13 workflows successful, zero failures; iOS build in progress, Dependency Security queued. No review submissions or unresolved review threads.
- #445 SCH is at `b58a95dc6dbcb51e79fe246fb141e5c3d43d6406`: constructor parameter mismatch from the prior Windows compile log was fixed (`expectedDestinationRevision`), preview repository uses its initializing formal. New exact-head matrix 13/13 queued/pending; no new pass claimed.
- #446 RI-03/RI-04 clean replacement is at `5300bc1987e45384003eefe49067eba4b977c9c2`, based on current main, with exactly 10 intended files. Account-bound Google Calendar client construction is preserved; only organization-member injection is added; review session retains merged-range summaries; the page has its merged-range evidence panel and carries `sheetSummaries` into all five rebuilt reports. Existing section calendar, timezone, employee/template selection and template alias matching were verified in the changed page. Responsive + department UUID widget tests are included. Fresh exact-head matrix 13/13 queued/pending.
- #447 CFG revision history/restore is at `cf0ef7081161b5692ae6e508a3bf2cf883f76e49`: Linux type-promotion failure was fixed by promoting a local repository variable before checking API readiness. Fresh exact-head matrix 13/13 queued/pending.
- #443's previous docs head `da51c19d6fb7117634e05dde8eb1e2e380d5f3cd` had four queued/pending docs/security checks; this append triggers a new docs head and validation.
- #415 PDF/OCR remains `action_required` on all 14 workflows; no job executed until the repository owner approves/activates the run.

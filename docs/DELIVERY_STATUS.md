# Delivery Status

## Current live checkpoint — 2026-12-20 08:30 ICT

- Verified production main HEAD: `712e970d17ff3e47ced018cc2aabb95522788f5b` (PR #455 merge).
- Open implementation PR heads: #450 `4f1fb42727571dc08e6174a082812846251e3267`; #456 `b0617a38f2b7117b3e087272599b2ac4cff9df4b`; #458 `1aae89b174197b7fee19ad934a57bad059878b46`. #450 fresh CI is queued; #456 format/security/Linux/Web passed while platform/runtime/gate checks are still active or queued; #458 format/Linux/Web passed while other checks are active or queued. None is approved to merge.
- Documentation reconciliation PR #462 is open; its current exact head before this status refresh was `27b4c51be269add1dd5269cc4eae681c4ea4d643`, with Dependency Security, Auto Detect CI and Cross-platform Runtime queued.
- Open issues: #358 master; #417–#427 workstreams; #448, #457, #459, #460 and #461. #461 tracks Documentation Library offline conflicts, staged restore, chunked/resumable backup and disaster recovery, separate from #460 local personal-workspace archive.
- Do not open placeholder PRs. Every issue must be decomposed into code/test/documentation slices with explicit dependency, acceptance and source evidence. Open each PR only after a concrete branch diff exists; run tests and exact-head CI; merge only after required checks and review are resolved.
- Product acceptance is not implied by code or CI: original-source imports through installed apps, authorized Google Calendar provider read/write, deployed Laravel/database/tenant checks, actual push delivery, signed clean-device install, deployed-SHA verification and owner-controlled restore drills remain separate acceptance gates.

> Earlier checkpoints below are historical snapshots.

## Current live checkpoint — 2026-12-20 (reconciled against exact GitHub heads)

- Verified production main HEAD: a8c251568290c183034c7c1a794517ac6d876818 (PR #453 merge).
- Merged and verified on main: #451 (d95f149432b60c7289b6899eca0f70ea645ad08d), #449 (b92ab5b560084744cbeb32390e77e4e3695e7d14), #452 (348a0eedee8c1d0bea708eaedea3abc866d9e15f) and #453 (a8c251568290c183034c7c1a794517ac6d876818).
- The first complete post-merge workflow set for exact main SHA a8c251568290c183034c7c1a794517ac6d876818 succeeded across Windows, Linux, Android, iOS, macOS, Web deployment, Format, Dependency Security, Auto Detect CI, Cross-platform Runtime and Final Gate. A later duplicate Runtime run was cancelled and duplicate Security/Auto Detect runs were re-queued; do not conflate those with the successful complete set.
- PR #450 exact head 41116829bfe9d6a383d4abbdd3d35a89f64b2c0b: current guest-import test fixture is now a supported Grid layout. Previous head ab2871a failed because the test's generic Date/Shift/Employee table produced no Grid assignment, so the Review page never opened. Fresh exact-head platform/runtime/format/security/gate checks are queued or pending; no merge.
- PR #456 exact head 43fbe5e06b36208c58dee42b5e5ddab05784f2ca: persists section context snapshots into provenance and journal, maintains legacy schema-one decoding, and rejects stale source/date/employee/template context. Added a regression rejecting an included context-isolated assignment without an explicit date. Fresh exact-head CI is queued/pending; no merge.
- PR #458 exact head edfff705406e232b5357222fcb4b90d10e86093e: page-scoped PDFium text extraction with OCR fallback, bounded input/pages/text/fragments and a Linux PDFium integration test. Platform, runtime, format, security, DISKPATH and gate workflows were queued at last poll; no merge or installed-app acceptance.
- PR #454 exact head 86d11172359a7b94c1219ee431bbefde4e292195: Windows/Linux/Web/Android/Security succeeded, but PR Gate remained in progress and Runtime/Auto Detect queued. No merge until all required checks pass.
- PR #455 docs refresh current reconciliation-branch head is updated in this checkpoint. No workflow runs had surfaced for the new docs SHA at the last poll; empty/unknown status is not PASS.
- PR #415 was closed unmerged as superseded by #458; continue only from the current-main replacement, not the old dependency-heavy branch.
- New acceptance issue #459 under #420 tracks rotation/CropBox/MediaBox geometry comparison against actual raster output, plus Thai/mixed pages, safe OCR fallback, journal lineage and resource measurements.
- New Issue #460 under #422 tracks extension of the Schedule/tombstone-only backup manifest to employees, personal template revisions, settings, clinic/location and pay evidence. Cross-device/cloud restore depends on #421/#424/#425 ownership and backend contracts.
- Product acceptance remains distinct from CI: installed Web/iOS/desktop import, live Calendar account read/write, production Laravel/database tenancy, real push receipt, signed clean-device install and deployed-SHA verification are not claimed here.

> Earlier dated delivery checkpoints below are historical. Use this verified checkpoint and the Master Work Index for current status.


## Current live checkpoint — 2026-12-19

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

## Live delivery checkpoint — 2026-12-19 19:45 ICT

- Verified `main` HEAD: `7a44a9dd832d7e4df31335c5828e47e23bccb3b6`.
- Merged and verified on main: #433 tenant-scoped Laravel departments; #438 account-bound Google Calendar OAuth clients; #431 merged-range source evidence; #416 project acceptance specifications/E2E protocol; #437 revision-safe backup/restore preview; #439 mandatory provider read-back validation before Calendar mutations.
- Post-merge workflows for exact main SHA `7a44a9dd...` are settled successfully: Windows, Linux, Android, macOS, iOS, Dart Format, Dependency Security, Cross-platform Runtime, Web build/deploy, Auto Detect CI and Final Gate are successful. Change-scope-specific skipped steps are not counted as separate PASS.
- Open implementation PRs: #415 PDF text-layer/OCR hybrid (`action_required`; owner activation is required before jobs run); #440 department admin UI (current head `b96411db...`, Windows/Android/Linux/Web/iOS/macOS builds/tests and Format audit successful; PR Gate collecting evidence, security/Auto Detect/runtime still open); #441 organization department identity bridge (current head `4419ef39...`, clean eight-file diff stacked on #440; platform builds/tests and runtime suites successful; Gate/Security/Auto Detect still open); #442 department-aware review UI (current head `cb193dba...`, clean two-file diff stacked on #441; semantics container and label finder corrected; latest exact-head platform checks running/queued); #444 RI-02 drawing image media-part provenance (current head `12995262...`, platform builds/tests, Format, Auto Detect, PR Gate and Cross-platform Runtime successful; Dependency Security queued); and #445 local workspace Schedule backup/restore (current head `af5594a6...`, exact-head CI queued after duplicate-declaration and manifest parser repair). Open documentation PR: #443.
- #437 and #439 are merged, not open. #437 adds one-Schedule artifact restore preview with exact-revision/CAS confirmation. PR #445 now implements a local workspace Schedule-only manifest with tombstones, preview, CAS and read-back, but does not include templates, employees, settings, pay, UI, cloud or multi-device acceptance. #439 validates bounded read-back evidence before provider writes and does not claim live-account acceptance.
- PRs #434–#436 were closed as superseded; clean replacements #440–#442 retain the dependency chain and avoid replaying backend/API work already merged in #433.
- Earlier failing CI on previous #440/#441/#442 heads is not attributed to the new heads. The #440 test now resets the ListView to its minimum extent before each downward search, addressing the test's previous inability to scroll back to member rows. The #441 section key now includes PDF page index, page fingerprint and region bounds using JSON encoding, with tests for page revisions and delimiter collisions. These fixes await fresh exact-head CI confirmation.
- PR #445 uses versioned Schedule workspace JSON with SHA-256 accidental-corruption fingerprint, exact top-level/record field validation, per-Schedule source revisions, create-only restore, explicit conflict refusal, matching tombstone retry provenance and read-back verification. Workspace export is a per-Schedule consistent scan, not a single atomic database snapshot; retry/report is per record. The service file was repaired to one declaration per type and the root manifest parse guard restored. Exact-head CI is queued; no local execution is claimed.
- CI evidence remains separate from installed-app acceptance, production backend deployment, live Calendar provider acceptance, real notification delivery, signed clean-device installation or deployed-SHA verification. Those remain unverified until direct evidence is recorded.
- No PR is merged while required checks are pending, skipped-required, cancelled, `action_required`, failing or unknown.

> **Historical checkpoint — 2026-12-10; not the live repository status.** The references below to main SHA `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`, integration branch `completion/full-e2e-2026`, and PR #359 are historical and must not guide current execution. Use [REMAINING_WORK_INDEX.md](REMAINING_WORK_INDEX.md) for the live 2026-12-19 baseline (`main` `72a42233f9a2b6369a9be3518c4a839994030bc7`) and current PR inventory.

## Historical repository snapshot — 2026-12-10

- Verified production `main` SHA: `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`; the integration PR base matches this SHA.
- Integration branch: `completion/full-e2e-2026`; PR #359 remains Open / Draft and is not merged. The exact current head is recorded in PR #359 and master tracker Issue #358; do not use prior-head checks as current evidence.
- Exact-head CI is running on the latest integration commits. The latest observed round has active/queued checks and no failure at the last poll; it is not a completed pass. A fresh round is required after every branch update.
- Roster import now carries image lineage and measured crop-to-original geometry where the cropper supplies verified measurements; missing geometry remains explicitly unknown. OCR word/line observations are preserved separately from cell geometry, with reviewer-selected date/person/shift observation mapping and stale-evidence invalidation.
- Region candidates propagate across supported workbook adapters and canonical provenance. Grid Review has an explicit per-sheet split confirmation/cancellation flow that re-parses each candidate using original coordinates, preserves unaffected sheets and enables per-Section Context isolation. Single blank spacer/date columns remain inside a candidate.
- Source-first personal templates are connected as post-parse suggestions only; promotion is explicit and storage is device-local, hashed per authenticated account. Shared clinic/unit/department/organization catalogs remain open pending Laravel authorization and durable shared persistence.
- Notification preference APIs and delivery-history API/UI have deterministic Laravel/client tests. Provider acceptance is not equivalent to device display.
- No live Google Calendar account write/read-back, non-owner OAuth acceptance, deployed Laravel runtime/database acceptance, real device notification receipt, signed clean-device installation, or public deployed-SHA verification is claimed.

## Current delivery contract

Windows and Web are the required application delivery targets. Android, iOS,
Linux and macOS have active optional artifact workflows. Optional artifacts do
not imply production signing, installation readiness or public release.

```text
main
├── Required: Auto Detect CI, Windows, deploy-pages.yml (Web build + guarded Pages deployment)
├── Final Gate: verifies required workflows for the same main commit
├── Optional artifacts: Android, iOS, Linux
└── Optional artifact: macOS (unsigned/ad-hoc; not a signed public release)
```

Use the Actions run for the exact commit SHA to determine its current result.
This document describes workflow policy, not a permanent PASS snapshot.



## Current delivery snapshot — 2026-12-06

- Main application-code baseline: `919a370c6242eeda6ac71bb83a610709a459b3c4` (PR #342 merge).
- GitHub Pages frontend: [https://phakphum12345.github.io/phakphum-calendar/](https://phakphum12345.github.io/phakphum-calendar/).
- Publication mode: `local-only`, because `ORGANIZATION_API_BASE_URL` was empty. The deploy job fetched the site root and `deployment.json` and verified the deployed SHA exactly.
- All 13 PR-head workflows and all 11 post-merge push workflows for PR #342 passed.
- This is frontend publication evidence only. It does not establish a deployed Laravel backend, organization/shared-server mode, or production multi-user persistence.

## Platform policy

| Target | Status | Workflow and role |
| --- | --- | --- |
| Auto Detect CI | Required | `.github/workflows/ci-auto-detect.yml` |
| Windows x64 | Required | `.github/workflows/windows.yml` |
| Web PR build | Pull-request validation | `.github/workflows/web.yml` |
| Web / GitHub Pages on main | Required evidence source for Final Gate | `.github/workflows/deploy-pages.yml` |
| Final Gate | Required on `main` | `.github/workflows/final-gate.yml` |
| Android | Optional APK artifact | `.github/workflows/android.yml` |
| iOS | Optional unsigned IPA artifact | `.github/workflows/ios.yml` |
| Linux x64 | Optional application archive | `.github/workflows/linux.yml` |
| macOS | Optional unsigned/ad-hoc artifact; not production-signed | `.github/workflows/macos.yml` |
| Backend/Laravel | Backend tests, not deployment | `.github/workflows/laravel.yml` |

Android, iOS, and Linux builds are best-effort artifacts and do not block the
Final Gate. The backend workflow validates backend changes but is not an
application delivery gate.

## Failure-containment rules

- Do not require `integration_test/` when the repository does not contain it.
- Do not upload `coverage/lcov.info` from Windows/Web release workflows.
- Do not auto-commit formatter output inside a release gate.
- Keep macOS artifact evidence optional until signing, notarization, clean installation and support scope are explicitly accepted.
- Keep Windows and Web workflows independent.
- Changes to documentation alone must not trigger platform builds unless the
  workflow path filter explicitly includes the relevant documentation.

## Optional platform policy

Android, iOS, and Linux artifacts are already built by independent workflows;
they remain optional evidence. Making any one a required gate requires an
explicit policy change and isolated verification. macOS has an active optional unsigned/ad-hoc artifact workflow; this does not establish production signing, notarization or public-release readiness.


## Superseded CI/CD reconciliation — 2026-12-19

- Verified `main` HEAD: `cf1dd180a72fa15e58616f2ff7f1a8a1b9afc664`.
- Active PR #415 head: `dd8cc885b60cc84b8cae6624731423e93184d4dd`; open, not merged.
- Exact-head successes observed: DISKPATH Manifest Validation, Dart Format Baseline Audit, Dependency Security, Linux and Web.
- Android release build failed because Maven Central returned HTTP 429 while Gradle resolved Kotlin artifacts. The failed job was retried; retry outcome is not yet established in this checkpoint.
- Pull Request Gate failed after detecting Android failure. It must be rerun/re-evaluated after Android retry and all remaining core workflows finish.
- Windows, iOS, macOS, Auto Detect CI and Cross-platform Runtime were in progress at the initial checkpoint. Fetch exact-head status again; no pass is implied here.
- PR #415 has no review submissions or inline review threads in the inspected state. Review approval remains outstanding if required by repository policy.
- This document distinguishes CI evidence from public Pages deployment, deployed Laravel readiness, live Google Calendar read/write/read-back, real notification delivery, signed installation and production acceptance. None of those external acceptances are inferred from PR CI.


### PR #415 exact-head correction — 2026-12-19 12:20 ICT

- Latest observed PR head: `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22` (base `cf1dd180a72fa15e58616f2ff7f1a8a1b9afc664`), open and mergeable.
- The prior head `dd8cc885...` had two actionable CI observations: Android Gradle dependency resolution received Maven Central HTTP 429; Linux PDFium integration test failed at line 53 because `firstWhere` found no fragment. The current test source now uses `reduce` to locate top/bottom fragments, but no completed exact-current-head test result is available yet.
- Exact-current-head workflow runs were reported as `action_required`. They are unresolved; do not call them pending/in-progress or PASS. The old Android rerun attempt was cancelled and does not validate the new head.
- PR #415 still has no recorded review submissions/inline threads in the latest inspection. No merge has occurred.


## Live workstream register and RI-02 audit — 2026-12-19

- Active PRs: #415 (RI-05/06 implementation) and #416 (RI-02/03/04 specs + protocol + index/delivery reconciliation). Both remain open and unmerged at this checkpoint.
- Master tracker: #358. Workstream issues: #417 RI-02, #418 RI-03, #419 RI-04, #420 RI-05/06, #421 RI-07/CFG, #422 SCH, #423 CAL, #424 TXN/PAY, #425 API/SEC/ORG, #426 NOTIF/AI/UX, #427 OPS/REL.
- RI-02 read-only audit on main `cf1dd180...`: existing code captures worksheet visibility, hidden row/column indexes, formula/cache metadata, cell types, defined names, drawing-anchor summaries and comment/note locations. The reader derives merged-cell anchor flags from the `excel` package's `spannedItems`; first-class merge-range inventory is not exposed by the inspected WorksheetInfo metadata model. Full raw OOXML values/styles for all cell types and drawing payload retention remain unproven.
- Resource-boundary concern: `XlsxWorkbookMetadataReader.read` calls `ZipDecoder().decodeBytes(bytes)` before applying per-entry/total metadata limits. The input file is capped at 15 MB in the Excel reader, but the inspected path does not establish a decompressed-size cap before archive decoding. Requires a focused security audit and regression tests before claiming archive-bomb resistance.
- These audit notes are not yet code changes and do not establish a confirmed exploitable vulnerability; validate the archive library behavior and all parser layers before remediation design.


### Exact-head delivery snapshot — 2026-12-19 12:40 ICT

- PR #415 head `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22`: Actions runs are `action_required` with no jobs; not a pass. Earlier head failures were Maven Central HTTP 429 for Android Gradle dependencies and a Linux PDFium integration test empty-fragment assumption. Current head needs valid workflow activation and review.
- PR #416 head `084f3beb822f789c1850f8ab3987f707a172cac7`: Dependency Security and Xcode retry helper passed; Auto Detect CI and Cross-platform Runtime queued. Review not yet recorded.
- PR #428 head `62f41a02dca4c90cc47ea146886592dd3b3674e5`: workflows queued/pending after the latest test correction; no exact-head test result yet. Review not yet recorded.
- These are PR validation snapshots only. They do not establish deployment, production Laravel, live Google Calendar, actual notifications, signed installation or original-source acceptance.


### E2E PR validation checkpoint — 2026-12-19

The following is an exact-head CI/review snapshot, not a release acceptance statement:

| PR | Exact head | CI / review observation | Delivery state |
|---|---|---|---|
| #415 | `c41a01f05ff6fad0efcbe7d5150de4c2d24f4e22` | Workflow runs `action_required` with no jobs; no current review | Blocked before test execution |
| #416 | `0bdeda236dad73ba350a5be740b8a544d7ea67fd` | Prior exact-head CI successes observed; no review | Awaiting review |
| #428 | `0c66fbbac44f0afdacf80f1be065b10e229f4cbc` | Exact-head CI matrix observed successful; no review | Awaiting review |
| #430 | `9269d920449d6cce6179710a89110d54b03a890c` | Checks queued/pending; no review | Validation in progress |
| #431 | `f71f9ba0ba1407379004aa0aa79e1e57b1b4490d` | Reparse report now retains sheet summaries; regression added; checks queued/pending; old review is not current-head approval | Validation in progress |
| #433 | `97c2fe2f6d7858230cb814b6c8c7de93cd381f3e` | Laravel/platform checks and Composer security-refresh workflow queued | Dependency/security validation pending |
| #434 | `84aa24f10b36baa8126c9bb2d71c5d7bec56e0e1` | Dialog lifecycle and lazy-list tests corrected; checks queued/pending | Validation in progress |
| #435 | `dd88349aea12cb969d81177d0e47b3fec341a791` | Department UUID mapping and candidate filter; Android/Windows/Gate in progress; prior review is COMMENTED on an older head | Validation in progress |
| #436 | `f32c1db728b27ae6923d4f559ddbb9c55b97e30d` | Stacked department-aware Section UI; all checks queued; no review yet | Validation pending |

- PR #429 and #432 are closed as superseded, not merged. Their intended client-only/local-namespace changes are superseded by the #435/#436 department identity and UI chain.
- The organization UI/backend PRs are stacked. Before merge, update each child branch to include the latest accepted parent SHA and rerun exact-head checks. The #435 base currently references an older #434 head; this is a known integration task.
- PR #433's Composer advisory resolution is performed through Composer's solver in a one-time CI workflow. It remains unverified until the job completes, a generated lockfile is read back, and the normal Laravel/security workflows pass. No lockfile hashes are edited manually.
- No PR in this snapshot is merged. CI does not establish Pages publication, production Laravel readiness, live OAuth/Calendar write/read-back, actual push notification delivery, signed/notarized release, or clean-device installation.

## Live execution update — 2026-12-19 19:53 ICT

- Current verified `main`: `7a44a9dd832d7e4df31335c5828e47e23bccb3b6`, the PR #439 merge commit. PR #437 merged immediately before it at `523d607eb722c460b304e100073bdea638078656`.
- Open PRs at this checkpoint: #415, #440, #441, #442, #443, #444 and #445. PR #440 → #441 → #442 is a stacked organization-department chain. Do not merge a child before its parent or reuse workflow evidence from an older base/head pair.
- #415 remains `action_required` from its earlier exact-head workflow attempt; no job execution was available at that poll. It remains blocked pending workflow activation / owner approval.
- #444 exact head `f2ef92f835bae1ee55dcf2693d338e9ee5d9f905`: parser hardening and a cross-type duplicate relationship-ID regression test committed; fresh validation started and was not yet a pass.
- #445 exact head `af5594a6646692adf228c36d7d5eae959d6dce3f`: workspace backup codec / models split from the service using a Dart `part` file to preserve private library semantics and the existing public import. Service is 351 lines and part file is 381 lines; fresh exact-head CI was queued / pending, not a pass.
- #440 exact head `b96411dbea191795f00bacc28bb985399d937e74`: platform builds observed successful; Auto Detect CI, Dependency Security and Pull Request Gate remained queued / running.
- #441 exact head `4419ef39da74402ecb246a126f269ab3313c5e50`: platform builds observed successful; Auto Detect CI, Dependency Security and Pull Request Gate remained queued / running.
- #442 exact head `cb193dba53660cbacb3cde4a59ec690355505a93`: validation matrix still running; no failure was observed at the latest poll.
- These observations are repository CI only. They do not prove production deployment, Laravel database acceptance, live Google Calendar write/read-back, real notification display, original-source import acceptance or signed installation.

## Follow-up repair checkpoint — 2026-12-19

- #442 failure analysis: previous exact head `cb193dba53660cbacb3cde4a59ec690355505a93` had 1,486 tests passed, 1 failed and 1 skipped. The sole failure was the exact one-line semantics-label finder at `grid_roster_review_page_test.dart:143`; the responsive page wraps the label with 2x text scaling at 360px. The finder now matches whitespace/newline wrapping. Current head `e5e004248df4af15ffabb0a1e4653521390fa88f` has a new 13-workflow matrix, all queued/pending at the latest poll.
- #444 current head `d17dd57fbb7b65b4984115a29c8723153bc08f72`: fail-closed path-root traversal fix plus cross-type duplicate `.rels` relationship-ID checks and regression tests; all 13 exact-head workflows queued/pending at the latest poll.
- #445 current head `90b0ebb4078e52d1dbdd9d306a249510b0946de5`: backup artifact split and exact tombstone matching during preview/restore, with regression tests for different destination tombstones and retry verification; all 13 exact-head workflows queued/pending at the latest poll.
- #440 and #441 each had 10 successes and 3 active/queued jobs (Dependency Security, Pull Request Gate, Auto Detect CI); neither had a failing job at the latest poll.
- #443's preceding head `6e78cf1ac0490a87c916628087679001aa5acc2c` still had 4 queued/pending documentation/security runs. This update will produce a new docs head and new exact-head validation.
- #415 remains blocked with `action_required` on all 14 workflows; no job execution has occurred for its current head.
- These are repository CI facts only. No production deployment, Google Calendar live write/read-back, Laravel production database, real push notification, signed release or clean-device installation is inferred.

## Latest head delta — 2026-12-19

- #445 exact head `83444a1ae467c6c109bfc24d2cdf544d6ebe6531`: in addition to exact `deletedFromRevision` matching, the service compares the collection entry revision, the live revision read from the repository and the revision captured during preview. A tombstone changed after preview is classified as a revision conflict. Fresh exact-head matrix: 13/13 queued or pending.
- #444 exact head `d17dd57fbb7b65b4984115a29c8723153bc08f72`: 13/13 runs queued or pending.
- #442 exact head `e5e004248df4af15ffabb0a1e4653521390fa88f`: responsive semantics matcher repair committed; 13/13 runs queued or pending.
- Issue #417 now explicitly records that #444 does not yet extract image bytes for OCR or prove the original-workbook-to-journal path. Issue #422 records that #445 does not yet cover employees/templates/config/pay, multi-device/cloud sync, or migration UI.

## Queue refresh — 2026-12-19

- #440: 12/13 exact-head workflows succeeded, including Pull Request Gate and Auto Detect CI. Dependency Security remains queued; do not merge until it is terminal success.
- #441: 10/13 succeeded; Pull Request Gate is in progress, Auto Detect CI and Dependency Security are queued.
- #442, #444 and #445 each have 13/13 exact-head runs queued/pending; no pass can be inferred.
- #443 previous docs head `629136fc65e5b97e09a3ad5fbcc56b29c8ba45c4` had four queued/pending workflows; this update triggers a fresh docs head and validation.
- #415 remains blocked by 14 `action_required` workflow conclusions; no job has run.

## Department chain reconciliation — 2026-12-19

- #440 merged to main at `8ed377d73ccb8355251712b11db19dae1194b85b` after 13/13 exact-head workflows succeeded.
- #441 and #442 were closed as superseded: after #440 squash merge, their old stacked ancestry replayed five #440 files in #441's diff.
- #446 is the clean replacement based on `main`, with exactly ten intended changed files (8 identity bridge + 2 review UX); exact head `5bf9edba5960e034b9006b8653beba6930167192`; 12 workflows queued/pending at initial poll.
- #444 head `d17dd57fbb7b65b4984115a29c8723153bc08f72`: Dart Format Audit success; 12/13 remaining checks in progress or queued after rebasing base SHA to `8ed377d...`.
- #445 head `45fa3eef3c2df746cf4690280da1b63c74268b64`: tombstone restore now verifies collection read-back identity, `deletedFromRevision` and revision equality; tampered-readback test added; 13 workflows queued/pending.
- #415 remains `action_required` and has not run jobs.

## Latest validation repair — 2026-12-19

- #445 static analysis failure from exact head `45fa3eef3c2df746cf4690280da1b63c74268b64` was inspected from Windows job logs. Fixed: `ScheduleWorkspaceRestorePreviewItem._` constructor invocation; `ScheduleWorkspaceRestorePreview` public named `repository` constructor argument; nullable tombstone entry promotion; explicit `ScheduleKeyEnumerator` cast for key enumeration; and missing `ConditionalScheduleTombstoneWriter` test import. Post-write tombstone read-back now verifies collection entry uniqueness, deleted state, exact `deletedFromRevision` and persisted revision. New regression covers tampered read-back. Current head `104840d5ff8758e41937e2dc43621f2144fd4fb3`; fresh 13-workflow matrix queued/pending.
- #444 `d17dd57fbb7b65b4984115a29c8723153bc08f72`: Dart Format Baseline Audit passed; Windows/Android/web/Linux/macOS and Gate runs active; security and Cross-platform Runtime queued.
- #446 `5bf9edba5960e034b9006b8653beba6930167192`: clean replacement for old stacked #441/#442; exactly 10 intended files based on current main; fresh matrix queued/pending.
- #440 merge commit / main remains `8ed377d73ccb8355251712b11db19dae1194b85b`; post-merge runs were queued at last poll.

## Latest workstream delta — 2026-12-19

- #446 exact head `10223d31bc59954dce0f0913f2dba25d85384e2c`: reconstructed `test/grid_roster_review_page_test.dart` from main + one responsive semantics regression test after the previous branch test file's duplicate/broken 5,083-line merge failed analyzer. Current file 2,575 lines. Fresh CI 13/13 queued/pending.
- #447 exact head `4c33ccfd1da649a44b3c4b0fea7e191c20bfbc00`: new personal template revision-history UI and explicit append-only CAS restore; stale remote/pending/conflict states refuse automatic overwrite. Fresh CI 13/13 queued/pending.
- #444 has 7/13 exact-head checks successful and zero failures; 3 checks active and 3 queued.
- #445 fresh exact-head matrix 13/13 queued/pending following Windows analyzer corrections and exact tombstone read-back tests.
- #443 current docs head is being updated by this checkpoint. #415 remains action_required pending owner workflow approval.

## Exact-head status reconciliation — 2026-12-19

- Current main: `8ed377d73ccb8355251712b11db19dae1194b85b`. Post-#440 merge runs succeeded for Android, format, Linux, Windows, iOS, macOS, Web, Auto Detect, Final Gate and Cross-platform Runtime. Dependency Security remains queued; cancelled duplicate reruns are recorded separately.
- #444: 11/13 success, zero failures; iOS build in progress and Dependency Security queued. Head `d17dd57fbb7b65b4984115a29c8723153bc08f72`.
- #445: head `b58a95dc6dbcb51e79fe246fb141e5c3d43d6406`; exact constructor argument mismatch fixed from Windows analyzer evidence. Fresh 13/13 matrix pending/queued.
- #446: head `5300bc1987e45384003eefe49067eba4b977c9c2`, 10 intended files based directly on main. Restored Calendar account binding, organization member DI, merged-range evidence and five report propagation fields; existing review selectors/alias matching verified. Fresh 13/13 matrix pending/queued.
- #447: head `cf0ef7081161b5692ae6e508a3bf2cf883f76e49`; local-variable type promotion repair after Linux compile failure. Fresh 13/13 matrix pending/queued.
- #443's previous head `da51c19d6fb7117634e05dde8eb1e2e380d5f3cd` had four pending/queued runs; this update triggers a new docs validation head.
- #415 remains blocked by 14 `action_required` workflow runs; no workflow jobs have executed.


## Live execution checkpoint — 2026-12-20 13:27 ICT

- Verified `main` HEAD: `d747fe9d9bb337cf8e17e2e0b5cd5db9f2fb2f68` (PR #458 merged). PR #466 remains open on exact head `5ab839814bf9b4010174025ebbc7795e2cece3e9`; Format, DISKPATH, Linux, Web and Dependency Security succeeded, while Windows, Android, iOS, macOS, Cross-platform Runtime, Auto Detect CI and Pull Request Gate were still running at this checkpoint. No merge or full CI pass is claimed.
- PR #450 is closed unmerged. RI-04 guest Grid review/confirmation, canonical Schedule + Journal read-back, repeat-import durability and signed-in isolation remain open under #419/#457; closure is not acceptance.
- CFG audit found that immutable configuration revisions already store actor and timestamp, but the API returned only the newest 100 revisions with no continuation cursor. PR #467 adds bounded keyset pagination (`limit` 1–100, `before_version`, `meta.has_more`, `meta.next_before_version`) for personal and organization revision endpoints and adds Laravel feature regressions for personal and organization pagination, member/outsider authorization, multi-page continuity and actor/time evidence. Exact head: `076c1a2b48eb61226fb69f5b0333598a2c54df18`; PHP/Laravel, MySQL and dependency-security checks were queued/in progress at this checkpoint. No test or merge success is claimed.
- Continue in dependency order: finish #466/#467 exact-head validation and review; then advance #459 PDF transform evidence, #417/#448 native XLSX media fidelity, #419/#457 guest import acceptance, and the remaining #421–#427/#460/#461 workstreams. Production, live provider and installed-device acceptance remain separate from CI.


### Guest PR state correction — 2026-12-20

- PR #450 was reopened against current `main` (base SHA `d747fe9d9bb337cf8e17e2e0b5cd5db9f2fb2f68`), exact head `b91a8cae5280fe0124863b6835e81cb5f79aa957`, and GitHub reports it mergeable. Fresh exact-head workflows have been queued; no current-head pass or merge is claimed. This supersedes the earlier checkpoint sentence that described #450 as closed. #457 repeat-import/auth-transition acceptance remains separate.

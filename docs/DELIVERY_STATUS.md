# Delivery Status

> **Historical checkpoint — 2026-12-10; not the live repository status.** The references below to main SHA `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`, integration branch `completion/full-e2e-2026`, and PR #359 are historical and must not guide current execution. Use [REMAINING_WORK_INDEX.md](REMAINING_WORK_INDEX.md) for the verified 2026-12-18 baseline (`main` `3fca9a958d17bc31fb1db15aa24c850a7fff8380`) and current PR inventory.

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


## Live CI/CD reconciliation — 2026-12-19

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

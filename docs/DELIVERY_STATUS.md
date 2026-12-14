# Delivery Status

## Live repository snapshot — 2026-12-14 after PR #370 and #375

- Verified production `main` SHA: `12bf15571d676fcf305fc27e73f194ec3df65bb5`.
- Merged: #359, #371, #374, #370 and #375. Remaining open work PR: #373 (this documentation reconciliation). Re-fetch exact-head CI and review state before any later merge.
- PR #370 isolates historical Timeline work from routine roster refresh, guards async results against stale sessions, and clears cached history on sign-out. Its PR-head checks passed before merge; post-merge workflows must be checked against the current main SHA.
- PR #375 adds a redacted 8-sheet source-derived workbook regression fixture. It checks source-cell fidelity against fixture-declared types/values, retains an empty worksheet, and verifies scanner/source provenance without binding assertions to fixed coordinates. This supplements, but does not replace, permissioned acceptance against the private original workbook.
- PR #374 serializes Pages deployments without cancelling active runs; it does not extend the `actions/deploy-pages` hard timeout. Verify published `deployment.json` against the current main SHA before claiming production web release.
- No live Laravel production HTTPS origin/health/auth/CORS/database write acceptance, authorized Google Calendar write/read-back, non-owner OAuth, device notification receipt, signed clean-device installation or public deployed-SHA verification is claimed.
- Production Calendar path is `calendar_engine`; provider `syncToken`/410 incremental recovery is not implemented. `SHIFT_PAY_API_BASE_URL` is separate from `ORGANIZATION_API_BASE_URL`; local Schedule data must not switch to remote mode before migration/export/restore acceptance.
- The dated snapshots below are historical and must not override this live snapshot.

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

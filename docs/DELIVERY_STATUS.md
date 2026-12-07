# Delivery Status

## Current repository snapshot — 2026-12-07

- Verified `main` SHA: `09dc3e9160978eed09b5cd9d615e4b90ea6eb325` (PR #356 merge).
- PR #356 post-merge: Dependency Security and Auto Detect CI succeeded; Cross-platform Runtime was still running at audit time. Linux/POSIX full quality, Windows CMD launcher smoke test and Linux PowerShell launcher smoke test succeeded; Windows/PowerShell full quality was still running. This is not a complete green post-merge result.
- No open PRs were returned by the repository open-PR search at this audit point. Refresh before acting on the next queue.
- The previous 2026-12-06 snapshot below is retained as historical evidence, not current delivery status.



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

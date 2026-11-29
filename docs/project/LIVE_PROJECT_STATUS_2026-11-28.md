# Live Project Status — 2026-11-28 (reconciled)

## Latest checkpoint — 2026-11-29

- Current main SHA: `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1`.
- Exact-head validation for source-tree-equivalent commit `9bb37d3876dffff9134338baef65964fc7dc58b2`: 28/28 check-runs successful.
- Main post-merge checks: latest observation 26 check-runs across overlapping workflows, 16 success, 5 cancelled, 5 in progress. Cancelled/in-progress checks are not PASS; re-fetch or rerun required checks for this exact main SHA.
- Shift Pay implementation on main now includes organization work confirmations with independent review, transfer reconciliation requiring verified Calendar event identity, effective-dated compensation profiles, Personal / Organization / Hybrid rule resolution, hourly/daily/task evidence, immutable organization monthly statements, reasoned correction versions, and CSV/PDF exports.
- Remaining: break/overtime policy, partial-month salary proration, personal statements with a safe independent-review model, production backend/DB acceptance, live Google OAuth/Calendar, AI provider/runtime, real Web Push, Drive restore, original workbook acceptance, and signed/deployed release verification.
- A follow-up branch from current main is in progress; no follow-up PR has been opened.



## Latest verified checkpoint — PR #228 merged (2026-11-28)

- Repository: `phakphum12345/phakphum-calendar`; branch: `main`.
- Current main SHA: `7e87c22f5dae803087f0b4463d0aa20a32193729` (PR #228 squash merge).
- PR #228 `docs(status): reconcile Calendar roadmap and release evidence with current main` is merged. Exact head `aa2ef9440b37b6575563e404f7e56ae776b6b738` passed all three observed exact-head workflows: Dependency Security, Auto Detect CI and Cross-platform Runtime.
- Post-merge main workflows at the latest check: Dependency Security `46172755823` SUCCESS; Auto Detect CI `46172755479` and Cross-platform Runtime `46172755490` IN_PROGRESS. Re-fetch these exact SHA runs before marking main green.
- This merge updates documentation only. It does not complete Shift Pay, live Google provider acceptance, backend deployment, Web Push delivery, AI Assistant runtime, or production release.
- `ORGANIZATION_API_BASE_URL` still needs a valid HTTPS backend origin before production deployment/Pages deployed-SHA verification can be accepted. Do not claim a deployed site or deployed SHA without evidence.
- Continue exact-head verification; pending, skipped, cancelled, missing and unknown are not PASS.


> Current-main checkpoint only. This is not a production-readiness declaration. Recheck the live repository and exact workflow runs before making release or operational claims.

## Latest execution checkpoint — 2026-11-28 (verified after navigation merge)

- Repository: `phakphum12345/phakphum-calendar`; branch: `main`.
- Current main SHA: `44a5c7814eb34eaaf79e807a93f56c1083ff9b8c` (PR #224 squash merge).
- PR #224 customizable navigation merged at `44a5c7814eb34eaaf79e807a93f56c1083ff9b8c`; exact head `c13e811ae16d05a91f1ae5443623e246e1246713` passed all 12 observed exact-head workflows.
- PR #226 stale Calendar preview write guard merged at `f1cfb6e20afd3d0130f3d8488759a76f2aa32137`; exact head `134e067d8870de4aea3ceb66698ef2754a93a4cb` passed all 12 observed exact-head workflows.
- PR #227 merged at `5a4e83ac42b1b383768b96828a7a932db9bf3c15`; PR #223 merged at `4141e2715a15a211cc42dce2525361cd6688990e`.
- Main post-merge CI for #226 SHA `f1cfb6e20afd3d0130f3d8488759a76f2aa32137`: all 11 workflows completed successfully — Final Gate `46171432943`, Cross-platform Runtime `46171433235`, Windows `46171432926`, Web `46171432916`, Android `46171432949`, macOS `46171432958`, iOS `46171432955`, Linux `46171432963`, Auto Detect CI `46171433070`, Dart Format Baseline Audit `46171432970`, Dependency Security `46171433454`.
- PR #228 remains open and requires this documentation checkpoint refresh plus fresh exact-head CI. Its previous head was `ab1a2b40e942009cf64756f450c097c735d03b00`.
- Web build artifact succeeded, but GitHub Pages deployment and published-site/deployed-SHA verification were skipped because `ORGANIZATION_API_BASE_URL` was not configured as HTTPS. This is not a production deployment PASS.
- No live Google provider acceptance, configured HTTPS backend, deployed site, or deployed SHA is verified. Do not infer these from successful CI.
- Continue to fetch exact-head checks after every commit. Pending, cancelled, skipped, missing and unknown are never PASS.

## Repository baseline (historical checkpoint)

- Repository: `phakphum12345/phakphum-calendar`
- Branch: `main`
- Baseline SHA when this earlier checkpoint was prepared: `f7499d76a2d5111a7d37801462a4b837e5791ff9`
- This checkpoint supersedes the earlier same-date snapshot at `1f2aba7b50b59cd44a6754a7a5ea8f16ba94cef0`.

## Integrated delivery

| PR | Result | Integrated scope |
|---|---|---|
| #211 | Merged | Durable roster history / Drive revision restore through reviewed Grid import and conditional Schedule commit; reviewer-selected date-axis orientation |
| #212 | Merged | Calendar Sync coordination and durable operation ledger; ETag/managed Sync ID preconditions and confirmation-gated recovery; browser Web Push subscription/outbox, encrypted payload transport, retry and dead-letter foundations |
| #214 | Merged | Restored missing Laravel Calendar Sync coordination API feature coverage from the prior #196 implementation |
| #215 | Merged | Backend configuration gates: PR builds remain available; main/manual production artifacts and Pages deployment are skipped with explicit evidence when `ORGANIZATION_API_BASE_URL` is not a valid HTTPS URL |
| #213 | Merged | Earlier live-status documentation snapshot; superseded by this reconciliation |

PR #191 was closed as superseded after verifying its 35 changed paths were integrated by #212. PR #196 was closed as superseded after verifying the implementation paths were present and restoring its missing Laravel feature test in #214. Their closed branches are historical references, not active delivery branches.

## Current post-merge verification

- Exact post-merge main SHA: `f7499d76a2d5111a7d37801462a4b837e5791ff9`.
- All 10 workflows attached to this SHA completed with conclusion SUCCESS: Build macOS (Xcode) run `46104697338`; Build Android `46104697396`; Build Windows `46104697441`; Build iOS `46104697437`; Build Linux `46104697462`; Build and Deploy Web `46104697509`; Cross-platform Runtime `46104697456`; Auto Detect CI `46104697429`; Dependency Security `46104697646`; Final Gate `46104697404`.
- Final Gate confirmed required quality/core evidence succeeded. The non-production web build artifact was created and uploaded; GitHub Pages deployment and published-site verification were SKIPPED because no valid HTTPS backend URL was configured.
- Windows, iOS, macOS, Android and Linux analysis/test/toolchain evidence passed; their production build/package/upload steps were SKIPPED because the shared backend URL was not configured. This is not a platform release.
- PR #214's post-merge Laravel Backend CI, Cross-platform Runtime, Auto Detect CI and Dependency Security workflows all completed successfully. Laravel feature/API tests are included in run `46103367270`.
- PR #215's workflow change is verified on the merged main SHA: missing backend configuration no longer fails the whole CI, while production artifact and Pages deployment remain blocked. No backend was deployed or configured.

## Remaining work — highest priority

1. **Verify post-merge #215 behavior:** inspect all workflows on exact main SHA `f7499d76...`; confirm build/test evidence remains successful, release artifacts are explicitly skipped when backend config is absent, and Pages deployment is not performed. A skipped artifact is not a production release.
2. **Shared backend operational readiness:** provision/configure the intended self-hosted Laravel backend, HTTPS origin, database/locking, secrets and backup/restore; run migrations and health checks. No deployment or live backend acceptance is claimed here.
3. **Calendar Sync live acceptance:** use a controlled Google test calendar and two clients to test concurrent leases, heartbeat, expiry/reclaim, stale-token fencing, ETag-protected update/delete, ambiguous insert outcomes and restart recovery.
4. **Web Push live acceptance:** configure VAPID keys and scheduler/worker; test permission, subscribe/unsubscribe, delivery, expiration, retries and recovery on a registered supported browser/device. Browser Web Push is not native iOS/Android push.
5. **Universal roster real-file acceptance:** test representative original workbooks with horizontal, vertical and mixed sections, multi-level/merged headers, multiple departments and partial periods. Preserve provenance, reviewer corrections, existing Schedule data and overrides. Synthetic fixtures do not substitute for the original workbooks.
6. **History restore acceptance:** test real Drive revision exports and multiple Schedule contexts, including stale-source guards, preview, confirmation, conditional commit and audit; do not mutate original Drive files.
7. **Shift Pay completion:** finish Personal / Organization / Hybrid rule-source resolution, durable versioned settings, confirmed assignment linkage, immutable calculation snapshots, monthly statements, reconciliation and tenant authorization.
8. **Public Google authentication:** separate basic identity from optional Google API scopes; configure OAuth clients/origins/redirects and verify a normal non-tester account across supported platforms.
9. **AI Assistant readiness:** prove the end-to-end request path; provide offline documentation-grounded help; configure any live provider server-side with authorization, privacy, quotas, safe failures and user-confirmed writes. Do not advertise unavailable live research/provider functions.
10. **Release readiness:** clean install and upgrade on supported platforms, production signing/provisioning where applicable, package dependencies, exact deployed SHA/health, checksums, release notes and rollback/restore evidence.

## Documentation reconciliation

- PR #209 is a stale, divergent documentation branch based on an older repository state. It is not safe to merge wholesale. Its useful requirements are being reconciled selectively into this current-main documentation update.
- Older dated snapshots in the repository remain historical records unless explicitly refreshed. They must not be used as live PR/CI status.

## Merge and evidence policy

- Verify exact base/head SHAs and every required check before merge.
- Pending, missing, skipped, cancelled, unknown, stale or non-terminal checks are not PASS.
- Distinguish source/CI acceptance from provider, device, security, deployment and production acceptance.
- Never add a placeholder backend URL or bypass HTTPS/backend release guards.
- Preserve user data, API contracts, schemas, business rules, overrides and unfinished work.

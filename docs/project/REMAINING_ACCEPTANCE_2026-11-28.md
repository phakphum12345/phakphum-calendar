# Remaining Acceptance — 2026-11-28

## Latest checkpoint — 2026-11-29

- Current main SHA: `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1`.
- Shift Pay organization work-confirmation, verified transfer evidence, compensation profile/rule resolution, immutable organization statements, correction versions and CSV/PDF export code are present on main.
- Exact-head CI on source-tree-equivalent commit `9bb37d3876dffff9134338baef65964fc7dc58b2` passed 28/28. Main post-merge checks are not yet fully successful: the latest fetch showed 16 success, 5 cancelled, and 5 in progress across overlapping runs.
- Cancelled, queued, missing, skipped, or in-progress checks must not be counted as PASS. Re-fetch the exact SHA and rerun required cancelled checks before a release/merge decision.
- Open acceptance remains: policy-configured break/overtime and partial-month salary, personal-scope statement identity/reviewer model, deployed backend and production database concurrency/migration rollback, live OAuth/Calendar/AI/Web Push, Drive restore, representative real roster inputs, and signed/deployed artifacts.



## Latest verified checkpoint — PR #228 merged (2026-11-28)

- Current `main` SHA: `7e87c22f5dae803087f0b4463d0aa20a32193729` (PR #228 squash merge).
- PR #228 documentation reconciliation merged successfully. Its exact head `aa2ef9440b37b6575563e404f7e56ae776b6b738` passed Dependency Security, Auto Detect CI and Cross-platform Runtime.
- Post-merge workflows on this exact main SHA: Dependency Security `46172755823` SUCCESS; Auto Detect CI `46172755479` and Cross-platform Runtime `46172755490` were still running at the latest check. Re-fetch before claiming post-merge CI complete.
- PR #228 is merged; do not list it as open or pending.
- Web artifact creation is distinct from production Pages deployment. No valid HTTPS organization backend, live Google provider acceptance, deployed site or deployed SHA is verified.
- Remaining acceptance work is operational backend provisioning, Calendar Sync live provider tests, Web Push delivery, original-workbook roster acceptance, Shift Pay end-to-end UI/assignment/monthly statements, public-user OAuth, AI Assistant runtime and production release verification.
- A successful documentation PR or CI run does not mark these operational/product packages complete.


This document turns the current project checkpoint into verifiable work packages. It distinguishes code/CI evidence from operational acceptance.\n\n## Latest execution checkpoint — 2026-11-28 (verified)

- Current main SHA after PR #224 merged: `44a5c7814eb34eaaf79e807a93f56c1083ff9b8c`.
- PR #224 merged; its exact head `c13e811ae16d05a91f1ae5443623e246e1246713` passed all 12 observed exact-head workflows.
- PR #226 merged at `f1cfb6e20afd3d0130f3d8488759a76f2aa32137`; exact head `134e067d8870de4aea3ceb66698ef2754a93a4cb` passed all 12 observed exact-head workflows.
- PR #219, #225, #227 and #223 are also merged. #227 fixed Final Gate's Web evidence mapping; #223 records Google function acceptance evidence.
- PR #228 remains open; refresh its documentation and body to the latest main SHA, then run exact-head checks before merge.
- Main post-merge CI for #226 SHA `f1cfb6e20afd3d0130f3d8488759a76f2aa32137` completed successfully: all 11 workflows passed, including Final Gate, Cross-platform Runtime and Windows Build/Test.
- Web artifact creation succeeded; GitHub Pages deploy and deployed-SHA verification were skipped by the HTTPS backend guard. No live Google provider, configured HTTPS backend, production deployment or deployed-SHA acceptance is claimed.
- Re-fetch exact-head checks after every update; pending/cancelled/skipped/missing/unknown remain non-passing.


## 1. Post-merge CI after PR #215

**Baseline:** `f7499d76a2d5111a7d37801462a4b837e5791ff9`.

- [x] Fetch all workflow runs attached to this exact SHA: all 10 runs completed.
- [x] Inspect each run and job, including the Final Gate's required and optional classifications.
- [x] Verify build/test jobs pass and that missing backend configuration produces explicit SKIPPED release/deployment evidence.
- [x] Confirm GitHub Pages deployment and published-site verification were skipped without a valid HTTPS backend URL.
- [x] No failing workflow remained on this main SHA; the earlier #212 failures were traced to the missing backend URL and resolved by #215's explicit skip behavior.
- [x] Update the live status with run IDs and final conclusions.

## 2. Shared Laravel backend

- [ ] Decide and provision the self-hosted deployment target and HTTPS origin.
- [ ] Configure database, transaction/locking support, secrets, VAPID key custody, rate limits, backups and health checks.
- [ ] Run migrations in a controlled staging environment; verify rollback and restore.
- [ ] Exercise authenticated owner/tenant authorization and negative cross-tenant tests.
- [ ] Configure `ORGANIZATION_API_BASE_URL` only after health and security acceptance.
- [ ] Confirm production artifacts/deployment are enabled only after the valid backend origin is configured.

## 3. Calendar Sync

- [ ] Use a controlled Google test account/calendar, never a user's production calendar for acceptance.
- [ ] Run concurrent syncs for the same owner/calendar and verify lease isolation and conflict behavior.
- [ ] Verify heartbeat, expiry/reclaim and stale-token fencing.
- [ ] Verify ETag/managed Sync ID preconditions for updates/deletes.
- [ ] Simulate ambiguous insert/update outcomes and ensure reconciliation occurs before retry.
- [ ] Restart the app/backend during a run and verify durable operation-ledger recovery.
- [ ] Confirm recovery remains preview/confirmation gated and cannot overwrite newer user changes.

## 4. Web Push

- [ ] Configure and protect VAPID public/private keys.
- [ ] Deploy the outbox scheduler/worker and verify durable claims, retry/backoff, dead-letter and observability.
- [ ] Test browser permission, subscription creation, renewal, unsubscribe and expiry cleanup.
- [ ] Deliver a real notification to a registered supported browser/device.
- [ ] Verify payload confidentiality and safe logs.
- [ ] Keep browser Web Push distinct from native iOS/Android push; do not claim native push support from browser tests.

## 5. Universal roster and persistence

- [ ] Test original representative XLSX/CSV/Google Sheets inputs, not only synthetic fixtures.
- [ ] Cover horizontal, vertical and mixed table sections, merged/multi-level headers, multiple departments, partial periods and Thai Buddhist Era/Gregorian dates.
- [ ] Detect and report duplicate, missing, conflicting and out-of-order dates with source coordinates; never silently guess.
- [ ] Verify reviewed corrections are rebuilt from original source data and provenance is retained.
- [ ] Verify import, re-sync, restore and every writer preserve user overrides and existing Schedule data.
- [ ] Test two-client CAS contention, stale-client writes, crash recovery and conditional deletion/tombstones.

## 6. History and Drive revision restore

- [ ] Test against controlled Drive revision exports and multiple Schedule contexts.
- [ ] Preview diffs and identify source revision before mutation.
- [ ] Require explicit confirmation and conditional commit.
- [ ] Verify original Drive source is never mutated and audit/recovery evidence is retained.

## 7. Shift Pay

- [ ] Complete Personal, Organization and Hybrid modes, including first-run selection and mode-specific UX.
- [ ] Persist profiles/rules with schema versioning and backward-compatible migration.
- [ ] Resolve rules deterministically and reject ambiguous/equal-specificity conflicts.
- [ ] Calculate only from confirmed/fulfilled assignments; a Google Calendar event alone is not fulfillment.
- [ ] Preserve immutable calculation snapshots and prevent duplicate payments.
- [ ] Deliver monthly statements and assignment-level reconciliation with exact decimal/rounding policy.
- [ ] Verify personal mode without organization membership and organization tenant isolation.

## 8. Google identity and public-user access

- [ ] Separate basic sign-in from optional Calendar/Drive/Sheets scopes.
- [ ] Configure platform OAuth clients, origins, redirect URIs and consent publication.
- [ ] Test with an ordinary non-owner/non-tester account.
- [ ] Verify token refresh, revocation, sign-out and secure storage on each supported platform.

## 9. AI Assistant

- [ ] Trace and test the complete UI-to-backend request path.
- [ ] Provide reliable offline, documentation-grounded help without claiming a live response.
- [ ] If live AI/research is advertised, use server-side providers and retrieval with verifiable citations.
- [ ] Enforce authentication, tenant authorization, consent, data minimization, quotas, timeouts and safe errors.
- [ ] Keep deterministic parsing authoritative and require preview/confirmation for writes.
- [ ] Add privacy, retention/deletion, audit and prompt-injection defenses.

## 10. Release readiness

- [ ] Clean-install and upgrade tests on every claimed supported platform.
- [ ] Production signing/provisioning for Android/iOS distribution.
- [ ] Windows/Linux dependency and package verification on clean machines.
- [ ] Web live health check and exact deployed-SHA verification.
- [ ] Decide macOS support scope and accurately document ad-hoc signing/notarization.
- [ ] Publish versioned release notes, checksums, installation guide and rollback/restore procedure.

## Completion rule

A package is complete only when its implementation, exact-head CI, regression tests, operational acceptance, documentation and platform behavior all have evidence. A successful CI run alone is not production acceptance.

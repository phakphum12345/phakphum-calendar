> **Historical dependency-map snapshot — 2026-12-07.** The baseline SHA, PR #359 state, deployment evidence and configuration values below are not current. This document remains a dependency/architecture reference; live issue ownership, PR heads and delivery status are in [Master Work Index](REMAINING_WORK_INDEX.md) and [Delivery Status](DELIVERY_STATUS.md).

# Project Work Breakdown and Dependency Map

**Repository:** `phakphum12345/phakphum-calendar`  
**Historical application baseline:** `main` @ `919a370c6242eeda6ac71bb83a610709a459b3c4` (2026-12-06; PR #342 application-code merge).  
**Latest verified production baseline:** `main` @ `4a5e91574f7d389bba7ca42d4d08b66cbff00f61` (2026-12-07; PR #357 merge). The 2026-12-07 Pages deployment evidence remains tied to `09dc3e9160978eed09b5cd9d615e4b90ea6eb325` and local-only mode; it does not prove the current main SHA or a deployed shared Laravel backend. `ORGANIZATION_API_BASE_URL` was empty at that deployment.
**Integration:** PR #359 remains Open / Draft on `completion/full-e2e-2026`; use the live PR head and Issue #358 for exact-head CI/review evidence.
**Status:** planned / evidence-gated. This plan does not claim implementation or production acceptance.

## Current reconciliation addendum — 2026-12-10 (main `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`)

- PR #357 is the latest production merge at this baseline. PR #359 is the sole open PR and remains Draft; no integration work has been merged to main.
- Exhaustive GitHub API pagination returned 358 PR records (314 merged, 43 closed-unmerged, one open #359), 378 branch refs (26 not matching a current PR head), and 259 Issues-endpoint records. The repository reports `has_issues=true`; Issue #358 is the only non-PR issue. The older `has_issues=false` statement below is a historical observation and is superseded.
- The 2026-12-10 [Branch and Pull Request Reference Inventory](governance/BRANCH_REFERENCE_INVENTORY_2026-12-10.md) records ancestry comparisons, selected source-level supersession checks and unlinked branch dispositions. Preserve every branch; do not merge divergent historical refs without a current requirement.
- Crop geometry is now measured by the cropper path and mapped to EXIF-normalized original-image coordinates, including crop quantization, quarter-turn transforms and decoded-image scaling. The 2026-12-07 statement below that the cropper exposed no usable rectangle is historical and superseded by PRs #354/#355. Other capture paths and real-image acceptance remain partial.
- OCR word/line observations with confidence and normalized bounds flow through review and privacy-minimized provenance/journal. Reviewer-selected date/person/shift observation mapping and explicit per-sheet region splitting exist. These are not source-derived cell rectangles; robust horizontal/vertical/mixed semantic cell geometry, merged/multi-level headers, text-edit geometry recomputation and real-image/PDF acceptance remain open.
- Google Sheets has an explicit Grid review route on the integration branch through `GoogleSheetsGridRosterAdapter` and `GridRosterImportWorkflow.scanGoogleSheets`; it preserves every returned worksheet, A1 coordinates, merge anchors, formulas, raw/formatted values and blank source cells before the shared review/commit pipeline. The legacy column-mapping route remains available. Drive list/get authorization is based on current-account read access, not ownership, so shared Sheets are eligible. Hidden-tab metadata, pagination/large-sheet performance and live shared-account acceptance remain open.
- Source-first personal templates are suggestions after parsing and are stored per authenticated account on the device. Shared clinic/unit/department/organization catalogs remain backend work; do not describe local templates as shared.
- API request correlation and transport-failure preservation across the Schedule, Calendar coordination, roster journal and organization gateways are present on main. Shift Pay profile/calculation serialization and recipient evidence have subsequent merged foundations; production database concurrency acceptance remains open.
- The production Calendar engine is wired through `AppDependencies` with ETag-bound conditional writes, deterministic provider IDs, ambiguous-outcome reconciliation, durable operation ledger and backend lease. Live authorized provider write/read-back and non-owner OAuth acceptance remain external blockers.
- GitHub Pages deployment and shared-backend production are separate evidence: the deployed Pages SHA previously verified was `09dc3e9160978eed09b5cd9d615e4b90ea6eb325` in local-only mode; no live shared Laravel backend/database is claimed. The connected GitHub integration cannot read branch-protection settings (API 403); treat enforcement as UNKNOWN and do not infer that required checks are server-enforced.
- Current integration head and exact-head check outcomes are read from PR #359 and tracked in Issue #358; no historical SHA's checks are transferable to a newer head.

## Historical reconciliation addendum — 2026-12-07 (superseded by 2026-12-10; main `09dc3e9160978eed09b5cd9d615e4b90ea6eb325`)

- PR #347–#355 delivery evidence is recorded in `REMAINING_WORK_INDEX.md`; PR #356 merged the live index at this baseline. No open PRs were returned by the GitHub open-PR search at this audit point.
- PR #356 post-merge push checks are not yet complete: Dependency Security and Auto Detect CI succeeded; Cross-platform Runtime is still running. Within that run, Linux/POSIX full quality and the Windows CMD/Linux PowerShell launcher smoke tests succeeded; Windows/PowerShell full quality is still running. No incomplete check is a pass.
- The current source cropper dependency is `image_cropper_gdx_plus` 1.0.0. Its documented API returns a cropped file but does not expose the user's final crop rectangle or transform. Therefore crop-to-original mapping must remain explicitly unavailable until the cropper integration is extended or replaced with a geometry-returning implementation; do not infer it from output dimensions.
- `CroppedImageRosterImportPage` currently hashes only cropped bytes and labels that hash as `sourceFingerprint`; original bytes/dimensions, crop dimensions/rectangle, and coordinate transform are not retained. OCR bounds therefore describe cropped-image coordinates only. This is the next IMP-03 implementation slice.
- The package graph remains evidence-gated: original approved X-OPD/PORTABLE/Clinic source files, live Google account acceptance, multi-user shared-backend deployment, and production operational drills remain external blockers where identified in the work packages.
- Main branch protection remains disabled; this baseline does not change repository settings.

## 1. Operating rules and definition of done

This is the canonical project-wide task registry. Keep the live status summary in `docs/REMAINING_WORK_INDEX.md`; keep detailed domain designs in their existing ADRs/specifications to avoid duplicate documents.

- Inspect current source, tests, migrations, and runtime behavior before implementing; do not rebuild functionality already on `main`.
- Every implementation PR must identify task IDs, source paths, tests, acceptance evidence, and dependencies.
- A docs-only change, compile success, or CI run on another SHA cannot complete an implementation task.
- A skipped, cancelled, queued, missing, or unknown required check is not PASS.
- Roster parsing must remain evidence-driven: never invent missing dates, discard blank source columns, or hard-code one sample layout.
- A backend sync ledger is not proof that Google Calendar provider writes succeeded.
- Never commit OAuth/VAPID/database/signing secrets or invent employer policy.
- No blind branch deletion, force update, PR merge, or production deployment.
- GitHub reported `has_issues=false`; this document is the task registry. Enabling Issues requires owner approval.

Project completion requires accepted evidence for roster import; canonical schedule persistence/sharing; Calendar provider recovery; Give/Receive/Exchange fulfillment; Shift Pay parity/evidence; tenant security; notifications; Documentation Library recovery; responsive/accessibility; production operations; and deployed-SHA verification. Any excluded feature needs an explicit product decision.

## 2. Dependency graph

```mermaid
flowchart TD
 GOV[GOV-01 Repository reconciliation] --> API[API-01 Error contract and correlation]
 GOV --> IMP[IMP-01 Roster fixture corpus and parser acceptance]
 IMP --> REG[IMP-02 Shift-code registry integration]
 IMP --> IMG[IMP-03 Image and URL import]
 API --> SEC[SEC-01 Identity and tenant security]
 SEC --> SCH[SCH-01 Schedule persistence and recovery]
 SCH --> SHARE[SCH-02 Organization Schedule sharing]
 SEC --> CAL[CAL-01 Google Calendar recovery]
 SCH --> CAL
 CAL --> TXN[TXN-01 Give/Receive/Exchange lifecycle]
 SEC --> TXN
 TXN --> PAY[PAY-01 Shift Pay evidence and parity]
 API --> NOTIF[NOTIF-01 Notification operations]
 SEC --> NOTIF
 SEC --> DOC[DOC-01 Documentation Library recovery]
 SEC --> AI[AI-01 Secure assistant runtime]
 IMP --> AI
 GOV --> UX[UX-01 Responsive workspace and accessibility]
 API --> OPS[OPS-01 Production infrastructure]
 SEC --> OPS
 NOTIF --> OPS
 DOC --> OPS
 OPS --> REL[REL-01 Release and deployed-SHA verification]
 UX --> REL
 IMP --> REL
 SHARE --> REL
 CAL --> REL
 PAY --> REL
```

Independent packages may proceed in parallel after their prerequisites. GOV-01 establishes the baseline. API-01 and SEC-01 are shared foundations. Production operations and release remain last.

## 3. Work package registry

### GOV-01 — Repository reconciliation, governance, and source of truth
**Priority:** P0 · **Depends on:** none  
**Historical evidence (2026-12-05):** Main was `a5f0f647d3eef42c0385ad035393eb84895728cd`; PR #315, #316, #318 and #330 were merged; PR #317 was then open. The 337-ref count was historical on 2026-12-05. A 2026-12-06 inventory retrieved 353 refs and mapped PR-head associations; ancestry/file-level classification remains pending. See [complete branch reference inventory](governance/BRANCH_REFERENCE_INVENTORY_2026-12-06.md). Main branch protection remains disabled.

**Current reconciliation (2026-12-06):** PR #331 merged the GOV-01 documentation port; PR #335 refreshed the live index through PR #333. PR #336 then merged Request ID preservation across backend gateway transport failures at `416a34e04a231aba5789f529f6e1931edecc6bbc`. PR #339 merged Shift Pay calculation serialization at `f198ec44299f222cc3eb7659458106726320cc41`; PR #340 merged Shift Pay read/idempotency serialization at `0116d323887812f684a2a52b9d7dfd02d6810f4f`; PR #342 merged the no-inference roster parser fix at `919a370c6242eeda6ac71bb83a610709a459b3c4` with 13/13 exact-head workflows passing; the local-only Pages deployment and exact-SHA HTTP smoke test also passed. PR #334, #332 and #317 are closed without merge as superseded. The current repository has 362 branch refs and 342 PR records (338 targeted main): 295 main-target PRs merged, 42 closed without merge and 1 open (#341 documentation reconciliation). Branch-tip ancestry/file-level classification remains incomplete; no branch deletion is authorized. The live snapshot is maintained in [Master Work Index](REMAINING_WORK_INDEX.md).

**Tasks**
- [ ] Reconcile the API protocol and remaining work-package rows against current production `main` `919a370c6242eeda6ac71bb83a610709a459b3c4`. The canonical work index, dependency plan, branch inventory and selected documentation addenda are refreshed; PR #342's 13/13 exact-head and 11/11 post-merge workflows passed. The Pages URL and exact frontend SHA are verified in local-only mode; shared-backend production remains unconfigured.
- [ ] Complete row-by-row mapping of requirements → source → tests → migrations/API → acceptance evidence; flag missing, duplicate, superseded, and historical documents without deleting history. The Dec 5 addendum refreshes baseline and top-level evidence, not every legacy row.
- [x] Capture the historical 353 branch refs and associate exact branch names with PR heads/states in the point-in-time inventory. [ ] Refresh the inventory to 362 current refs and complete ancestry/file-level classification of every branch tip against current main; preserve refs and do not delete branches.
- [ ] Complete file-level classification of all branch refs after a fresh inventory; no branch deletion without explicit approval.
- [x] Reconcile the PR queue at the audited base: no PR was open on main before this audit. During the audit, #341 (documentation reconciliation) and #342 (roster parser safety fix) were opened; both are still open at this snapshot. PR #335 merged the GOV-01 refresh; #336 merged the next API-01 transport-correlation slice; #339/#340 merged Shift Pay membership-revocation serialization. PR #317/#332/#334 are closed as superseded. This does not close project work packages.
- [ ] Propose branch protection/rulesets: PR required, required checks, stale approval dismissal, conversation resolution, no force push. Apply only after owner approval.
- [ ] Maintain evidence ledger: baseline SHA, task ID, PR/head SHA, check IDs, reviews, merge SHA, post-merge checks.

**Acceptance:** no stale live counts/SHAs; all active requirements trace to evidence or an explicit blocker; every branch is classified or marked unknown; every PR has a refreshed dependency/check record; governance settings are not claimed enabled unless verified.

### API-01 — Shared API error contract and Request ID propagation
**Priority:** P0 · **Depends on:** GOV-01  
**Evidence/gap (rechecked on current `main` `0116d32`):** Laravel shared JSON envelope, bounded details, 5xx redaction, Request ID middleware and notification outbox correlation are present. PRs #306/#316/#318/#333 merged shared client correlation/error parsing, Laravel error-status tests and client transport-failure preservation. PR #336 extends Request ID preservation across backend gateway transport failures. Queue/scheduler/provider propagation and route-specific acceptance still need separate proof.

**Tasks**
- [ ] Complete the remaining route-by-route inventory for every Laravel API endpoint and Flutter API client; verify envelope and Request ID consistency.
- [x] Preserve the outbound Request ID in typed `network_error` exceptions for Documentation API and Shift Transaction API transport failures; regression tests cover GET/POST failures and verify no automatic retry (PR #333, merged at `88116d35c4351e4ce42eeb3452723767c19011ff`).
- [x] Merge shared request context/correlation for Schedule, Calendar Coordination and Grid Import Journal (PR #306).
- [x] Merge structured error preservation and Request ID parity for Organization Admin, Documentation, Shift Transaction and Web Push clients (PR #316; exact-head CI passed 29/29, retry helper skipped).
- [ ] Prove Request ID propagation through all jobs, scheduler, provider adapters, retry/dead-letter records, and safe user diagnostics; existing notification outbox/provider path is only partial proof.
- [x] Specify stable error codes, retryability, validation shape, bounded details and backward compatibility in the API error/correlation contract.
- [x] Cover global status normalization for 400/401/403/404/409/412/422/429/500/503, malformed/missing/oversized Request IDs, Retry-After preservation and 5xx redaction (PR #318).
- [ ] Add route-specific acceptance for controller error variants and complete queue/provider correlation.

**Acceptance:** one documented envelope for all APIs; no sensitive 5xx leakage; traceable Flutter → Laravel → queue/outbox → provider flow; exact-head and post-merge tests.

### SEC-01 — Identity lifecycle, tenant isolation, and authorization
**Priority:** P0 · **Depends on:** GOV-01, API-01  
**Evidence/gap (rechecked on current `main` `0116d32`):** Google ID-token verification and organization role guards exist. PR #325–#328 cover tenant settings, transaction participant/revocation and revoked-member Shift Pay access; PR #337 covers organization authorization/revocation serialization; #338 covers timezone/profile access; #339 covers Shift Pay calculation/revocation serialization; #340 covers monthly-statement and employment-profile read/idempotency serialization. Production OAuth lifecycle and exhaustive route-level IDOR/race coverage remain incomplete.

**Tasks**
- [ ] Create route-by-route access matrix for anonymous, owner, org owner/admin/staff, removed member, and cross-tenant users.
- [ ] Test IDOR across schedules, docs, sync runs, transactions, pay statements/exports, backups, and notification subscriptions.
- [ ] Test membership revocation/role change racing with in-flight requests and queued jobs.
- [ ] Complete account linking/collision/recovery, logout/session expiry, OAuth nonce/state/replay, audience/origin validation.
- [ ] Verify web/iOS/Android/desktop redirect and origin settings using controlled test accounts.
- [ ] Add abuse limits, audit events, safe logs, and security regression tests.

**Acceptance:** cross-user/tenant access denied on all protected routes; revocation deterministic; ordinary non-owner account flow works on claimed platforms; no secrets committed.

### IMP-01 — Evidence-backed roster fixture corpus and parser acceptance
**Priority:** P0 · **Depends on:** GOV-01  
**Evidence/gap (rechecked on current `main`):** Grid/vertical/monthly parsing, explicit reviewer orientation, source provenance, recoverable journal and shift-code registry are present. PR #255 covers X-OPD blank-column provenance (test-only); #309 registry integration; #310 vertical cropped-image layouts; #320 synthetic-XLSX client-flow test with mocked backend HTTP responses, journal read-back and Calendar preview; #322 OCR date-order diagnostics; #324 camera/gallery capture. Their exact-head PR workflows passed (PR #255 12/12, #309 14/14, #310 14/14, #320 14/14, #322 13/13, #324 13/13). Original X-OPD/PORTABLE/Clinic workbooks are not in the repository.

**Tasks**
- [ ] Build a permissioned, de-identified fixture corpus from real source workbooks; record hash, sheet, source range, and provenance.
- [ ] Cover horizontal, vertical, mixed, multi-sheet, merged cells, multi-row headers, blank spacer rows/columns, departments/groups, hidden rows/columns, formulas, irregular layouts.
- [ ] Cover Buddhist/Gregorian dates, year rollover, partial/cross-month/6+ month schedules, duplicates, missing/out-of-order/ambiguous dates, empty date columns.
- [ ] Assert provenance to workbook/sheet/cell/range for extracted shifts and diagnostics.
- [ ] Define confidence/review policy; ambiguous values require user confirmation.
- [ ] Run import → preview/edit → persist → reload → export/Calendar preview E2E; add performance/memory budgets.

**Acceptance:** every supported fixture has golden output and source-coordinate assertions; no date invention or blank-column loss; diagnostics never silently normalize anomalies. Real-source acceptance remains BLOCKED until source files are supplied.

### IMP-02 — Central shift-code registry integration
**Priority:** P1 · **Depends on:** IMP-01  
**Evidence/gap (rechecked 2026-12-05):** PR #295 added the source-backed registry and PR #309 connected it to roster parsing. Parser integration is mainline; full real-source alias/collision/department acceptance remains open.

**Tasks**
- [x] Merge source-backed registry (#295) and parser integration (#309).
- [ ] Define schema, locale aliases, department overrides, precedence, provenance, and versioning.
- [ ] Integrate as a hint/normalization layer; unknown codes remain visible and are never silently rejected or rewritten.
- [ ] Test collisions, aliases, unknown codes, localization, stale registry, and backward compatibility.

**Acceptance:** original raw code and provenance are retained; parser remains deterministic when registry is absent, stale, or conflicting.

### IMP-03 — Image/crop/camera/URL import coverage
**Priority:** P1 · **Depends on:** IMP-01; IMP-02 recommended  
**Evidence/gap (rechecked 2026-12-05):** PR #296 cropped screenshot import and PR #310 vertical cropped-layout support are merged. This is not universal OCR; rotated/skewed, multi-page, handwritten/printed, camera and arbitrary URL/Sheets acceptance remain separate.

**Tasks**
- [x] Merge cropped screenshot import (#296) and vertical cropped-layout support (#310).
- [ ] Review remaining OCR dependencies/licensing/privacy and publish the supported matrix.
- [ ] Define rotated/skewed, multi-page, low-resolution, multi-crop, horizontal/vertical/mixed and printed/handwritten support.
- [ ] Map crop coordinates back to original image provenance.
- [ ] Provide camera/gallery/file parity and user-controlled crop/rotate/deskew.
- [ ] Define OCR abstraction, offline behavior, language packs, retention, network fallback, and failure UX.
- [ ] Evaluate arbitrary URL and Sheets separately with SSRF controls and explicit ownership/access semantics.

**Acceptance:** published support matrix and golden image fixtures; uncertainty is visible/editable; no silent shift assignment; Sheets limitations accurately documented.

### SCH-01 — Canonical Schedule persistence, local migration, and offline recovery
**Priority:** P0 · **Depends on:** SEC-01  
**Evidence/gap:** Laravel owner-scoped Schedule API and revision CAS exist; automatic SharedPreferences migration was not confirmed; offline/cross-device recovery remains partial.

**Tasks**
- [ ] Define canonical schema/versioning and lossless local-to-Laravel migration.
- [ ] Implement migration preview, idempotent upload, resume, conflict report, and rollback/backup before local deletion.
- [ ] Complete offline draft/outbox, crash recovery, retries, conflict resolution, multi-device reconciliation.
- [ ] Define tombstones, delete semantics, revision/CAS and concurrent-editor policy.
- [ ] Verify Given/Received/Cancelled/user overrides survive import, save, reload, and Calendar resync.

**Acceptance:** one-time migration with counts/checksums and idempotent retry; concurrent edits never silently overwrite; offline drafts recover; overrides persist.

### SCH-02 — Organization-wide Schedule sharing
**Priority:** P1 · **Depends on:** SCH-01, SEC-01  
**Evidence/gap:** organization APIs exist, but Schedule storage remains owner-scoped; earlier sharing proposals are not implemented shared Schedule semantics.

**Tasks**
- [ ] Decide organization-owned vs user-owned shared projection, source of truth, membership lifecycle, roles, visibility, and audit.
- [ ] Define concurrent-edit merge/conflict and ownership-transfer policy.
- [ ] Implement API/migrations/invitations/member access/revocation/audit/export.
- [ ] Test removal, role downgrade, org deletion, and offline stale clients.

**Acceptance:** contract and behavior match; revoked members lose access; edits/ownership transitions are deterministic and audited.

### CAL-01 — Google Calendar provider recovery and live acceptance
**Priority:** P0 · **Depends on:** SEC-01, SCH-01  
**Evidence/gap:** ETag/If-Match, stable sync IDs, backend lease/ledger, retry/reconciliation, and provider gateway exist. Laravel coordinates; Flutter performs provider writes.

**Tasks**
- [ ] Test create/update/delete with live controlled accounts and provider read-back Event ID.
- [ ] Add incremental sync token persistence and HTTP 410 full-resync recovery.
- [ ] Test ambiguous timeout-after-success, duplicate delivery, lease expiry, cross-device resume, and two-client contention.
- [ ] Test ETag 412 conflicts and stale update/delete protection.
- [ ] Test timezones, DST, all-day, recurring events, event moves, permission loss, expired OAuth.
- [ ] Verify Given/Received/Exchange/Cancelled/override state and colors survive resync; distinguish Drive backup from Calendar sync.

**Acceptance:** provider read-back confirms every operation; no duplicates/stale overwrite; 410/412/timeout/auth recovery is deterministic; live evidence recorded.

### TXN-01 — Give / Receive / Exchange transaction lifecycle
**Priority:** P0 · **Depends on:** SEC-01, CAL-01  
**Evidence/gap:** APIs, approvals/history, transfer legs, Calendar verifier, fulfillment matcher, and replay/idempotency foundations exist.

**Tasks**
- [ ] Specify state machine for Give, Receive, Exchange, exchange-back, cancel, reject, expiry, and multi-leg transfers.
- [ ] Test consent/approval transitions, simultaneous approval, duplicate/replayed requests.
- [ ] Verify event create/update/read-back and later deletion/ETag conflicts for each leg.
- [ ] Separate requested/approved/assigned/scheduled/fulfilled; ledger/event edit alone never proves fulfillment.
- [ ] Add real two-account E2E and process interruption recovery.
- [ ] Complete structured errors/correlation through API-01.

**Acceptance:** full lifecycle/concurrency matrix passes; no participant impersonation or duplicate legs; fulfillment requires independent evidence.

### PAY-01 — Shift Pay policy, evidence, and statement parity
**Priority:** P1 · **Depends on:** TXN-01, SEC-01  
**Evidence/gap:** Personal/Organization/Hybrid modes, snapshots/corrections/statements, and PHP/Dart parity foundations exist; employer policy is incomplete.

**Tasks**
- [ ] Obtain authoritative rates and rules for role/department, shift, breaks, overtime, holidays, night/weekend, partial-month salary, rounding, effective dates.
- [ ] Complete PHP/Dart parity for edge cases, timezone/DST, negative adjustments, partial/zero duration.
- [ ] Require verified fulfillment before payable statements; distinguish cancelled/given/received/overridden.
- [ ] Test retroactive policy, immutable snapshots, corrections, approvals, exports, audit.
- [ ] Add tenant and production DB concurrency tests.

**Acceptance:** Dart/PHP match on authoritative fixtures; statement totals reconcile to per-shift evidence and policy version. Employer-specific rules remain blocked until approved; no invented defaults.

### NOTIF-01 — Web Push and notification operations
**Priority:** P1 · **Depends on:** API-01, SEC-01, OPS-01  
**Evidence/gap:** subscription API, VAPID sender, transactional outbox, worker, retry/dead-letter and scheduler command exist; production runtime/device delivery is unverified.

**Tasks**
- [ ] Provision/rotate VAPID secrets via secret manager.
- [ ] Deploy scheduler/worker with overlap protection, metrics, retry/dead-letter replay and alerts.
- [ ] Test closed-tab browser/device delivery, throttling, expired endpoints, concurrent workers.
- [ ] Add preferences, reminders, delivery history, unsubscribe and endpoint cleanup.
- [ ] Treat native local/background notification support as a separate scope.

**Acceptance:** delivery/retry/dead-letter/expiry outcomes observable; no duplicate sends; secrets never logged or committed.

### DOC-01 — Documentation Library lifecycle and disaster recovery
**Priority:** P1 · **Depends on:** SEC-01, API-01  
**Evidence/gap:** safe Markdown preview, revisions, audit, folders, backup/restore exist (#257–#261).

**Tasks**
- [ ] Define CommonMark/GFM matrix; test HTML, links, images, URL schemes, embeds, large payloads.
- [ ] Complete offline drafts and three-way conflict resolution.
- [ ] Add staged restore preview, dry-run validation, partial-failure report and rollback.
- [ ] Add chunked large backups, integrity manifest, retention/deletion and scheduled external backup.
- [ ] Restore to clean environment and verify metadata, hierarchy, revisions, permissions and audit.
- [ ] Scope collaboration/locking only if approved.

**Acceptance:** restore preview and integrity checks precede mutation; offline conflicts never silently overwrite; clean-environment restore drill has RPO/RTO evidence.

### AI-01 — Secure assistant and grounded roster analysis
**Priority:** P2 · **Depends on:** SEC-01, API-01, IMP-01  
**Evidence/gap:** local deterministic assistant/analyzer exists; live provider runtime and grounded external retrieval are not production-ready.

**Tasks**
- [ ] Select provider, server-side secret custody, quotas and tenant billing boundary.
- [ ] Define consent, minimization, redaction, retention/deletion and opt-out.
- [ ] Treat workbook/URL/document/OCR content as untrusted; test prompt injection.
- [ ] Ground claims in parser evidence/source coordinates/citations; distinguish fact from suggestion.
- [ ] Add rate limits, timeouts, quota handling, fallback and adversarial tests.

**Acceptance:** no provider secret in clients; no authorization bypass or execution of imported instructions; every roster claim is traceable and uncertainty explicit.

### UX-01 — Adaptive workspace, accessibility, and platform acceptance
**Priority:** P1 · **Depends on:** GOV-01  
**Evidence/gap (rechecked 2026-12-05):** #299 app bar, #300 focus mode, #301 roster table workspace, #302 persisted resizing, #303 adaptive monthly toolbar, and #314 compact spacing are merged. This completes those implementation slices, not the broader accessibility, performance, localization, device and production acceptance.

**Tasks**
- [x] Merge #298 navigation and #300 focus mode after the core platform gate passed.
- [ ] Complete exact-head CI for rebased #299, #301–#304; do not merge until checks and reviews are complete.
- [ ] Re-run exact-head CI and reviews after each rebase; no pending/cancelled Xcode result counts as pass.
- [ ] Test keyboard-only, focus order, screen readers, contrast, text scaling, touch targets, Thai localization, reduced motion.
- [ ] Test large rosters, frozen columns, resize/zoom persistence, orientation, browser zoom, phones/tablets/desktop/window resize.
- [ ] Capture reproducible screenshots and performance baselines; provide non-drag resize alternatives.

**Acceptance:** workspace matrix passes on claimed devices/sizes; no business logic change; all PR checks/reviews are green on exact heads.

### OPS-01 — Production infrastructure, secrets, observability, and recovery
**Priority:** P0 · **Depends on:** API-01, SEC-01; final readiness also requires NOTIF-01 and DOC-01  
**Evidence/gap:** deployment guide exists, but host/origin/secrets/restore drill/deployed SHA are unverified.

**Tasks**
- [ ] Select hosting, HTTPS domain, frontend origin, CORS, API URL and topology.
- [ ] Select production DB engine/version and test migrations, locking, backup/restore against it.
- [ ] Provision APP_KEY, DB, OAuth, VAPID, storage and signing material via secret manager.
- [ ] Configure workers, scheduler, process supervision, health/readiness, monitoring, logs, alerts, retention.
- [ ] Define encrypted backups, offsite retention, RPO/RTO, restore drills, rollback and incident response.
- [ ] Verify HTTPS, rate limits, headers, CORS, OAuth and error redaction; document operations ownership.

**Acceptance:** staging mirrors production and passes migration/restore; health/queue/scheduler/provider monitoring works; secrets external; rollback rehearsed without data loss.

### REL-01 — Release and deployed-SHA verification
**Priority:** P0 · **Depends on:** accepted release-scope P0/P1 packages and OPS-01

**Tasks**
- [ ] Define release SHA, build provenance, SBOM/security, signed artifacts and platform support matrix.
- [ ] Run clean-install, sign-in, import, schedule, Calendar, transactions, pay, notifications, docs, backup/restore and upgrade smoke tests.
- [ ] Require all applicable platform builds; distinguish runner allocation cancellation from build result.
- [ ] Deploy backend/frontend with approved configuration.
- [ ] Verify deployed SHAs, migrations, health, OAuth, provider read-back, notification delivery, backup and rollback.
- [ ] Publish release notes, limitations, support/runbook and evidence links.

**Acceptance:** deployed backend/frontend SHAs match approved candidate; post-deploy smoke and restore/rollback evidence recorded; no production-ready claim without live proof.

## 4. Current PR dependency handling (rechecked 2026-12-05)

- PR #315 (GOV-01 live work-index refresh) merged at `955939a242289cdc99c1a7eeb47afa0e58d65e09`.
- PR #316 (API-01 Flutter client correlation and structured-error parity) merged at `5070763299338e268a5a27807f0e506654788564` after 29/29 exact-head check runs succeeded; one retry helper check was skipped because no retry was needed.
- PR #318 (Laravel API error-envelope status/Request ID tests) merged at its historical merge SHA `fcc8c390235420b73cf0e7b732be9adfbc7ff25c` after 12/13 exact-head check runs succeeded; one retry helper was skipped. PR #330 is the later code baseline.
- PR #306 is merged and supplies shared Schedule/Calendar/Grid Import Journal request correlation.
- PR #307 was closed without merge as a duplicate after its distinct helper was ported into the API-01 implementation; do not reopen it without identifying unique missing code.
- PR #317 was closed as superseded after its five documentation files were ported and merged through PR #331 on current main. PR #333 merged the API-01 transport-failure correlation slice at `88116d35c4351e4ce42eeb3452723767c19011ff`.
- PRs #299–#303 are merged to main; PR #304's compact-spacing implementation was carried into #314, which is also merged. The corresponding UX implementation slices are mainline, but accessibility, device, performance and release acceptance remain open.
- The 337-ref branch inventory is a historical 2026-12-05 count only. Re-fetch and classify current branch tips; do not delete or force-update unclassified refs.
- Merge gate: no Draft merge; no merge with pending/queued/in-progress/failed/cancelled/skipped/missing/unknown applicable checks; reviews and conversations must be resolved; post-merge checks must be fetched for exact merge SHA.

## 5. External inputs and owner decisions

| External input / decision | Required by | Why |
|---|---|---|
| Original approved X-OPD, PORTABLE, Clinic workbooks and de-identification permission | IMP-01, AI-01 | Real parser acceptance and privacy-safe corpus |
| Google OAuth client IDs, origins, redirects, consent setup, controlled accounts | SEC-01, CAL-01, OPS-01 | Live auth/provider acceptance |
| Organization Schedule ownership/sharing policy | SCH-02 | Source of truth, visibility, conflict semantics |
| Employer-approved pay policy | PAY-01 | Correct pay calculations |
| Production host/domain/API origin and database selection | OPS-01 | Production deployment |
| APP_KEY, DB/OAuth/VAPID/storage secrets | OPS-01, NOTIF-01 | Secret manager provisioning |
| Platform signing/provisioning credentials and distribution target | UX-01, REL-01 | Signed release acceptance |
| Backup retention, RPO/RTO, incident owner | DOC-01, OPS-01, REL-01 | Disaster recovery readiness |

## 6. Execution order

1. GOV-01: refresh source-of-truth docs, branch classification, PR dependency ledger, governance proposal.
2. API-01 + SEC-01: shared error contract and authorization matrix; parallelize safe independent work.
3. IMP-01 + UX-01 + DOC-01: fixture-driven parser acceptance, existing workspace PR chain, Documentation Library recovery.
4. SCH-01 → SCH-02: canonical persistence and migration before organization sharing.
5. CAL-01 → TXN-01 → PAY-01: prove provider recovery, then transaction fulfillment, then pay statements.
6. NOTIF-01 + AI-01: only after identity/API boundaries are verified.
7. OPS-01 → REL-01: production configuration and release evidence last.

## 7. Status vocabulary

- **NOT STARTED:** no implementation evidence.
- **IN PROGRESS:** implementation exists; acceptance incomplete.
- **BLOCKED — EXTERNAL:** needs owner-controlled input/environment.
- **BLOCKED — DEPENDENCY:** prerequisite is not accepted.
- **READY FOR REVIEW:** implementation evidence complete; exact-head CI/review remains.
- **ACCEPTED:** package-specific evidence exists on merged main SHA.
- **DEFERRED / NOT IN SCOPE:** explicit product decision with rationale.

Never convert unknown to accepted. Update the registry only after reading back merged source and tests.

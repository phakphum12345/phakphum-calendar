# Runtime and deployment topology

## Runtime boundaries

- Flutter is the user-facing application and keeps local-first roster workflows
  available when remote services are not configured.
- Laravel is the shared authenticated API for organization, shift transaction,
  shift-pay, documentation, notification and other shared-state capabilities.
- Google Calendar, Drive and Sheets are external provider integrations. OAuth
  grants must remain scoped to the operation being performed.
- Optional AI/retrieval providers must not be required for deterministic core
  roster and transaction workflows.
- GitHub Pages is a possible Web/PWA publication target; CI build success is
  distinct from publication and deployed-SHA verification.

## Current verified delivery state

- Main SHA `568dc004229257ca4e446881395b0b69fcf33f7e` includes PR #282. On this exact merge SHA, Laravel Backend CI and Dependency Security passed; Auto Detect CI and Cross-platform Runtime were still running at the latest inspection.
- The earlier full-platform Final Gate on `7313034d8dfa8351c27e92e0345a1571c7e1d315` passed its CI gate, but Pages publication was skipped because the HTTPS backend origin guard was not satisfied. That result is historical and is not evidence for the current main SHA.
- Main Windows workflow completed with static analysis and Flutter tests
  passing; the release build/package/upload steps were skipped by the backend
  guard. Android and Linux release artifacts were also recorded as skipped by
  the Final Gate.
- PR #276's previous head `7ae07c2a4c5538d4bf696a990ac525155195dbf5` produced an unsigned iOS artifact after Xcode toolchain verification, app build, bundle verification and upload. That artifact is historical only. Its current exact head is `a527238afd25c1149d2c3289b81ac649a8f411ff`; its new Xcode run is queued/in progress and must pass again. PR #283's current exact head `a4001ed23b0483fcddcb46d9f4b4a91189f3f620` adds native macOS OAuth configuration and also requires a successful exact-head Xcode build.
- No current-main macOS Xcode build, signed platform release, production Laravel deployment or deployed SHA has been verified.

## Local-only Web publication mode

PR #286 introduces an explicitly labelled GitHub Pages publication mode for
repositories that do not yet have an HTTPS shared-backend origin:

- When `ORGANIZATION_API_BASE_URL` is empty, the Web app keeps Schedule and
  settings in the browser's local SharedPreferences storage.
- If `SHIFT_PAY_API_BASE_URL` is also empty, the publication is **local-only**:
  organization membership, shift transactions, shift-pay records, work
  confirmations, statements, Documentation API, and Web Push delivery are
  unavailable.
- If `SHIFT_PAY_API_BASE_URL` contains a valid HTTPS origin while
  `ORGANIZATION_API_BASE_URL` is empty, the app runs in **local-schedules +
  Shift Pay backend** mode. Compensation profiles/rules, work confirmations,
  snapshots, estimates and statements use Laravel; Schedule data remains
  local. The UI banner identifies this split explicitly.
- When `ORGANIZATION_API_BASE_URL` contains a valid HTTPS origin, the Pages
  workflow publishes in **shared-backend** mode. Shift Pay uses the dedicated
  origin when set, otherwise it reuses the organization origin.
- Local Schedule data is not migrated by enabling either backend origin; only
  the organization origin changes Schedule repository selection. The existing
  Schedule migration gate still applies before setting it.
- Google provider integrations still require their own valid OAuth
  configuration and consent.
- When `ORGANIZATION_API_BASE_URL` contains a valid HTTPS origin, the Pages
  workflow publishes in **shared-backend** mode and verifies the deployed
  commit through `deployment.json` and an HTTP smoke test.
- Local-only publication is a usable personal Web app, not evidence of
  production multi-user readiness or a deployed Laravel backend.

This behavior is proposed in PR #286. It becomes verified only after the
exact-head CI, merge, Pages deployment and post-deploy SHA check succeed.

## Environment and ownership matrix

For development, CI, staging and production, record:

| Boundary | Required configuration/evidence | Current status |
| --- | --- | --- |
| Flutter API origin | `ORGANIZATION_API_BASE_URL`, HTTPS outside loopback | No production HTTPS origin verified; CI release guards remain closed |
| Shift Pay API origin | `SHIFT_PAY_API_BASE_URL`, HTTPS outside loopback | Separate compensation-only origin supported by the Flutter Web build; no production HTTPS origin verified |
| Google OAuth | Web/server client IDs, authorized origins and redirect URIs | Code and CI configuration exist; production origins and ordinary-user acceptance remain owner-controlled |
| Web Push | Public VAPID key in Web build; private VAPID key only on backend | Client foundation exists; production key provisioning and real delivery remain unverified |
| Laravel runtime | Hosting target, PHP/runtime version, database, `APP_KEY`, migrations, scheduler, queue worker, health checks | CI exists; no production deployment workflow/target verified |
| Storage and recovery | Database backup, restore, retention and disaster-recovery evidence | Application backup foundations exist; whole-backend production drill remains pending |
| Web publication | Pages environment, deploy permissions, public URL, deployed SHA and post-deploy smoke test | PR #286 proposes verified local-only publication without backend; shared-backend publication still requires HTTPS origin; deployment not yet verified |
| Desktop/mobile distribution | Signing credentials, package provenance, checksums and clean-device installation | Unsigned/internal artifacts only; distribution not established |
| Operations | Secret ownership, monitoring, alerts, quotas, incident and rollback runbooks | Runbook foundations exist; production operations are not verified |

## Deployment policy

Prefer existing infrastructure and deterministic local capability. No paid
provider, hosting, database, search service or plan upgrade is implied. Do not
create paid resources or change account plans without explicit approval.

Do not invent production endpoints or use placeholder URLs to satisfy CI
guards. Production configuration must identify the owner, secret source,
storage, logging, quotas and rollback plan. Record the deployed artifact, exact
source SHA, environment, public URL, health response, smoke-test result and
rollback target after every deployment.

Never log OAuth tokens, VAPID private keys, database credentials, private roster
content or raw provider payloads containing personal data.

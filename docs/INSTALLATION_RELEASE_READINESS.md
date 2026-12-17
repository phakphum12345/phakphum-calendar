# Installation and Release Readiness

> **Historical audit snapshot — 2026-12-02; not current release status.** Its main SHA and queued PR references are historical. Use [REMAINING_WORK_INDEX.md](REMAINING_WORK_INDEX.md) for the live 2026-12-17 project baseline. Build workflows and CI artifacts do not establish production installability; re-check exact current main, deployed SHA, signing, and clean-device acceptance before release decisions.

- Audit date: 2026-12-02
- Latest inspected main SHA: `568dc004229257ca4e446881395b0b69fcf33f7e` (PR #282).
- This document distinguishes build artifacts from genuinely installable releases.

## 1. Current support evidence

The repository has build workflows for Web, Windows, Android, iOS, Linux, and recently isolated macOS Xcode work. The existence of a workflow is not proof of a production-signed installer or complete user journey.

| Platform | Latest verified evidence | Production installability | Remaining work |
|---|---|---|---|
| Web / PWA | Previous full-platform main SHA `7313034d8dfa8351c27e92e0345a1571c7e1d315`: Flutter Web build passed; Pages deployment and deployed-SHA verification were skipped by the backend guard | Not published/verified | Configure HTTPS API origin, enable deployment, verify deployed SHA, OAuth origin/redirect, PWA install/update |
| Windows x64 | Previous full-platform main quality, analysis and tests passed; production release build/package/upload were skipped by the backend guard | No production artifact verified | Configure HTTPS API origin, produce artifact, clean-machine install, dependencies, version/checksum, supported auth flow |
| Android | Previous full-platform main workflow passed; Final Gate recorded production artifact as skipped by the backend guard | No production artifact verified | Configure release signing, enable artifact gate, checksum, clean-device install, auth test |
| iOS | PR #276 previous head `7ae07c2a4c5538d4bf696a990ac525155195dbf5`: Xcode toolchain, unsigned app build, bundle verification, packaging and artifact upload passed. That is historical evidence only. After PR #282 merged, PR #276 was synchronized to exact head `a527238afd25c1149d2c3289b81ac649a8f411ff`; its new Xcode run and platform checks are queued/in progress and must pass again. PR #283 adds native macOS Google OAuth wiring at exact head `a4001ed23b0483fcddcb46d9f4b4a91189f3f620`; its macOS Xcode build is also pending. | Unsigned artifact only; not installable by ordinary users | Apple signing certificate, provisioning/distribution profile, bundle ID, real-device install |
| Linux x64 | Previous full-platform main build workflow passed; production artifact was skipped by the backend guard | Build evidence only | Enable release artifact gate, runtime dependencies, package/install/uninstall guide, OAuth flow, clean-machine test |
| macOS | PR #283 exact head `a4001ed23b0483fcddcb46d9f4b4a91189f3f620` has a queued macOS Xcode job; no current-main Xcode build evidence | Not established | Complete exact-head Xcode build, signing identity, notarization/distribution decision, install test |

## CI gate findings and owner-controlled configuration (2026-12-02)

- The Windows release workflow and Pages deployment workflow read the repository
  variable `ORGANIZATION_API_BASE_URL` and require an HTTPS value. When it is
  missing or not HTTPS, production release packaging and Pages publication are
  deliberately skipped. A successful parent workflow is not deployment proof.
- The variable must point to the real, owner-controlled Laravel API deployment.
  Do not set a placeholder URL to make the guard pass.
- The Web build also reads `WEB_PUSH_VAPID_PUBLIC_KEY`; Google server-side OAuth
  uses the `GOOGLE_SERVER_CLIENT_ID` Actions secret. These values must match
  the deployed backend and OAuth configuration.
- The VAPID private key, database credentials, Laravel application key and
  other backend secrets belong only in the backend's secret manager. Never put
  them in Flutter build variables, source files, artifacts or this repository.
- The repository currently has Laravel CI but no Laravel production deployment
  workflow. Backend hosting, database provisioning/migrations, scheduler,
  queue worker, health checks, backup/restore and rollback need a selected
  deployment target and owner-controlled credentials.
- PR #276's previous head proves an unsigned iOS build only; the current PR head has not yet completed Xcode after the main update. It does not prove
  signed distribution, a real-device install, or an iOS release from main.

## 2. Android release requirements

- Store keystore and passwords only in protected GitHub Secrets or an approved signing system.
- Never commit keystore files or passwords.
- Verify application ID, version code/name, manifest permissions, deep links, and OAuth certificate fingerprints.
- Produce a release-signed APK/AAB as intended by distribution channel.
- Generate SHA-256 checksums and publish provenance/release notes.
- Install on a clean supported Android device and complete first-run, login, roster, shift-pay, report, update, and uninstall/reinstall tests.

## 3. iOS release requirements

- Configure Apple Developer team, bundle identifier, signing certificate, provisioning profile, and distribution method.
- Store credentials through protected CI secrets or an approved signing service.
- Produce a signed IPA/archive for the chosen distribution route.
- Verify URL schemes and Google OAuth client configuration.
- Install on a real supported iPhone/iPad using the intended distribution channel.
- Verify app update, data persistence, sign-in, and permissions.
- An unsigned IPA must always be labelled as a build artifact, not an installable release.

## 4. Windows and Linux

- Package all required Flutter/native runtime dependencies.
- Include version, architecture, checksum, release notes, and installation/uninstall instructions.
- Test on a clean machine without Flutter SDK or developer tools installed.
- Verify data storage path, permissions, upgrade behavior, and backup/restore.
- Do not advertise Google-connected functionality on a platform until its OAuth lifecycle passes.

## 5. Web/PWA

- Confirm the Pages deployment job actually ran and succeeded.
- Publish a deployment metadata file that records the exact source SHA and release version.
- Run HTTP smoke checks against the public site after deployment.
- Verify Flutter base path, service worker/cache update, offline fallback, and deep links.
- Configure Google OAuth authorized origin and redirect URI to the exact production URL.
- Ensure the final gate depends on successful deployment and post-deployment verification, not merely a successful build parent workflow.

## 6. macOS decision

Choose one explicit support statement:
- supported and distributed (requires signing/notarization and install verification);
- build-only/internal testing; or
- not supported for this release.

Do not advertise macOS as generally installable based only on Xcode build success or ad-hoc artifacts.

## 7. Release checklist

- [ ] Exact source SHA identified.
- [ ] Required CI checks pass on that SHA.
- [ ] Artifact name, version, architecture, and checksum verified.
- [ ] Signing identity/provenance verified where required.
- [ ] Clean installation and first-run test passed.
- [ ] Google auth test passed with a non-tester account where advertised.
- [ ] Personal mode and shift-pay journey passed.
- [ ] Upgrade and persistence behavior passed.
- [ ] Release notes and user guide updated.
- [ ] Deployment SHA verified for Web.
- [ ] No secrets included in source or artifacts.

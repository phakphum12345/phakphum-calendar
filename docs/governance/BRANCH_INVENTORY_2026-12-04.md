# Branch Inventory and Reconciliation — 2026-12-04

**Repository:** `phakphum12345/phakphum-calendar`  
**Main baseline:** `588a97e96ca8949963942f46106136b286f0e0ac`  
**Inventory method:** GitHub branches API, pages 1–4, 100 entries per page. The next page was empty in the preceding audit.  
**Total branch refs returned:** 325

## Classification summary

| Classification | Count | Meaning |
|---|---:|---|
| Open PR head | 9 | Current head branch of one open PR; inspect through that PR's dependency/check record. |
| Main | 1 | Production branch baseline. |
| Selected orphan review | 16 | Compared against main for a high-impact sample; detailed results below. |
| Merged PR head | 3 | PR #294 (`80a151f`), #298 (`594d278`), and #300 (`588a97e`) merged; source refs retained for audit. |
| Closed PR head (duplicate, no merge) | 1 | PR #307 closed as duplicate; no code merged. |
| Not file-reviewed | 295 | Inventory only; do not infer stale, safe to delete, merged, or complete. |

The selected orphan sample is risk-based, not an exhaustive review of every non-PR branch. All 325 refs are listed below with exact observed SHA. No branch is deleted or rewritten by this inventory.

## Selected orphan comparison results

The branch SHA column is refreshed to the current branch refs. Ahead/behind figures in the selected sample below were measured against the prior main baseline `80a151f110dc5fe5e0fbca8a39b07cce2d3d02c7`; refresh those comparisons before using them for merge or deletion decisions.

| Branch | Comparison / observed diff | Disposition |
|---|---|---|
| `feat/adaptive-monthly-roster-reader` | 34 ahead / 1,082 behind; parser/controller/sheets/timeline tests | Sampled parser file is much older/smaller than main (13 KB vs 56 KB); no port. Branch is heavily stale. |
| `feat/ai-roster-import-support` | 13 ahead / 1,249 behind; app controller and app shell | Sampled app-shell file is older/smaller than main; no port. Branch is heavily stale. |
| `feat/universal-roster-axis-parser-2026-11-27` | 41 ahead / 701 behind; adds vertical parser and axis mapping | Axis mapping file matches main; sampled vertical parser is older/smaller than main. Do not port wholesale; verify remaining tests only if gap found. |
| `feat/api-normalized-error-envelope` | 25 ahead / 18 behind; middleware/bootstrap/client-error tests | Sampled Request ID middleware matches main exactly; likely superseded. Bootstrap integration is centralized in main. |
| `fix/api-error-request-id-body` | 2 ahead / 24 behind; bootstrap and API tests | Branch has inline response normalization; main has centralized, more complete AttachRequestId::normalizeApiError. Superseded in sampled path. |
| `fix/transaction-api-structured-errors-rebased` | 9 ahead / 16 behind; transaction API client/tests | Sampled client file matches main exactly; no port from this path. |
| `feat/notification-outbox-request-correlation-2026-12-02` | 15 ahead / 17 behind; outbox migration/service/worker/web-push tests | Sampled migration and service files match main exactly; no port from these paths. |
| `fix/shift-pay-half-up-rounding-parity` | 13 ahead / 15 behind; calculator and tests | Sampled Dart calculator and test files match main exactly; no port from these paths. |
| `feat/shift-pay-fulfillment-evidence-20261129` | 6 ahead / 60 behind; evidence service/statement builder/tests | Sampled fulfillment evidence service matches main exactly; no port from this path. |
| `test/schedule-protocol-v1-restart-recovery-20261130` | 1 ahead / 34 behind; journal/repository restart tests | Sampled journal test matches main exactly; no port from this path. |
| `work/security-tenant-acceptance-2026-11-29` | 4 ahead / 48 behind; security-related PHP tests and encryptor | Sampled employment-profile test matches main. The differing ShiftWorkConfirmation test on this branch is an older fixture/helper variant; main has a newer future-date helper and an additional self-service statement scope/IDOR test. No branch-only security test should be ported from this stale branch. |
| `repair/roster-xopd-fidelity-clean-20261201` | 1 ahead / 35 behind; parser regression test candidate | Monthly parser test blob matches main exactly; duplicate test branch points to same commit. No cherry-pick warranted. |
| `feat/google-oauth-app-managed-setup-20261128` | 7 ahead / 71 behind; OAuth UX/docs/tests | Sampled auth service and app-shell files are older than main; no port from sampled paths. |
| `docs/backend-production-readiness-reconcile` | 8 ahead / 4 behind; production deployment docs | Sampled production deployment guide matches main exactly; no port from this path. |
| `feat/organization-schedule-sharing-contract` | 3 ahead / 4 behind; adds ADR only | ADR is actually a read-only roster-import scope clarification and explicitly disallows organization Schedule write/store; not a sharing contract. PR #294 already addresses read-only import scope. Do not port as SCH-02 design. |
| `feat/canonical-schedule-backup-artifacts` | 4 ahead / 3 behind; backup service and workspace/test changes | Sampled canonical backup service matches main exactly; no port from this path. |

### Specific duplicate-content check

The `test/monthly_roster_section_parser_test.dart` blob SHA on `repair/roster-xopd-fidelity-clean-20261201` equals the same file's blob SHA on `main` (`889c32899018f8b735961ef2d15878b997457504`). Therefore that file itself does not contain unique content at this snapshot, despite the branch-level compare summary. The duplicate branch `test/roster-xopd-header-fidelity-2026-11-30` points to the same branch commit SHA. No test cherry-pick is warranted based only on this evidence.

## Complete branch refs

| Branch | Observed SHA | Classification |
|---|---|---|
| `Feat/rebase-line-merge` | `a857cebb79c02a2f22abe2ce3dec551154744624` | NOT FILE-REVIEWED |
| `automation/composer-security-refresh-20261120` | `7116531fd6b42814c0f251fc54c8d7d7e1f9ff46` | NOT FILE-REVIEWED |
| `chore/auto-generate-diskpath-md` | `4ca9a98cb45a8b87db2952ea4729fda6495658a5` | NOT FILE-REVIEWED |
| `chore/dart-format-baseline` | `24d8f7cb37b6c01e9b63d0b5ae131401fa288722` | NOT FILE-REVIEWED |
| `chore/dart-format-batch-01` | `dd4a9197f11da4b071451a3a025e3b47cc754df3` | NOT FILE-REVIEWED |
| `chore/dependency-quality-baseline` | `cc87159866cc8e6c258fc8a823e02570b43f3b68` | NOT FILE-REVIEWED |
| `chore/diskpath-canonical-manifest` | `e35ae786e65f38dd8222e60fe782e7be00ca8bdc` | NOT FILE-REVIEWED |
| `chore/diskpath-canonical-manifest-1` | `0a8be2c50171c2d8ea26d8d9cda56dc3f5b25bbe` | NOT FILE-REVIEWED |
| `chore/diskpath-canonical-manifest-2` | `7121d625c4da787c5bef92e24f0111b075e496d5` | NOT FILE-REVIEWED |
| `chore/diskpath-canonical-manifest-3` | `d917146abd70325680363095a1e9264784d5d596` | NOT FILE-REVIEWED |
| `chore/diskpath-canonical-manifest-4` | `6ed99f2e3d069895ba4a025d767a24377ae0220e` | NOT FILE-REVIEWED |
| `chore/enable-composer-dependency-updates-20261120-v2` | `6224149ac9233049a3a4144f39d99ebc3573bba7` | NOT FILE-REVIEWED |
| `chore/enable-composer-dependency-updates-20261120` | `5ef109d214f21ee0d9b970f12b5dd575f0c216d1` | NOT FILE-REVIEWED |
| `chore/pin-flutter-3-44-0` | `0db37cb768e8d37d715b15edca9fb982b34b18fc` | NOT FILE-REVIEWED |
| `chore/self-hosted-windows-runner` | `08328f92748cc3ab19dd359179ff1f0e834d751c` | NOT FILE-REVIEWED |
| `ci/independent-ios-xcode-20261124` | `768609fd96bf63573b757ce0689eb182760f808d` | NOT FILE-REVIEWED |
| `ci/independent-macos-xcode-20261124` | `c50c82a3c7c25d427ac81cddd280a43950e48dd5` | NOT FILE-REVIEWED |
| `ci/independent-xcode-builds-mainline-20261124` | `f925186f24b15ab06cbfcb87b2333eba6f670dd0` | NOT FILE-REVIEWED |
| `ci/laravel-mysql-compatibility` | `0aca41acaf8954c1336fae15311d608daa8c3ef6` | NOT FILE-REVIEWED |
| `ci/required-pr-gate-20261116` | `68129ef63820a38d81fb5bf36b2e39bdaa8abc03` | NOT FILE-REVIEWED |
| `ci/skip-release-when-backend-unconfigured-20261128` | `39a667afb24c15cfdd7e99723e5976d88219ecaa` | NOT FILE-REVIEWED |
| `codex/ai-support-chat-ui` | `cf899086f2d56c667824e6420760da6292c4fee7` | NOT FILE-REVIEWED |
| `codex/ai-support-roster-paste-analysis` | `d5518ea40266644121347234307960b21a91a2dd` | NOT FILE-REVIEWED |
| `codex/app-shell-ux-redesign-plan` | `ffa81da1dd279a7cdc949b15efb80fb105f4b21c` | NOT FILE-REVIEWED |
| `codex/compact-mobile-navigation` | `3f3b588e66b1f7b44a7223a9e7d6d71ea6faf7fb` | NOT FILE-REVIEWED |
| `codex/configurable-break-relief-shift-rules` | `51d653acd7dab721beb9aaea8e63c4bec3e93b8d` | NOT FILE-REVIEWED |
| `codex/harden-diskpath-workflow-20261019` | `96ee8502a9c4e8641493bc3b16ebb647a6a5ad82` | NOT FILE-REVIEWED |
| `codex/hybrid-roster-ai-analyzer` | `75e8dfa18b9bee11002f83d0bd9ece5e00dab84a` | NOT FILE-REVIEWED |
| `codex/pages-deploy-workflow` | `1b9c0694e9d4aff72d846dabb54fdf59ec990b27` | NOT FILE-REVIEWED |
| `codex/pages-deploy-workflow-clean` | `d044cd24164a36e79bd37a1e940fdecdcfa278be` | NOT FILE-REVIEWED |
| `codex/roster-global-knowledge-foundation` | `53120e902255f327e9094970da58b5ba88b53f6e` | NOT FILE-REVIEWED |
| `codex/smart-roster-analyze-generator` | `03fbb72f4d4dc23170c862e375070edc655662ce` | NOT FILE-REVIEWED |
| `codex/update-timeline-source-selection-options` | `acb6181aa53cf486ac7ccf0f24435c23a4b8daf0` | NOT FILE-REVIEWED |
| `docs/adaptive-full-screen-workspace` | `5785d73dead0bbc218bdb193df9a6875a1cce6b5` | NOT FILE-REVIEWED |
| `docs/add-google-workspace-setup-html` | `a4fa99fa5796decef755c5050431572a43f11f50` | NOT FILE-REVIEWED |
| `docs/backend-evolution-foundation-20261125` | `589b6dac38da97f8ef996670ffd46dba20134598` | NOT FILE-REVIEWED |
| `docs/backend-production-readiness-reconcile` | `65d9606ae3a29f27622b69e5cf386181d06b8fa2` | SELECTED ORPHAN REVIEW |
| `docs/completion-register-and-release-runbook-2026-12-02` | `378b0de0d7e8222a3a1c8f7a2fc917ee88ae0259` | NOT FILE-REVIEWED |
| `docs/current-main-audit-20261123` | `44306615043f49870e35608c30b9934f766a9b03` | NOT FILE-REVIEWED |
| `docs/current-main-documentation-tree-20261125-v2` | `db7d5a1318828f398c5e7bbaf8ba188b032fb9a7` | NOT FILE-REVIEWED |
| `docs/current-main-documentation-tree-20261125` | `5ef2151f99b13fb9a294f5b0438f7ff282984296` | NOT FILE-REVIEWED |
| `docs/current-main-reconciliation-20261128` | `3848a6ff2f4f5c816fab494473c30f40fdbfb0d4` | NOT FILE-REVIEWED |
| `docs/e2e-onepass-completion-protocol-20261130` | `9839ffcc0e0b5345aa5b9fe9f454017788edca34` | NOT FILE-REVIEWED |
| `docs/employment-compensation-model-2026-11-29` | `2bc0b922f040852441b11f8c8e3acb3290982a79` | NOT FILE-REVIEWED |
| `docs/end-to-end-audit-refresh-20261122` | `97c41070c90d6b404f1474f7f66ccd5ddcfcc073` | NOT FILE-REVIEWED |
| `docs/end-to-end-sync-completion-plan-2026-11-26` | `53c716fe1c4e1ff2a4067ec29848fd683ab4db30` | NOT FILE-REVIEWED |
| `docs/end-to-end-sync-execution-checkpoint-2026-11-26` | `bfec114add52ef1fc282ae804f041ae06dcd931c` | NOT FILE-REVIEWED |
| `docs/flexible-workforce-scheduler-foundation` | `2151a099b09332751489f8d7487926dd8a4ed264` | NOT FILE-REVIEWED |
| `docs/full-repo-reconciliation-current-main-20261201` | `84aa1878988527e4e038a58045262d7f5ba02d69` | NOT FILE-REVIEWED |
| `docs/google-function-acceptance-matrix-20261128` | `6f67b968257a4e7f5867820d4a0159c272733041` | NOT FILE-REVIEWED |
| `docs/laravel-production-readiness` | `b353196dd645433580f1a5a719ca810028c45806` | NOT FILE-REVIEWED |
| `docs/live-project-status-20261128` | `2de3053428cef6c8c400ca64e33f9b7b458607fc` | NOT FILE-REVIEWED |
| `docs/live-work-index-post-261-20261201` | `9750d2b98bb236c7b632c66568648dda4bfe0c59` | NOT FILE-REVIEWED |
| `docs/live-work-index-reconcile-20261201` | `3d0cfc9e104a5ff1b0717d89a9ff94c5cb2fa2ea` | NOT FILE-REVIEWED |
| `docs/master-execution-roadmap-20261128` | `6a8f6b1656b3586ea9bc0e27fada2650781d4595` | NOT FILE-REVIEWED |
| `docs/master-roadmap-mainline-20261128` | `990dc49cbf1ead395c8a097d3794a19328dca32e` | NOT FILE-REVIEWED |
| `docs/post-228-merge-checkpoint-20261128` | `d4e463ffd6c196940be74603b635bf54e30908b8` | NOT FILE-REVIEWED |
| `docs/post-merge-status-20261120` | `b82ec3ab0ae429699401da433d804a73eddd42dc` | NOT FILE-REVIEWED |
| `docs/post-merge-status-20261122` | `e1c0056b7341539570724d5cb1a60182fdeee539` | NOT FILE-REVIEWED |
| `docs/project-completion-audit-20261127` | `2eddbe0060aa42c8f39ff18506c904ed0b164964` | NOT FILE-REVIEWED |
| `docs/project-reconciliation-work-breakdown-2026-12-04` | `2896c4b27499cbaeec87a7056dd7cbb3a5b88f50` | OPEN PR HEAD (#305) |
| `docs/read-only-roster-import-scope` | `38dfe07da667ec6ee3f91cd1dcaa199eebce2434` | MERGED PR HEAD (#294) |
| `docs/reconcile-after-membership-audit-20261124` | `0eb0ed1254554075f911d0bdd1d6d18ed3039704` | NOT FILE-REVIEWED |
| `docs/reconcile-calendar-live-status-20261128` | `aa2ef9440b37b6575563e404f7e56ae776b6b738` | NOT FILE-REVIEWED |
| `docs/reconcile-current-status-2026-11-27` | `ea8a95be5444d7347a22c80cd1da349114b4bde1` | NOT FILE-REVIEWED |
| `docs/reconcile-live-work-index-2026-12-02` | `2f071c28aaccb0b72450c75f60db06b7ef85fcb4` | NOT FILE-REVIEWED |
| `docs/reconcile-master-work-index-2026-11-30` | `b1cf2920d9866b8cba94854b195dba057581af8f` | NOT FILE-REVIEWED |
| `docs/reconciliation-baseline-2026-11-30` | `57fcc1e37ba30a3f541386fc67b3278eb8352a1e` | NOT FILE-REVIEWED |
| `docs/recovery-matrix-canonical-schedule-backup` | `396759e1e5a72cd7ed694c0057e4f6a011b4addb` | NOT FILE-REVIEWED |
| `docs/refresh-implementation-status-20261123` | `b1beba068d6ac5f592f05bb453b850ee7353345b` | NOT FILE-REVIEWED |
| `docs/refresh-live-index-after-pr-266` | `562b81f77aea6b4ba527451ea128b31ed7c4e191` | NOT FILE-REVIEWED |
| `docs/refresh-main-checkpoint-2026-11-29` | `7d43d068b2ead5ebf4df97d1146274b00b09d763` | NOT FILE-REVIEWED |
| `docs/refresh-readme-install-usage` | `14f0c7d89dc87c6d37c74044d8f60d1cd0bf4929` | NOT FILE-REVIEWED |
| `docs/repair-installation-user-guide` | `371323cecefd7758025651b0a9b714a740dc367b` | NOT FILE-REVIEWED |
| `docs/repository-completion-index-20261120` | `14a5f9b92b496c176e03498f087b7fe51569e973` | NOT FILE-REVIEWED |
| `docs/repository-completion-mainline-20261120` | `28ed8abfdd3a97cbcce2fd61d8c88ae6633a187f` | NOT FILE-REVIEWED |
| `docs/roster-configuration-sync-roadmap` | `e3621aa3b63b373f7d1e0b4716114353e5ba8db7` | NOT FILE-REVIEWED |
| `docs/roster-phase7-evidence-20261118` | `3bb3481ff5144fc676be82c1e9b27c2a8ef7ba28` | NOT FILE-REVIEWED |
| `docs/universal-roster-ingestion-reconciliation-2026-11-26` | `d8713d1a11e474f091a7d714ba318f77a38f713e` | NOT FILE-REVIEWED |
| `docs/universal-roster-intelligence-masterplan-2026-11-24` | `2234acde95dbe616225c051eafa2da15ff963547` | NOT FILE-REVIEWED |
| `feat/adaptive-monthly-roster-reader` | `008cb7512b86ae9eb0358a57df422b2d3c107db8` | SELECTED ORPHAN REVIEW |
| `feat/adaptive-monthly-roster-toolbar` | `99df213dd39de2aaba9a464d09a40bad6cc94378` | OPEN PR HEAD (#303) |
| `feat/adaptive-page-content-spacing` | `b6db06df793d6a17e9f6ceb8b6348e403e9508a0` | OPEN PR HEAD (#304) |
| `feat/adaptive-roster-table-resizing` | `f950b21cbd0adfa8c1b9bd14ca10db7697e1133e` | OPEN PR HEAD (#302) |
| `feat/adaptive-roster-table-workspace` | `5c3b95c0ae61508d0a00227dbd6fecde17e428b6` | OPEN PR HEAD (#301) |
| `feat/adaptive-workspace-appbar` | `36b47bd6cbd0ab925132f8c8bad7dd39c9710008` | OPEN PR HEAD (#299) |
| `feat/adaptive-workspace-focus-mode` | `6cad8a1deca9debbd6a7bc0fcde299636ad780b7` | MERGED PR HEAD (#300) |
| `feat/adaptive-workspace-navigation` | `7d4b6247313d604824f9e4de29e985121397f6e6` | MERGED PR HEAD (#298) |
| `feat/ai-provider-research-foundation` | `49c4d0d5b4fa883193a04763acd2a4e3c7cc7bfb` | NOT FILE-REVIEWED |
| `feat/ai-roster-import-support` | `486a4e7d7ff167ea1c00d8e1b7ed134f8cfb892b` | SELECTED ORPHAN REVIEW |
| `feat/api-normalized-error-envelope` | `5f74c09c690ceb656fdfdbc839eba411ff45ef3a` | SELECTED ORPHAN REVIEW |
| `feat/api-request-correlation-contract-2026-12-04` | `6ba8c2c13f67de386e24a54aa7b1c8ad71afcab7` | CLOSED DUPLICATE (#307; superseded by #306) |
| `feat/api-request-correlation-contract-20261204` | `16b57b4663d07d5642d58641502c926ca513995a` | OPEN PR HEAD (#306) |
| `feat/authoritative-roster-timezones-20261129` | `66fbe86829ca177351d74addeaae926843802fe3` | NOT FILE-REVIEWED |
| `feat/auto-analyze-roster-import` | `bbadef46e4ff1b1e3fdadc8c94d54dbcdbcf5bb4` | NOT FILE-REVIEWED |
| `feat/backend-shift-pay-calculation-snapshots-20261125` | `a322399dc6293aba5ea83bead9a4d977732005b6` | NOT FILE-REVIEWED |
| `feat/backend-shift-pay-persistence-20261125` | `a25fc4ea3e062e292774d758b241927b94f3c121` | NOT FILE-REVIEWED |
| `feat/calendar-sync-reconciliation-20261125` | `98ed7af4ad15b28aef2d7cee75c20b5d66c1cc18` | NOT FILE-REVIEWED |
| `feat/calendar-sync-reconciliation-mainline-20261125` | `5145f79fc309d3f34b70273addaeb16f5d1574b4` | NOT FILE-REVIEWED |
| `feat/calendar-sync-workflow-entry-20261118` | `aa513a0a3fa44f1a14215ba0bdf222a3913a3105` | NOT FILE-REVIEWED |
| `feat/canonical-schedule-backup-artifacts` | `6230488e96fc886798c200a6461cd53abe78a4a8` | SELECTED ORPHAN REVIEW |
| `feat/central-shift-code-registry` | `d98923b16549b225f2bdcb5996589c6b7dec46e4` | OPEN PR HEAD (#295) |
| `feat/cropped-image-roster-import` | `339468f7031fe19fa528670e443acb2bff5789a7` | OPEN PR HEAD (#296) |
| `feat/cross-platform-runtime-automation` | `d6933fb9bcc94e9882af0f8eb80ed5ce75d9d5b8` | NOT FILE-REVIEWED |
| `feat/customizable-navigation-layout-20261128` | `c13e811ae16d05a91f1ae5443623e246e1246713` | NOT FILE-REVIEWED |
| `feat/devcontainer-quickstart` | `7c95f4c06f27397209bef870766a20b1f625f308` | NOT FILE-REVIEWED |
| `feat/docs-audit-history-v1` | `ca013cb765ae65682562fbd827bac76adcfcf784` | NOT FILE-REVIEWED |
| `feat/docs-backup-restore-v1` | `d6f4d6cde74b58778a7e40d0a304c2d38cd283a7` | NOT FILE-REVIEWED |
| `feat/docs-folder-tree-v1` | `8acbcdf9a5abfb6c1c40df7f13af6a8c1de944b4` | NOT FILE-REVIEWED |
| `feat/docs-safe-markdown-renderer-v1` | `d6828210d042f3e53d99e32ad88bdf8cd4f2d7a6` | NOT FILE-REVIEWED |
| `feat/documentation-library-api-v1` | `5a13942e83b646480fec85b535438f8a0db934d8` | NOT FILE-REVIEWED |
| `feat/effective-shift-transaction-schedule-integration-20261119` | `f353e70fd99c2937056459cfe46b7d12aa0f470d` | NOT FILE-REVIEWED |
| `feat/employee-alias-resolution-20261127` | `3f482b28aa676d3af6b0f81cde90205e6727a597` | NOT FILE-REVIEWED |
| `feat/employee-directory-google-sync` | `aed3529222b33536924c6bcb8762e16896c5eabc` | NOT FILE-REVIEWED |
| `feat/employee-match-review-20261118` | `da0569943aa01b82cb6df2721cce6183da1b84c0` | NOT FILE-REVIEWED |
| `feat/first-login-shift-audit-timeline` | `bfd9f9bf6b6ddbe3ebfb1f4c0739ab544e24fd18` | NOT FILE-REVIEWED |
| `feat/flexible-google-sheets-source-selection-20261019` | `8326e70024cc1e4ae8589fb16d6e6ede27937969` | NOT FILE-REVIEWED |
| `feat/flutter-platform-build-workflows` | `a40fccc3b4c588ad71273c7cfb638b78a8414e24` | NOT FILE-REVIEWED |
| `feat/flutter-server-calendar-verification-20261129` | `74befe170125232ed0169d1fbb792530135c02a4` | NOT FILE-REVIEWED |
| `feat/flutter-shift-transaction-timeline-20261117` | `3b9b14168ab254c5c4a882f553c6827a63f3d310` | NOT FILE-REVIEWED |
| `feat/full-width-roster-workspace-20261118` | `eb29be0dd6ef1bbe1a128fd01ee8f362a72e1012` | NOT FILE-REVIEWED |
| `feat/generation-preview-approval-20261127` | `a976a21da4acabe32eb5ab5787f4914fcf9eaa86` | NOT FILE-REVIEWED |
| `feat/google-integration-gateway-wiring-20261128` | `72b33f3b7e516e38d97b3ec27c696f6105ec9311` | NOT FILE-REVIEWED |
| `feat/google-oauth-app-managed-setup-20261128` | `46b0ae9a2a8be1ffdb40890bf0d4638e94d27d3c` | SELECTED ORPHAN REVIEW |
| `feat/google-oauth-one-tap-sync` | `ac5f827f1d35f5719b2626012e2a2333797f8b1b` | NOT FILE-REVIEWED |
| `feat/grid-import-readback-verification-20261127` | `022a10b3671d0e1c166d4f2a06705002114fe8cc` | NOT FILE-REVIEWED |
| `feat/history-restore-workflow-20261127` | `153b7bffb8afc602ffcd3f6eeadbb4eabdb6eb07` | NOT FILE-REVIEWED |
| `feat/import-employee-review-20261118` | `8a097f5c8f1a9f5a6d0d271318ac2818271b4a38` | NOT FILE-REVIEWED |
| `feat/import-review-row-corrections-20261117` | `b833b794703f958acbbe69a0f7e2ef50dbb35e61` | NOT FILE-REVIEWED |
| `feat/import-row-staging-decisions-20261118` | `bc95d8df78db33d07f4a46634382edd8fb00ab9f` | NOT FILE-REVIEWED |
| `feat/import-staging-review-integration-20261118` | `8c52418d642a39fccf287d41983e3eb8a0d35a02` | NOT FILE-REVIEWED |
| `feat/import-staging-review-ui-20261118` | `e6909c504041ee2e0712adca560f43439ce77105` | NOT FILE-REVIEWED |
| `feat/import-staging-row-decisions-20261118` | `215fae2b401a19154e0267f3a8f1626fa203e051` | NOT FILE-REVIEWED |
| `feat/isolated-universal-generator-adapter` | `58c3e03a7e990d062538d788633812202be9b969` | NOT FILE-REVIEWED |
| `feat/legacy-shift-parser-template-catalog-20261117` | `625e272d25d0680de1f627ec1fa932e0b2c8325b` | NOT FILE-REVIEWED |
| `feat/load-persisted-shift-templates-into-roster-parsers-20261117` | `e5651d9607d29e6c0a780cf06ec5776b0bd4a6f7` | NOT FILE-REVIEWED |
| `feat/membership-audit-history-20261123` | `38ca4484f56fe60da06da3f456993b6a2fb7e577` | NOT FILE-REVIEWED |
| `feat/merged-roster-header-resolution-20261127` | `227927c2b24d5f3b81d05e45216d8dc66147fdcc` | NOT FILE-REVIEWED |
| `feat/modern-clean-schedule-ui` | `d72925d87c086fa62e2220e97fd59d8cd30dcca3` | NOT FILE-REVIEWED |
| `feat/monthly-roster-diagnostics-preview` | `696f0d6431846860f32dbda4d1335f4ae6f91822` | NOT FILE-REVIEWED |
| `feat/multi-sheet-roster-scan-20261119` | `14ce91eb9050ec87901a605110a06a27f0eb2f5a` | NOT FILE-REVIEWED |
| `feat/notification-outbox-foundation-20261125` | `e58313c304346c2ca68089bfc89c829eb3f3a301` | NOT FILE-REVIEWED |
| `feat/notification-outbox-request-correlation-2026-12-02` | `341bdee7cb1617037ec6702446601c608f36a8ed` | SELECTED ORPHAN REVIEW |
| `feat/organization-member-management-20261122` | `02cc4a98f724431885d2a1f3521a1ccd56f21dcf` | NOT FILE-REVIEWED |
| `feat/organization-membership-audit-ui-20261123` | `cf0554b57f77b3aa43183642dce1f56103b82aa8` | NOT FILE-REVIEWED |
| `feat/organization-membership-audit-ui-current-main-20261123` | `16f57fc562d15a04abdaa5fc3bd6f017d9d89137` | NOT FILE-REVIEWED |
| `feat/organization-schedule-sharing-contract` | `5e047caecdacc53c1d49a77f3003e02503bacbcd` | SELECTED ORPHAN REVIEW |
| `feat/persist-calendar-sync-identities-20261129` | `b19bd35a38b0b11dea50e99dadce45f2e9bd71fb` | NOT FILE-REVIEWED |
| `feat/personal-statement-exports-2026-11-30` | `10ed7d51f9b7b03a3bed755500f355b385689193` | NOT FILE-REVIEWED |
| `feat/preview-only-selection-review-20261117` | `2250f8484f052e3f8f567463812a7e4340981aa5` | NOT FILE-REVIEWED |
| `feat/publish-local-only-web-mode` | `f68050509c2b60c840abf743009a4b1968cead1b` | NOT FILE-REVIEWED |
| `feat/relationship-moved-between-slots` | `c5ba0050a0c9cfbeafd18487cc1adefa06776564` | NOT FILE-REVIEWED |
| `feat/roster-axis-orientation-foundation` | `c4c6cbc17da56bfcda6068c28b8db0f9f131c056` | NOT FILE-REVIEWED |
| `feat/roster-axis-orientation-main` | `5d6906e1b6f938604ba665e2a0963a8d4320bf36` | NOT FILE-REVIEWED |
| `feat/roster-configurable-layout-rules-20261116` | `d63c13be15ed36d7b1422a85b7815d6748ea8eae` | NOT FILE-REVIEWED |
| `feat/roster-date-anomaly-guard-20261119` | `e48904dbece865dac160ecb63e68ee5a9dcd4e8d` | NOT FILE-REVIEWED |
| `feat/roster-date-first-two-phase-generator` | `6eccfa1e66820c56e108d5a963bb567ba012bd81` | NOT FILE-REVIEWED |
| `feat/roster-display-customization-2026-11-30` | `d10b35b91f6743e70e0bc5b2006c27d626f3e44c` | NOT FILE-REVIEWED |
| `feat/roster-orientation-review-override-20261127` | `c9f85011f6fcc09c4c9d05db03596d24493ca440` | NOT FILE-REVIEWED |
| `feat/roster-shift-template-adapter-20261117` | `55efc74aa518809af09c5892b22ed529589db653` | NOT FILE-REVIEWED |
| `feat/roster-source-navigation-history` | `2792576f583c9f808e92a339a89db95097d8124e` | NOT FILE-REVIEWED |
| `feat/roster-transactions-timeline-recon-20261123` | `d28f77252b2535c5e9ccc39b71478d605e86cbe2` | NOT FILE-REVIEWED |
| `feat/roster-universal-layout-acceptance` | `fb670c84d2ec521f7356342b0147777d6b4f0602` | NOT FILE-REVIEWED |
| `feat/sce-3-0-platform-roadmap` | `3f0aa3610746b53a57398ff62b3f0f2c0c8a28df` | NOT FILE-REVIEWED |
| `feat/sce-dashboard-summary-tests` | `fcdc7470045288e7041e743d8150717250aded54` | NOT FILE-REVIEWED |
| `feat/semantic-calendar-colors` | `2d7052f1a605405032a76844852554ad0da6a330` | NOT FILE-REVIEWED |
| `feat/server-google-calendar-event-verification-20261129` | `ef1cd228da5b47b76e58e484b602c71b065b8dde` | NOT FILE-REVIEWED |
| `feat/shared-request-correlation-flutter-20261124` | `2cd836efbece6442ab9a8c92e4f61d94c3737611` | NOT FILE-REVIEWED |
| `feat/shift-day-pay-rules` | `68c3feed7292bbdc2776b06a0e450d29354d70c7` | NOT FILE-REVIEWED |
| `feat/shift-exchange-roster-ownership-history-20261119` | `4cb96b544debebc71b061cca35d4c6c4802427ce` | NOT FILE-REVIEWED |
| `feat/shift-pay-assignment-bound-snapshots-2026-11-29` | `4d6cb8d2c989cc14e24318d9d9738c40329de245` | NOT FILE-REVIEWED |
| `feat/shift-pay-calculation-correction-history-2026-11-30` | `a7362f2d8f0fe2f221db59418619363b4b702102` | NOT FILE-REVIEWED |
| `feat/shift-pay-calculation-snapshots-mainline-20261125` | `8d66838894e749c6de1eb3f657783b5be6539a97` | NOT FILE-REVIEWED |
| `feat/shift-pay-correction-history-ui-2026-11-30` | `0b8d7cb77177b42ea4f20821f06b1e07c64898b2` | NOT FILE-REVIEWED |
| `feat/shift-pay-employee-self-service-2026-11-30` | `9a83b72c89e1adf1b97a19bd8e9dfe9bb5b234c4` | NOT FILE-REVIEWED |
| `feat/shift-pay-fulfillment-evidence-20261129` | `db3ed68d12981298ceb20029f156c142d21b4c4c` | SELECTED ORPHAN REVIEW |
| `feat/shift-pay-monthly-statement-core-20261127` | `490dc0fdddb43eca234718a76142819e71f6208a` | NOT FILE-REVIEWED |
| `feat/shift-pay-personal-estimates-2026-11-30` | `4db6180fad0ef151de3480d2a6e5fa77db6ddef2` | NOT FILE-REVIEWED |
| `feat/shift-pay-personal-statements-2026-11-30` | `e3832ea1d3b557da21ec35d73144760e91aff0fb` | NOT FILE-REVIEWED |
| `feat/shift-pay-profile-storage-20261124` | `a0e947fd73a79ffd720d2eb25c16ec32d071ac37` | NOT FILE-REVIEWED |
| `feat/shift-pay-source-assignment-verification-20261129` | `986eed3f47006fe0d7ad8630c6bf6062aad8f20a` | NOT FILE-REVIEWED |
| `feat/shift-pay-transfer-evidence-mapping-20261129` | `ffbce10bc5e12ec28ba89e4c9a53bd6cd9349e42` | NOT FILE-REVIEWED |
| `feat/shift-transaction-api-mutations-20261119` | `86762ab9efacdf3fe4f184adffcb909f345a6e6f` | NOT FILE-REVIEWED |
| `feat/shift-transaction-ledger-api` | `8adaaa6b7de20ee4958bf31db3acffcf636de9cf` | NOT FILE-REVIEWED |
| `feat/shift-transaction-participant-directory-20261119` | `fb68631579e11d35e7182dd796b12f1decd0a0be` | NOT FILE-REVIEWED |
| `feat/shift-transaction-schedule-projection-20261119` | `db49757b59cd8c1a79b133b92455eabd563f2a4f` | NOT FILE-REVIEWED |
| `feat/shift-transaction-structured-calendar-events-20261125` | `a635d3b133c4f6ee8a9def6c77b842f60b11d623` | NOT FILE-REVIEWED |
| `feat/shift-transaction-workflows-ui-20261119` | `912abcca5c85c7121b1b835299e7980cdf669795` | NOT FILE-REVIEWED |
| `feat/three-mode-shift-pay-and-public-auth-20261124` | `d523372ce47742e695d57fa08de55d1d468ea6ef` | NOT FILE-REVIEWED |
| `feat/timeline-archive-resumable-sync` | `0d3d809d50ad49fb46e98662b70ae70a3a4fb781` | NOT FILE-REVIEWED |
| `feat/timeline-historical-sync-button` | `9fb51844e9f3959daecec43db41c67771b25b440` | NOT FILE-REVIEWED |
| `feat/transaction-calendar-preview-fulfillment-20261119` | `40442724e35e852207724939d93a5d495e7efd9c` | NOT FILE-REVIEWED |
| `feat/transaction-participant-resolution-20261119` | `950b1b5c26adb7a58ef201ec43aee86e9e2578f7` | NOT FILE-REVIEWED |
| `feat/transaction-timeline-detail-20261119` | `d9d8c71c49f99806274ea143e5fae64b51b2a7fb` | NOT FILE-REVIEWED |
| `feat/unified-google-auth-cross-platform` | `34d65e462ff6c48c5434791112b82cb28f98f180` | NOT FILE-REVIEWED |
| `feat/unified-google-integration-scopes-20261128` | `3281f9d89fc5dc2589cc925cc2f1a11ad95ec047` | NOT FILE-REVIEWED |
| `feat/universal-roster-axis-parser-2026-11-27` | `f88e94d9978820d568da8f73f417ed78ab9f2bfa` | SELECTED ORPHAN REVIEW |
| `feat/universal-roster-grid-reconciled-2026-11-25` | `b00a98dfcde0d37c4d4f92554090184794798031` | NOT FILE-REVIEWED |
| `feat/web-push-background-notifications-20261123` | `b1235497926918c9040d6e8bd7225ac837fa7a39` | NOT FILE-REVIEWED |
| `feat/year-calendar-overview-20261122` | `fa5ed81675df3ba50aea8bc2a1979c0595d82901` | NOT FILE-REVIEWED |
| `feat/year-calendar-overview-main-20261122` | `912b1537c4a3286a3c02b5fe1b0907143581e17d` | NOT FILE-REVIEWED |
| `feature/organization-member-approval` | `fa965658b306590da47140b79652a9561fd45004` | NOT FILE-REVIEWED |
| `feature/shift-transaction-api` | `3cd1ee7963000ec5045b95ca08ce49a935648cd1` | NOT FILE-REVIEWED |
| `feature/shift-transaction-foundation` | `1fe1d0820125c7f58439c519cc04beb6d51fea75` | NOT FILE-REVIEWED |
| `fix/api-error-request-id-body` | `d23add35624c3efe6a725a62f704fc703c116b9a` | SELECTED ORPHAN REVIEW |
| `fix/audit-log-actor-attribution` | `4e728a0c660791a33634ad2b89bf5476944aaca8` | NOT FILE-REVIEWED |
| `fix/backend-google-token-security-and-ci-20261120` | `0e91d9ca5df1a16d362f25362c68de8c315c127e` | NOT FILE-REVIEWED |
| `fix/calendar-sync-etag-concurrency-2026-11-26` | `6128c97984bbd8bb15e2a0758498f5fc28c792bf` | NOT FILE-REVIEWED |
| `fix/calendar-sync-insert-idempotency-20261120` | `e1fa55dfb6335e23e595d7c24bc6da0328bda4de` | NOT FILE-REVIEWED |
| `fix/calendar-sync-stale-preview-guard-20261128` | `134e067d8870de4aea3ceb66698ef2754a93a4cb` | NOT FILE-REVIEWED |
| `fix/calendar-sync-three-month-lookback` | `9e0450fee6dc8227a2fe170e43f60d092c4e4a46` | NOT FILE-REVIEWED |
| `fix/calendar-verification-history-panel-20261129` | `df42551ff600733296e7c51197cb5a9bd4a566c7` | NOT FILE-REVIEWED |
| `fix/calendar-verification-history-panel-current-20261129` | `4cfd094bd9d1936201e78ac1a3801e827ae3f324` | NOT FILE-REVIEWED |
| `fix/calendar-verification-history-panel-trailing-dup-20261129` | `2d72218136220a99b9da40d607b57106389f0459` | NOT FILE-REVIEWED |
| `fix/ci-cancel-obsolete-xcode-runs` | `6173905dfaf775375a16284b8eead3fe9c029726` | NOT FILE-REVIEWED |
| `fix/ci-linux-apt-retry` | `549c69a94215535809cb610fc419627a968face0` | NOT FILE-REVIEWED |
| `fix/ci-retry-cancelled-xcode-runs-2026-12-02` | `4dc9d5265475ecda106c0e077e5a28dd7c717e65` | NOT FILE-REVIEWED |
| `fix/ci-retry-unstarted-xcode-jobs` | `6c9dfff5769ef665c01e92e7bdbefbaabc0c0c7f` | NOT FILE-REVIEWED |
| `fix/ci-skip-stale-xcode-retries` | `428fb8d61a58a49a88485d4aeb7578382894ee12` | NOT FILE-REVIEWED |
| `fix/configure-google-web-client-id` | `b3e21e0c1719a24adcbadd1897fb7a22754af72d` | NOT FILE-REVIEWED |
| `fix/core-pr-gate-match-exact-head-20261129` | `253e4a0ca9499c544207d03f3cc8ccefe10581d5` | NOT FILE-REVIEWED |
| `fix/date-first-hospital-roster-parser-e2e` | `8b41ebe63db56d4256991d0d2850d0cb34db6901` | NOT FILE-REVIEWED |
| `fix/diskpath-count-after-pr27` | `8d3f2fe44f7c3d32599a4e16d64fa5a56a361cda` | NOT FILE-REVIEWED |
| `fix/diskpath-manifest-refresh` | `df7dfe694d23695e62cc1798589323e8d4f4e65f` | NOT FILE-REVIEWED |
| `fix/diskpath-manifest-refresh-v2` | `6df6734b264115ccf3099a6f3d2d989eab4e717d` | NOT FILE-REVIEWED |
| `fix/documentation-api-error-correlation` | `1b21d8bfa98ab2b8232f57f3f64d34133eb7aabf` | NOT FILE-REVIEWED |
| `fix/empty-roster-sync-diagnostics-20261120` | `a041f5b8fdf8fb5ea0cd04c69aec540cf5fcebca` | NOT FILE-REVIEWED |
| `fix/explicit-calendar-sync-confirmation` | `b45b46213b9491b82e096878cdb4b48295a4d200` | NOT FILE-REVIEWED |
| `fix/final-gate-evidence-wait-window` | `7a192d1dc0334906a5b70ca66f5d23fc21cff661` | NOT FILE-REVIEWED |
| `fix/final-gate-local-only-deploy-evidence` | `1c858982c34191c07387e32535a72468eeb35153` | NOT FILE-REVIEWED |
| `fix/final-gate-report-pages-deployment-state-20261128` | `76cf908e4caebd7a94ce91daf189d80c78b2d59c` | NOT FILE-REVIEWED |
| `fix/final-gate-single-collector` | `81512600b1eee42c038f5cf072807c0ed295a0f8` | NOT FILE-REVIEWED |
| `fix/final-gate-web-workflow-source-20261128` | `d95e57e5f336eeb6ef300c88c04b0ad14da20b27` | NOT FILE-REVIEWED |
| `fix/full-week-cross-month-views-20261122` | `c5d5baf3530a07f82c813617a03461896e111ff8` | NOT FILE-REVIEWED |
| `fix/github-pages-deploy` | `8913e2fcf6b67af0f852a3cde4d988c497c157ec` | NOT FILE-REVIEWED |
| `fix/github-pages-deploy-1` | `963b99662c66330e956940bf027164799a724d42` | NOT FILE-REVIEWED |
| `fix/google-api-request-timeout` | `a0723622b5e33905c70fec3d8d3df5509cbb1fb7` | NOT FILE-REVIEWED |
| `fix/google-calendar-incremental-write-consent-20261128` | `daa4c184658265bd803f5313bb2b00e233d4fa4c` | NOT FILE-REVIEWED |
| `fix/google-sheets-picker-deselect` | `8cb47e6c496c88304463c5a6a355a1ea4c931fb4` | NOT FILE-REVIEWED |
| `fix/google-sync-oauth-persistence` | `a0ec894c6365d356db2417546745d07c5e62594b` | NOT FILE-REVIEWED |
| `fix/import-template-review-e2e-20261118` | `319ee846ae3a8b56c2734d509896789a3e8eff41` | NOT FILE-REVIEWED |
| `fix/ios-macos-xcode-runner-labels` | `47969983f2a59f1ca38f7addef1b6c34fa3d00ae` | NOT FILE-REVIEWED |
| `fix/laravel-ci-test-environment-20261120-v2` | `f762f0e200b73b7ef5662a24b53cbc04f6c67a83` | NOT FILE-REVIEWED |
| `fix/laravel-ci-test-environment-file-20261120` | `8725ff7ac4ae9f871887a987ed73029d5070bb24` | NOT FILE-REVIEWED |
| `fix/laravel-email-validation-length-guard-20261120` | `01a11d1c200e4b52a79ab58b6b50f3e7c8a1e7a5` | NOT FILE-REVIEWED |
| `fix/live-preview-roster-diagnostics` | `1d9bf08c73b9d32469e31807e7b03f30bc8c2d43` | NOT FILE-REVIEWED |
| `fix/macos-google-oauth-client-wiring-2026-12-02` | `d387086fa43f85f3f172e21daf837a0e5c77923b` | NOT FILE-REVIEWED |
| `fix/monthly-roster-reader-audit` | `d4d6e10a49ea1f3d91966463af6d47a9645e6da7` | NOT FILE-REVIEWED |
| `fix/monthly-roster-split-sections-20261120` | `43893b2808b83dc9086dc9a2dccfd6542e730b33` | NOT FILE-REVIEWED |
| `fix/monthly-section-period-precedence` | `a897cf0f4038c4ed585a243c054ecfaf92ac63d0` | NOT FILE-REVIEWED |
| `fix/monthly-sheet-calendar-sync` | `5958281330441086a4306d83118f02c3022c7e43` | NOT FILE-REVIEWED |
| `fix/nov-dec-empty-calendar-preview-guard-20261119` | `dc551662ca2ee89e0d2a65c9c59d48ed956b32ec` | NOT FILE-REVIEWED |
| `fix/pages-auto-deploy-and-verify-20261122` | `2a4fb37e4f6d9a703ec5952f53d0250d2705451a` | NOT FILE-REVIEWED |
| `fix/pages-deploy-explicit-only-20261119` | `3cbb0791928a3e3beac7f36e5ded09fdbc82133c` | NOT FILE-REVIEWED |
| `fix/personal-edition-first-login-setup` | `fd99f142e85f26553b14e483b5f48ee48fe23f22` | NOT FILE-REVIEWED |
| `fix/personal-edition-first-login-setup-clean` | `6cc685a942ba117f2cb9a78e085805dd2156c8d1` | NOT FILE-REVIEWED |
| `fix/personal-edition-first-login-setup-mainline` | `47db401c8aec5c2a277e4afcf1283797c45c00a2` | NOT FILE-REVIEWED |
| `fix/pr134-history-panel-structure-20261120` | `ae7d3077050d326ffebb33fc6d3a77de742f9faf` | NOT FILE-REVIEWED |
| `fix/preserve-roster-timeline-history` | `4fdb27e9ff48942d80f27b31ebed65cc341885b0` | NOT FILE-REVIEWED |
| `fix/reject-fractional-roster-date-values-20261120` | `79dd98f5409a8d34ae73013ff8ed1922ea25a03c` | NOT FILE-REVIEWED |
| `fix/research-os-bridge-runtime-port-20261124` | `e9cad2bbec474fa395ea310676c17ef69f295a13` | NOT FILE-REVIEWED |
| `fix/restore-original-google-login-button` | `142eeff8a70c4ae04fd0b40dce4993e246666fe8` | NOT FILE-REVIEWED |
| `fix/roster-month-context-precedence` | `bafd6ae7e66b3a32d06e9ff838f5f7fc38634e24` | NOT FILE-REVIEWED |
| `fix/roster-month-selection-retain-all-periods` | `2b88db468bca9e928e6a7658c4104e6bfa1913d5` | NOT FILE-REVIEWED |
| `fix/roster-period-heading-after-date-row-20261120` | `f36026e661441f87cb6b92e5d76a2b9b5127ae13` | NOT FILE-REVIEWED |
| `fix/roster-source-buttons-connection-audit` | `730d46fc8c80419f8248a24fa560e41912074031` | NOT FILE-REVIEWED |
| `fix/roster-sync-selected-month` | `c9a94184f059b028473c0add886ea929fbcfa189` | NOT FILE-REVIEWED |
| `fix/security-google-token-audience-validation-20261120` | `8fd7034de57ae05a3f9122da33eee50fd92f2265` | NOT FILE-REVIEWED |
| `fix/selected-month-roster-sync` | `39c18d274fc79c0e75c6e8195ed048b551a8cf1d` | NOT FILE-REVIEWED |
| `fix/shift-pay-half-up-rounding-parity` | `affcc78b148b84a219271f80894681ab5fa34d62` | SELECTED ORPHAN REVIEW |
| `fix/shift-pay-rounding-parity-20261125` | `ca947bfc257016d0c843bacc623514f145ea68b9` | NOT FILE-REVIEWED |
| `fix/shift-pay-rule-conflicts-2026-11-27` | `989400992c1b974adb89ab11e51e775a488aad41` | NOT FILE-REVIEWED |
| `fix/sync-response-stream-timeout` | `9173562b98abd06cbddfb6985356878968cad027` | NOT FILE-REVIEWED |
| `fix/timeline-date-first-revision-parser-20261119` | `6b34dc72c9abad691e3b1cffd9c14686681556c1` | NOT FILE-REVIEWED |
| `fix/timeline-description-duplicate` | `b05f3f374962a78684433dac4d3ec1e445103275` | NOT FILE-REVIEWED |
| `fix/timeline-history-gap-diagnostics-20261119` | `6c7be9b32ec678da9231405ce1d17d211878032f` | NOT FILE-REVIEWED |
| `fix/timeline-newline-escaping` | `548fe00495ec3870fd92bf40b4138158d46ac3a7` | NOT FILE-REVIEWED |
| `fix/timeline-partial-revision-failures` | `1491ce053a4edce26f2fe1bd3768fb364a620989` | NOT FILE-REVIEWED |
| `fix/timeline-report-skipped-revisions-20261120` | `05a15e54741e334b2b0e18195e0ee203ae49fada` | NOT FILE-REVIEWED |
| `fix/timeline-revision-429-backoff` | `440905f45e1b9562025cf29aa5b77f069edcfebc` | NOT FILE-REVIEWED |
| `fix/timeline-revision-download-recursion` | `d7640ee3f0a4510c566ee909220201e27e293818` | NOT FILE-REVIEWED |
| `fix/transaction-api-structured-errors` | `a443e033f508385b0ed1c2d6dd10d36dd02b692f` | NOT FILE-REVIEWED |
| `fix/transaction-api-structured-errors-rebased` | `044e9e22fd0802effbfc914378a24c06d8f6c3a7` | SELECTED ORPHAN REVIEW |
| `fix/transaction-history-month-filter-20261119` | `7255fc410fc54d911a46aab54588b9d7efa6035a` | NOT FILE-REVIEWED |
| `fix/verify-recipient-effective-schedule-sync-id` | `a636657b9b62a71caa1a3ccbe7acdfb01985829a` | NOT FILE-REVIEWED |
| `fix/web-push-https-and-request-correlation` | `3d55cae549fc92d067dac591473802765707f09a` | NOT FILE-REVIEWED |
| `fix/wire-transfer-sync-identities-20261129` | `610cb94916e18ff379d5a38d69595e2160daba3a` | NOT FILE-REVIEWED |
| `fix/xcode-runner-queue-coalescing-2026-11-25` | `20973ff9f48ae4476a74b060769cbab93821f5ea` | NOT FILE-REVIEWED |
| `integration/calendar-sync-notifications-on-main-20261128` | `2f4aaab0bf4593fbf5fe4613d45b1373dc193f16` | NOT FILE-REVIEWED |
| `integration/history-restore-on-current-main-20261128` | `de7f252ef059dfe5a7d31dc59a82b2256e58c065` | NOT FILE-REVIEWED |
| `integration/roster-orientation-on-main-20261128` | `f39d27e97c142bc1560aed4d3978d1d9cd0614a8` | NOT FILE-REVIEWED |
| `main` | `588a97e96ca8949963942f46106136b286f0e0ac` | MAIN |
| `patch-1` | `2264e59db8f5776176d71dd2abb705f37973317d` | NOT FILE-REVIEWED |
| `perf/timeline-background-after-roster` | `67264d0e7da05b2017087c09a36edf0beffd8fde` | NOT FILE-REVIEWED |
| `perf/timeline-lazy-refresh-runtime-guard` | `fafdf88ae6b104156f933e7c2e95757070dbd286` | NOT FILE-REVIEWED |
| `phakphum12345-Generate-the-canonical-DISKPATH` | `f92156efb8499a6c5ff124e0576a681c6363449d` | NOT FILE-REVIEWED |
| `phakphum12345-chore/auto-generate-diskpath-md` | `220fc275b8d30d9adc4c15a39259d3eef1bb2b56` | NOT FILE-REVIEWED |
| `phakphum12345-patch-1` | `64f5d9174325c338766aba8d3d61d00c996ac788` | NOT FILE-REVIEWED |
| `refactor/navigation-model-phase1-20261118` | `e5fa5f0e8ecd046afde44cbd6fb4d72a23025a8b` | NOT FILE-REVIEWED |
| `repair/roster-xopd-fidelity-clean-20261201` | `74844dd6c1d064e6f2506c3c85f4771da6e0600f` | SELECTED ORPHAN REVIEW |
| `revert-82-feature/organization-member-approval` | `991c7b6da44149482d1190128ec9fe1c5cf9cd29` | NOT FILE-REVIEWED |
| `revert-83-revert-82-feature/organization-member-approval` | `92e76c84c9128e8bbe72e44953d05b42cd12e79f` | NOT FILE-REVIEWED |
| `security/bound-shift-transaction-metadata-20261120` | `69770fb912e4db690132bfbd7321adb3e1a07929` | NOT FILE-REVIEWED |
| `security/composer-advisory-remediation-20261120` | `fe86d977bd4d2fcafbbf05beb5bc569df50218d5` | NOT FILE-REVIEWED |
| `security/diskpath-pr-readonly-20261116` | `6fedf4a0b4b73e93e4663f6a6d7c1c0a95c3b0b1` | NOT FILE-REVIEWED |
| `security/omit-client-diagnostic-text-from-logs-20261120` | `7aacb90594fcbb88624af44310105a69ce2a2e7b` | NOT FILE-REVIEWED |
| `test/app-controller-nov-dec-roster-e2e-20261120-v2` | `0fe99663be025e5d064e62041fa42de0b5bdd748` | NOT FILE-REVIEWED |
| `test/app-controller-nov-dec-roster-e2e-20261120` | `9953ba535a37c7cbf58f2eab70db0a43c8137c40` | NOT FILE-REVIEWED |
| `test/backup-restore-conflict-preserves-current-revision` | `f3885899ea9e57c43bff5dc79734b4864c9d6e5e` | NOT FILE-REVIEWED |
| `test/calendar-sync-coordination-api-coverage-20261128` | `b3eb4f08e0d6c1a2ebe69f437596997993b407aa` | NOT FILE-REVIEWED |
| `test/complex-synthetic-roster-cases-20261117` | `2539c6623f3c8e201d3383220c41dac4f7a4344f` | NOT FILE-REVIEWED |
| `test/expand-synthetic-roster-corpus-20261118` | `ac837c8fe2006689f66da69ee840e6319c93ec53` | NOT FILE-REVIEWED |
| `test/import-preview-review-confirm-20261118` | `8e72d22f67cd1ab046350aaadfc9e0f198e0485a` | NOT FILE-REVIEWED |
| `test/import-staging-persistence-e2e-20261118` | `a737a83f822d5cb09ab5d6edf18279995358ee6a` | NOT FILE-REVIEWED |
| `test/november-december-roster-sync-e2e-20261120` | `49f0a941dfe36ad9b6346c6a5345aa85ca418c4b` | NOT FILE-REVIEWED |
| `test/roster-import-calendar-preview-e2e-20261119` | `f6385a7d4c962cbea5639ea37b65b9f36fe24a58` | NOT FILE-REVIEWED |
| `test/roster-xopd-header-fidelity-2026-11-30` | `74844dd6c1d064e6f2506c3c85f4771da6e0600f` | NOT FILE-REVIEWED |
| `test/schedule-protocol-v1-restart-recovery-20261130` | `39e6fe887256f69bb10215b29a874ba62f19ea84` | SELECTED ORPHAN REVIEW |
| `test/shift-transaction-return-fulfillment` | `16db5bb74cc9d80a6b70b125dfd0cb226cb66c61` | NOT FILE-REVIEWED |
| `test/synthetic-roster-corpus-20261117` | `7b4372e09361d1732d14c49ac3abbc2c15da15eb` | NOT FILE-REVIEWED |
| `test/transaction-timeline-participant-e2e-20261119` | `c40b9d5b960f4c4a41ab00b96f06e7712d439a01` | NOT FILE-REVIEWED |
| `test/verify-dynamic-shift-template-catalog-20261118` | `57f61e39800227428ab9be09fa4fefca105e3c2b` | NOT FILE-REVIEWED |
| `work/e2e-completion-2026-11-29` | `d64c0c09a3a988d81ffeeecc075b30f337d16e68` | NOT FILE-REVIEWED |
| `work/e2e-followup-2026-11-29` | `4e395d23e3c4f1bc2fabe9782a96caf2a06c3fff` | NOT FILE-REVIEWED |
| `work/security-tenant-acceptance-2026-11-29` | `25ae7ed73c0e30e60799120cd5eb6feadc8ffd69` | SELECTED ORPHAN REVIEW |

## Follow-up rules

1. For every `NOT FILE-REVIEWED` branch, compare it with current main and inspect file-level changes before assigning a final disposition.
2. If a branch has unique code, port only the minimal verified diff onto a fresh branch from current main; do not merge a stale branch wholesale.
3. If it is already represented in main, record the superseding PR/merge SHA before considering deletion.
4. Branch deletion requires explicit owner approval after the classification and retention check.
5. Refresh this inventory after branch creation, merge, deletion, or force-update.

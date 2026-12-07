# Branch reference inventory — 2026-12-06

- Repository: `phakphum12345/phakphum-calendar`
- Production baseline at inventory time: `91c47b36462c05338cb71a8b2492813e9da76b80` (before PR #333 merged)
- Snapshot semantics: branch tips and PR states below are a point-in-time capture from the inventory run; later commits, merges, or branch updates do not retroactively change this historical snapshot. Use the live work index and GitHub API for current state.
- Branch refs retrieved: **353** (4 API pages, 100 per page)
- Pull request records retrieved: **334** (all-state API pages)
- Classification is based on the latest matching PR head ref and PR state only:
  - Open PR association: **2**
  - Merged PR association: **286**
  - Closed, unmerged PR association: **40**
  - No matching PR head ref: **25**
- The above is a reference inventory, **not a deletion recommendation**. It does not establish that a branch tip is fully merged, obsolete, safe to delete, or equivalent to current `main`. Branch ancestry, file-level deltas, unmerged unique work, and CI/review evidence remain to be classified before any branch cleanup. Preserve every ref until that audit is complete.
- PR head-ref matching is exact by branch name; multiple PRs associated with a branch are listed.

## Complete branch list

| Branch | Tip SHA | PR association | Classification |
|---|---|---|---|
| `api01/preserve-request-id-on-transport-failure-20261206` | `7723ccb6ef3d6d6ee57cfa612b09794e694f6109` | #332 closed (unmerged) | CLOSED UNMERGED PR |
| `api01/reconcile-after-governance-merge-20261206` | `519f2420f0cb15f6afaba1767989dc5be2d2af39` | #333 merged after inventory capture | MERGED PR (subsequent state) |
| `automation/composer-security-refresh-20261120` | `7116531fd6b42814c0f251fc54c8d7d7e1f9ff46` | — | NO PR ASSOCIATION |
| `cal01/reject-deleted-google-event-verification-20261206` | `8a3f817087dbd38941702a5ae8ae57a3826e48b8` | #330 merged | MERGED PR ASSOCIATION |
| `cal01/verify-google-event-etag-precondition-20261206` | `64f7a3f481b3d37c62a88e5f5f83c4fb26143670` | #329 merged | MERGED PR ASSOCIATION |
| `chore/auto-generate-diskpath-md` | `4ca9a98cb45a8b87db2952ea4729fda6495658a5` | #5 merged | MERGED PR ASSOCIATION |
| `chore/dart-format-baseline` | `24d8f7cb37b6c01e9b63d0b5ae131401fa288722` | — | NO PR ASSOCIATION |
| `chore/dart-format-batch-01` | `dd4a9197f11da4b071451a3a025e3b47cc754df3` | — | NO PR ASSOCIATION |
| `chore/dependency-quality-baseline` | `cc87159866cc8e6c258fc8a823e02570b43f3b68` | #158 merged | MERGED PR ASSOCIATION |
| `chore/diskpath-canonical-manifest` | `e35ae786e65f38dd8222e60fe782e7be00ca8bdc` | #7 merged | MERGED PR ASSOCIATION |
| `chore/diskpath-canonical-manifest-1` | `0a8be2c50171c2d8ea26d8d9cda56dc3f5b25bbe` | — | NO PR ASSOCIATION |
| `chore/diskpath-canonical-manifest-2` | `7121d625c4da787c5bef92e24f0111b075e496d5` | — | NO PR ASSOCIATION |
| `chore/diskpath-canonical-manifest-3` | `d917146abd70325680363095a1e9264784d5d596` | #10 merged | MERGED PR ASSOCIATION |
| `chore/diskpath-canonical-manifest-4` | `6ed99f2e3d069895ba4a025d767a24377ae0220e` | — | NO PR ASSOCIATION |
| `chore/enable-composer-dependency-updates-20261120` | `5ef109d214f21ee0d9b970f12b5dd575f0c216d1` | #143 closed (unmerged) | CLOSED UNMERGED PR |
| `chore/enable-composer-dependency-updates-20261120-v2` | `6224149ac9233049a3a4144f39d99ebc3573bba7` | #145 merged | MERGED PR ASSOCIATION |
| `chore/pin-flutter-3-44-0` | `0db37cb768e8d37d715b15edca9fb982b34b18fc` | #1 merged | MERGED PR ASSOCIATION |
| `chore/self-hosted-windows-runner` | `08328f92748cc3ab19dd359179ff1f0e834d751c` | #73 merged | MERGED PR ASSOCIATION |
| `ci/extend-pr-evidence-gate-window` | `1f82e4654c437d66549684375232b7f58a2529fc` | #313 merged | MERGED PR ASSOCIATION |
| `ci/independent-ios-xcode-20261124` | `768609fd96bf63573b757ce0689eb182760f808d` | #175 closed (unmerged) | CLOSED UNMERGED PR |
| `ci/independent-macos-xcode-20261124` | `c50c82a3c7c25d427ac81cddd280a43950e48dd5` | #174 closed (unmerged) | CLOSED UNMERGED PR |
| `ci/independent-xcode-builds-mainline-20261124` | `f925186f24b15ab06cbfcb87b2333eba6f670dd0` | #179 merged | MERGED PR ASSOCIATION |
| `ci/ios-macos-15-intel-runner-fallback` | `650a0bad4a0efc30ac2858bbf3a2b1d9d281d342` | #311 merged | MERGED PR ASSOCIATION |
| `ci/laravel-mysql-compatibility` | `0aca41acaf8954c1336fae15311d608daa8c3ef6` | #289 merged | MERGED PR ASSOCIATION |
| `ci/macos-15-intel-runner-fallback` | `5e83c00991f543f24bafe36788ea1c87362934cc` | #312 merged | MERGED PR ASSOCIATION |
| `ci/required-pr-gate-20261116` | `68129ef63820a38d81fb5bf36b2e39bdaa8abc03` | #91 merged | MERGED PR ASSOCIATION |
| `ci/skip-release-when-backend-unconfigured-20261128` | `39a667afb24c15cfdd7e99723e5976d88219ecaa` | #215 merged | MERGED PR ASSOCIATION |
| `codex/ai-support-chat-ui` | `cf899086f2d56c667824e6420760da6292c4fee7` | #58 merged | MERGED PR ASSOCIATION |
| `codex/ai-support-roster-paste-analysis` | `d5518ea40266644121347234307960b21a91a2dd` | #61 merged | MERGED PR ASSOCIATION |
| `codex/app-shell-ux-redesign-plan` | `ffa81da1dd279a7cdc949b15efb80fb105f4b21c` | #59 merged | MERGED PR ASSOCIATION |
| `codex/compact-mobile-navigation` | `3f3b588e66b1f7b44a7223a9e7d6d71ea6faf7fb` | #60 merged | MERGED PR ASSOCIATION |
| `codex/configurable-break-relief-shift-rules` | `51d653acd7dab721beb9aaea8e63c4bec3e93b8d` | #55 merged | MERGED PR ASSOCIATION |
| `codex/harden-diskpath-workflow-20261019` | `96ee8502a9c4e8641493bc3b16ebb647a6a5ad82` | #21 merged | MERGED PR ASSOCIATION |
| `codex/hybrid-roster-ai-analyzer` | `75e8dfa18b9bee11002f83d0bd9ece5e00dab84a` | #57 merged | MERGED PR ASSOCIATION |
| `codex/pages-deploy-workflow` | `1b9c0694e9d4aff72d846dabb54fdf59ec990b27` | #35 closed (unmerged) | CLOSED UNMERGED PR |
| `codex/pages-deploy-workflow-clean` | `d044cd24164a36e79bd37a1e940fdecdcfa278be` | #36 closed (unmerged) | CLOSED UNMERGED PR |
| `codex/roster-global-knowledge-foundation` | `53120e902255f327e9094970da58b5ba88b53f6e` | #62 merged | MERGED PR ASSOCIATION |
| `codex/smart-roster-analyze-generator` | `03fbb72f4d4dc23170c862e375070edc655662ce` | #56 merged | MERGED PR ASSOCIATION |
| `codex/update-timeline-source-selection-options` | `acb6181aa53cf486ac7ccf0f24435c23a4b8daf0` | #2 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/adaptive-full-screen-workspace` | `5785d73dead0bbc218bdb193df9a6875a1cce6b5` | #297 merged | MERGED PR ASSOCIATION |
| `docs/add-google-workspace-setup-html` | `a4fa99fa5796decef755c5050431572a43f11f50` | #48 merged | MERGED PR ASSOCIATION |
| `docs/backend-evolution-foundation-20261125` | `589b6dac38da97f8ef996670ffd46dba20134598` | #182 merged | MERGED PR ASSOCIATION |
| `docs/backend-production-readiness-reconcile` | `65d9606ae3a29f27622b69e5cf386181d06b8fa2` | #290 merged | MERGED PR ASSOCIATION |
| `docs/completion-register-and-release-runbook-2026-12-02` | `378b0de0d7e8222a3a1c8f7a2fc917ee88ae0259` | #285 merged | MERGED PR ASSOCIATION |
| `docs/current-main-audit-20261123` | `44306615043f49870e35608c30b9934f766a9b03` | #169 merged | MERGED PR ASSOCIATION |
| `docs/current-main-documentation-tree-20261125` | `5ef2151f99b13fb9a294f5b0438f7ff282984296` | — | NO PR ASSOCIATION |
| `docs/current-main-documentation-tree-20261125-v2` | `db7d5a1318828f398c5e7bbaf8ba188b032fb9a7` | #188 merged | MERGED PR ASSOCIATION |
| `docs/current-main-reconciliation-20261128` | `3848a6ff2f4f5c816fab494473c30f40fdbfb0d4` | #216 merged | MERGED PR ASSOCIATION |
| `docs/e2e-onepass-completion-protocol-20261130` | `9839ffcc0e0b5345aa5b9fe9f454017788edca34` | #253 merged | MERGED PR ASSOCIATION |
| `docs/employment-compensation-model-2026-11-29` | `2bc0b922f040852441b11f8c8e3acb3290982a79` | #241 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/end-to-end-audit-refresh-20261122` | `97c41070c90d6b404f1474f7f66ccd5ddcfcc073` | #166 merged | MERGED PR ASSOCIATION |
| `docs/end-to-end-sync-completion-plan-2026-11-26` | `53c716fe1c4e1ff2a4067ec29848fd683ab4db30` | #195 merged | MERGED PR ASSOCIATION |
| `docs/end-to-end-sync-execution-checkpoint-2026-11-26` | `bfec114add52ef1fc282ae804f041ae06dcd931c` | #197 merged | MERGED PR ASSOCIATION |
| `docs/flexible-workforce-scheduler-foundation` | `2151a099b09332751489f8d7487926dd8a4ed264` | #86 merged | MERGED PR ASSOCIATION |
| `docs/full-repo-reconciliation-current-main-20261201` | `84aa1878988527e4e038a58045262d7f5ba02d69` | #265 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/google-function-acceptance-matrix-20261128` | `6f67b968257a4e7f5867820d4a0159c272733041` | #223 merged | MERGED PR ASSOCIATION |
| `docs/governance-refresh-after-pr315` | `94633dba0fe4bf260f10af637b7ce3ce828da986` | #317 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/laravel-production-readiness` | `b353196dd645433580f1a5a719ca810028c45806` | #288 merged | MERGED PR ASSOCIATION |
| `docs/live-project-status-20261128` | `2de3053428cef6c8c400ca64e33f9b7b458607fc` | #213 merged | MERGED PR ASSOCIATION |
| `docs/live-work-index-post-261-20261201` | `9750d2b98bb236c7b632c66568648dda4bfe0c59` | #263 merged | MERGED PR ASSOCIATION |
| `docs/live-work-index-reconcile-20261201` | `3d0cfc9e104a5ff1b0717d89a9ff94c5cb2fa2ea` | #262 merged | MERGED PR ASSOCIATION |
| `docs/master-execution-roadmap-20261128` | `6a8f6b1656b3586ea9bc0e27fada2650781d4595` | #218 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/master-roadmap-mainline-20261128` | `990dc49cbf1ead395c8a097d3794a19328dca32e` | #219 merged | MERGED PR ASSOCIATION |
| `docs/post-228-merge-checkpoint-20261128` | `d4e463ffd6c196940be74603b635bf54e30908b8` | #229 merged | MERGED PR ASSOCIATION |
| `docs/post-merge-status-20261120` | `b82ec3ab0ae429699401da433d804a73eddd42dc` | #155 merged | MERGED PR ASSOCIATION |
| `docs/post-merge-status-20261122` | `e1c0056b7341539570724d5cb1a60182fdeee539` | #160 merged | MERGED PR ASSOCIATION |
| `docs/project-completion-audit-20261127` | `2eddbe0060aa42c8f39ff18506c904ed0b164964` | #209 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/project-reconciliation-work-breakdown-2026-12-04` | `3557382848586887952690e3e65c0a8b6329f644` | #305 merged | MERGED PR ASSOCIATION |
| `docs/read-only-roster-import-scope` | `38dfe07da667ec6ee3f91cd1dcaa199eebce2434` | #294 merged | MERGED PR ASSOCIATION |
| `docs/reconcile-after-membership-audit-20261124` | `0eb0ed1254554075f911d0bdd1d6d18ed3039704` | #178 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/reconcile-calendar-live-status-20261128` | `aa2ef9440b37b6575563e404f7e56ae776b6b738` | #228 merged | MERGED PR ASSOCIATION |
| `docs/reconcile-current-status-2026-11-27` | `ea8a95be5444d7347a22c80cd1da349114b4bde1` | — | NO PR ASSOCIATION |
| `docs/reconcile-live-work-index-2026-12-02` | `2f071c28aaccb0b72450c75f60db06b7ef85fcb4` | #275 merged | MERGED PR ASSOCIATION |
| `docs/reconcile-master-work-index-2026-11-30` | `b1cf2920d9866b8cba94854b195dba057581af8f` | #250 merged | MERGED PR ASSOCIATION |
| `docs/reconciliation-baseline-2026-11-30` | `57fcc1e37ba30a3f541386fc67b3278eb8352a1e` | #256 merged | MERGED PR ASSOCIATION |
| `docs/recovery-matrix-canonical-schedule-backup` | `396759e1e5a72cd7ed694c0057e4f6a011b4addb` | #293 merged | MERGED PR ASSOCIATION |
| `docs/refresh-implementation-status-20261123` | `b1beba068d6ac5f592f05bb453b850ee7353345b` | #172 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/refresh-live-index-after-pr-266` | `562b81f77aea6b4ba527451ea128b31ed7c4e191` | #267 merged | MERGED PR ASSOCIATION |
| `docs/refresh-main-checkpoint-2026-11-29` | `7d43d068b2ead5ebf4df97d1146274b00b09d763` | #240 merged | MERGED PR ASSOCIATION |
| `docs/refresh-readme-install-usage` | `14f0c7d89dc87c6d37c74044d8f60d1cd0bf4929` | #47 merged | MERGED PR ASSOCIATION |
| `docs/repair-installation-user-guide` | `371323cecefd7758025651b0a9b714a740dc367b` | #18 merged | MERGED PR ASSOCIATION |
| `docs/repository-completion-index-20261120` | `14a5f9b92b496c176e03498f087b7fe51569e973` | #150 closed (unmerged) | CLOSED UNMERGED PR |
| `docs/repository-completion-mainline-20261120` | `28ed8abfdd3a97cbcce2fd61d8c88ae6633a187f` | #153 merged | MERGED PR ASSOCIATION |
| `docs/roster-configuration-sync-roadmap` | `e3621aa3b63b373f7d1e0b4716114353e5ba8db7` | #80 merged | MERGED PR ASSOCIATION |
| `docs/roster-phase7-evidence-20261118` | `3bb3481ff5144fc676be82c1e9b27c2a8ef7ba28` | #109 merged | MERGED PR ASSOCIATION |
| `docs/universal-roster-ingestion-reconciliation-2026-11-26` | `d8713d1a11e474f091a7d714ba318f77a38f713e` | #194 merged | MERGED PR ASSOCIATION |
| `docs/universal-roster-intelligence-masterplan-2026-11-24` | `2234acde95dbe616225c051eafa2da15ff963547` | — | NO PR ASSOCIATION |
| `e2e/calendar-provider-pagination-20261205` | `d0192deb462b6106a6c9c7cd94102c21ac35db3c` | #323 merged | MERGED PR ASSOCIATION |
| `e2e/ci-run-transaction-calendar-journey-20261205` | `58b791162d4ce6736b0d62d78f0839530ac78d8b` | #321 merged | MERGED PR ASSOCIATION |
| `e2e/roster-to-backend-calendar-preview-20261205` | `f3ad57830061e41e99eb66d75ce6eedafdce621c` | #320 merged | MERGED PR ASSOCIATION |
| `e2e/sec01-protected-api-route-matrix-20261205` | `6ea28df9d1b16e72b2164767cc0b68d8b4b0aa96` | #319 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-monthly-roster-reader` | `008cb7512b86ae9eb0358a57df422b2d3c107db8` | #70 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-monthly-roster-toolbar` | `1528cc3e80a9b265e83a02f3e92ae00c4275e46f` | #314 merged, #303 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-page-content-spacing` | `3be521c83425852899fb997bbc989e935a13cd91` | #304 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-roster-table-resizing` | `3faf2756acf2aacde17a0903cc159694416f18a4` | #302 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-roster-table-workspace` | `306a57a7d3d0a7f2d1a2901bad9927a5a0a56d78` | #301 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-workspace-appbar` | `7220554c5eb5dd6fcf4924d9f5c094acd569ad96` | #299 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-workspace-focus-mode` | `6cad8a1deca9debbd6a7bc0fcde299636ad780b7` | #300 merged | MERGED PR ASSOCIATION |
| `feat/adaptive-workspace-navigation` | `7d4b6247313d604824f9e4de29e985121397f6e6` | #298 merged | MERGED PR ASSOCIATION |
| `feat/ai-provider-research-foundation` | `49c4d0d5b4fa883193a04763acd2a4e3c7cc7bfb` | #66 merged | MERGED PR ASSOCIATION |
| `feat/ai-roster-import-support` | `486a4e7d7ff167ea1c00d8e1b7ed134f8cfb892b` | #42 merged | MERGED PR ASSOCIATION |
| `feat/api-normalized-error-envelope` | `5f74c09c690ceb656fdfdbc839eba411ff45ef3a` | #280 merged | MERGED PR ASSOCIATION |
| `feat/api-request-correlation-contract-2026-12-04` | `6ba8c2c13f67de386e24a54aa7b1c8ad71afcab7` | #307 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/api-request-correlation-contract-20261204` | `aa7395601307be0b30a707fd289bce62f9b68a98` | #306 merged | MERGED PR ASSOCIATION |
| `feat/authoritative-roster-timezones-20261129` | `66fbe86829ca177351d74addeaae926843802fe3` | #233 merged | MERGED PR ASSOCIATION |
| `feat/auto-analyze-roster-import` | `bbadef46e4ff1b1e3fdadc8c94d54dbcdbcf5bb4` | #46 merged | MERGED PR ASSOCIATION |
| `feat/backend-shift-pay-calculation-snapshots-20261125` | `a322399dc6293aba5ea83bead9a4d977732005b6` | #184 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/backend-shift-pay-persistence-20261125` | `a25fc4ea3e062e292774d758b241927b94f3c121` | #183 merged | MERGED PR ASSOCIATION |
| `feat/calendar-sync-reconciliation-20261125` | `98ed7af4ad15b28aef2d7cee75c20b5d66c1cc18` | #185 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/calendar-sync-reconciliation-mainline-20261125` | `5145f79fc309d3f34b70273addaeb16f5d1574b4` | #187 merged | MERGED PR ASSOCIATION |
| `feat/calendar-sync-workflow-entry-20261118` | `aa513a0a3fa44f1a14215ba0bdf222a3913a3105` | #114 merged | MERGED PR ASSOCIATION |
| `feat/canonical-schedule-backup-artifacts` | `6230488e96fc886798c200a6461cd53abe78a4a8` | #292 merged | MERGED PR ASSOCIATION |
| `feat/central-shift-code-registry` | `842a80287a8a49f502d103809972a044f7fc90b6` | #295 merged | MERGED PR ASSOCIATION |
| `feat/cropped-image-roster-import` | `eb87c2a53bc6fe5cf9ac6062e714e1de746bbf08` | #296 merged | MERGED PR ASSOCIATION |
| `feat/cropped-image-roster-vertical-layout` | `23a006de766e4ea22220570e85b809719d172181` | #310 merged | MERGED PR ASSOCIATION |
| `feat/cross-platform-runtime-automation` | `d6933fb9bcc94e9882af0f8eb80ed5ce75d9d5b8` | #156 merged | MERGED PR ASSOCIATION |
| `feat/customizable-navigation-layout-20261128` | `c13e811ae16d05a91f1ae5443623e246e1246713` | #224 merged | MERGED PR ASSOCIATION |
| `feat/devcontainer-quickstart` | `7c95f4c06f27397209bef870766a20b1f625f308` | — | NO PR ASSOCIATION |
| `feat/docs-audit-history-v1` | `ca013cb765ae65682562fbd827bac76adcfcf784` | #259 merged | MERGED PR ASSOCIATION |
| `feat/docs-backup-restore-v1` | `d6f4d6cde74b58778a7e40d0a304c2d38cd283a7` | #261 merged | MERGED PR ASSOCIATION |
| `feat/docs-folder-tree-v1` | `8acbcdf9a5abfb6c1c40df7f13af6a8c1de944b4` | #260 merged | MERGED PR ASSOCIATION |
| `feat/docs-safe-markdown-renderer-v1` | `d6828210d042f3e53d99e32ad88bdf8cd4f2d7a6` | #258 merged | MERGED PR ASSOCIATION |
| `feat/documentation-library-api-v1` | `5a13942e83b646480fec85b535438f8a0db934d8` | #257 merged | MERGED PR ASSOCIATION |
| `feat/effective-shift-transaction-schedule-integration-20261119` | `f353e70fd99c2937056459cfe46b7d12aa0f470d` | #124 merged | MERGED PR ASSOCIATION |
| `feat/employee-alias-resolution-20261127` | `3f482b28aa676d3af6b0f81cde90205e6727a597` | #208 merged | MERGED PR ASSOCIATION |
| `feat/employee-directory-google-sync` | `aed3529222b33536924c6bcb8762e16896c5eabc` | #12 merged | MERGED PR ASSOCIATION |
| `feat/employee-match-review-20261118` | `da0569943aa01b82cb6df2721cce6183da1b84c0` | #105 merged | MERGED PR ASSOCIATION |
| `feat/first-login-shift-audit-timeline` | `bfd9f9bf6b6ddbe3ebfb1f4c0739ab544e24fd18` | #20 merged, #19 closed (unmerged) | MERGED PR ASSOCIATION |
| `feat/flexible-google-sheets-source-selection-20261019` | `8326e70024cc1e4ae8589fb16d6e6ede27937969` | #22 merged | MERGED PR ASSOCIATION |
| `feat/flutter-platform-build-workflows` | `a40fccc3b4c588ad71273c7cfb638b78a8414e24` | #14 merged, #13 merged | MERGED PR ASSOCIATION |
| `feat/flutter-server-calendar-verification-20261129` | `74befe170125232ed0169d1fbb792530135c02a4` | #237 merged | MERGED PR ASSOCIATION |
| `feat/flutter-shift-transaction-timeline-20261117` | `3b9b14168ab254c5c4a882f553c6827a63f3d310` | #94 merged | MERGED PR ASSOCIATION |
| `feat/full-width-roster-workspace-20261118` | `eb29be0dd6ef1bbe1a128fd01ee8f362a72e1012` | #108 merged | MERGED PR ASSOCIATION |
| `feat/generation-preview-approval-20261127` | `a976a21da4acabe32eb5ab5787f4914fcf9eaa86` | #202 merged | MERGED PR ASSOCIATION |
| `feat/google-integration-gateway-wiring-20261128` | `72b33f3b7e516e38d97b3ec27c696f6105ec9311` | #222 merged | MERGED PR ASSOCIATION |
| `feat/google-oauth-app-managed-setup-20261128` | `46b0ae9a2a8be1ffdb40890bf0d4638e94d27d3c` | #220 merged | MERGED PR ASSOCIATION |
| `feat/google-oauth-one-tap-sync` | `ac5f827f1d35f5719b2626012e2a2333797f8b1b` | #37 merged | MERGED PR ASSOCIATION |
| `feat/grid-import-readback-verification-20261127` | `022a10b3671d0e1c166d4f2a06705002114fe8cc` | #206 merged | MERGED PR ASSOCIATION |
| `feat/history-restore-workflow-20261127` | `153b7bffb8afc602ffcd3f6eeadbb4eabdb6eb07` | #204 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/import-employee-review-20261118` | `8a097f5c8f1a9f5a6d0d271318ac2818271b4a38` | #106 merged | MERGED PR ASSOCIATION |
| `feat/import-review-row-corrections-20261117` | `b833b794703f958acbbe69a0f7e2ef50dbb35e61` | #100 merged | MERGED PR ASSOCIATION |
| `feat/import-row-staging-decisions-20261118` | `bc95d8df78db33d07f4a46634382edd8fb00ab9f` | #111 merged | MERGED PR ASSOCIATION |
| `feat/import-staging-review-integration-20261118` | `8c52418d642a39fccf287d41983e3eb8a0d35a02` | #112 merged | MERGED PR ASSOCIATION |
| `feat/import-staging-review-ui-20261118` | `e6909c504041ee2e0712adca560f43439ce77105` | — | NO PR ASSOCIATION |
| `feat/import-staging-row-decisions-20261118` | `215fae2b401a19154e0267f3a8f1626fa203e051` | #110 merged | MERGED PR ASSOCIATION |
| `feat/isolated-universal-generator-adapter` | `58c3e03a7e990d062538d788633812202be9b969` | #74 merged | MERGED PR ASSOCIATION |
| `feat/legacy-shift-parser-template-catalog-20261117` | `625e272d25d0680de1f627ec1fa932e0b2c8325b` | #98 merged | MERGED PR ASSOCIATION |
| `feat/load-persisted-shift-templates-into-roster-parsers-20261117` | `e5651d9607d29e6c0a780cf06ec5776b0bd4a6f7` | #99 merged | MERGED PR ASSOCIATION |
| `feat/membership-audit-history-20261123` | `38ca4484f56fe60da06da3f456993b6a2fb7e577` | #167 merged | MERGED PR ASSOCIATION |
| `feat/merged-roster-header-resolution-20261127` | `227927c2b24d5f3b81d05e45216d8dc66147fdcc` | #207 merged | MERGED PR ASSOCIATION |
| `feat/modern-clean-schedule-ui` | `d72925d87c086fa62e2220e97fd59d8cd30dcca3` | #17 merged | MERGED PR ASSOCIATION |
| `feat/monthly-roster-diagnostics-preview` | `696f0d6431846860f32dbda4d1335f4ae6f91822` | #68 merged | MERGED PR ASSOCIATION |
| `feat/multi-sheet-roster-scan-20261119` | `14ce91eb9050ec87901a605110a06a27f0eb2f5a` | #130 merged | MERGED PR ASSOCIATION |
| `feat/notification-outbox-foundation-20261125` | `e58313c304346c2ca68089bfc89c829eb3f3a301` | #191 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/notification-outbox-request-correlation-2026-12-02` | `341bdee7cb1617037ec6702446601c608f36a8ed` | #282 merged | MERGED PR ASSOCIATION |
| `feat/organization-member-management-20261122` | `02cc4a98f724431885d2a1f3521a1ccd56f21dcf` | #164 merged | MERGED PR ASSOCIATION |
| `feat/organization-membership-audit-ui-20261123` | `cf0554b57f77b3aa43183642dce1f56103b82aa8` | #170 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/organization-membership-audit-ui-current-main-20261123` | `16f57fc562d15a04abdaa5fc3bd6f017d9d89137` | #171 merged | MERGED PR ASSOCIATION |
| `feat/organization-schedule-sharing-contract` | `5e047caecdacc53c1d49a77f3003e02503bacbcd` | #291 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/persist-calendar-sync-identities-20261129` | `b19bd35a38b0b11dea50e99dadce45f2e9bd71fb` | #234 merged | MERGED PR ASSOCIATION |
| `feat/personal-statement-exports-2026-11-30` | `10ed7d51f9b7b03a3bed755500f355b385689193` | #251 merged | MERGED PR ASSOCIATION |
| `feat/preview-only-selection-review-20261117` | `2250f8484f052e3f8f567463812a7e4340981aa5` | #101 merged | MERGED PR ASSOCIATION |
| `feat/publish-local-only-web-mode` | `f68050509c2b60c840abf743009a4b1968cead1b` | #286 merged | MERGED PR ASSOCIATION |
| `Feat/rebase-line-merge` | `a857cebb79c02a2f22abe2ce3dec551154744624` | — | NO PR ASSOCIATION |
| `feat/relationship-moved-between-slots` | `c5ba0050a0c9cfbeafd18487cc1adefa06776564` | #90 merged | MERGED PR ASSOCIATION |
| `feat/roster-axis-orientation-foundation` | `c4c6cbc17da56bfcda6068c28b8db0f9f131c056` | #198 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/roster-axis-orientation-main` | `5d6906e1b6f938604ba665e2a0963a8d4320bf36` | #199 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/roster-configurable-layout-rules-20261116` | `d63c13be15ed36d7b1422a85b7815d6748ea8eae` | #93 merged | MERGED PR ASSOCIATION |
| `feat/roster-date-anomaly-guard-20261119` | `e48904dbece865dac160ecb63e68ee5a9dcd4e8d` | #131 merged | MERGED PR ASSOCIATION |
| `feat/roster-date-first-two-phase-generator` | `6eccfa1e66820c56e108d5a963bb567ba012bd81` | #89 merged | MERGED PR ASSOCIATION |
| `feat/roster-display-customization-2026-11-30` | `d10b35b91f6743e70e0bc5b2006c27d626f3e44c` | #254 merged | MERGED PR ASSOCIATION |
| `feat/roster-orientation-review-override-20261127` | `c9f85011f6fcc09c4c9d05db03596d24493ca440` | #205 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/roster-shift-template-adapter-20261117` | `55efc74aa518809af09c5892b22ed529589db653` | #97 merged | MERGED PR ASSOCIATION |
| `feat/roster-source-navigation-history` | `2792576f583c9f808e92a339a89db95097d8124e` | #71 merged | MERGED PR ASSOCIATION |
| `feat/roster-transactions-timeline-recon-20261123` | `d28f77252b2535c5e9ccc39b71478d605e86cbe2` | #173 merged | MERGED PR ASSOCIATION |
| `feat/roster-universal-layout-acceptance` | `fb670c84d2ec521f7356342b0147777d6b4f0602` | — | NO PR ASSOCIATION |
| `feat/sce-3-0-platform-roadmap` | `3f0aa3610746b53a57398ff62b3f0f2c0c8a28df` | #43 merged | MERGED PR ASSOCIATION |
| `feat/sce-dashboard-summary-tests` | `fcdc7470045288e7041e743d8150717250aded54` | #44 merged | MERGED PR ASSOCIATION |
| `feat/semantic-calendar-colors` | `2d7052f1a605405032a76844852554ad0da6a330` | #4 merged | MERGED PR ASSOCIATION |
| `feat/server-google-calendar-event-verification-20261129` | `ef1cd228da5b47b76e58e484b602c71b065b8dde` | #236 merged | MERGED PR ASSOCIATION |
| `feat/shared-request-correlation-flutter-20261124` | `2cd836efbece6442ab9a8c92e4f61d94c3737611` | #176 merged | MERGED PR ASSOCIATION |
| `feat/shift-code-registry-resolver` | `3a217fdaf2cd7ea6992d2277609d1af46169f9f5` | #309 merged | MERGED PR ASSOCIATION |
| `feat/shift-day-pay-rules` | `68c3feed7292bbdc2776b06a0e450d29354d70c7` | #52 merged | MERGED PR ASSOCIATION |
| `feat/shift-exchange-roster-ownership-history-20261119` | `4cb96b544debebc71b061cca35d4c6c4802427ce` | #134 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-assignment-bound-snapshots-2026-11-29` | `4d6cb8d2c989cc14e24318d9d9738c40329de245` | #244 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-calculation-correction-history-2026-11-30` | `a7362f2d8f0fe2f221db59418619363b4b702102` | #246 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-calculation-snapshots-mainline-20261125` | `8d66838894e749c6de1eb3f657783b5be6539a97` | #186 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-correction-history-ui-2026-11-30` | `0b8d7cb77177b42ea4f20821f06b1e07c64898b2` | #247 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-employee-self-service-2026-11-30` | `9a83b72c89e1adf1b97a19bd8e9dfe9bb5b234c4` | #245 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-fulfillment-evidence-20261129` | `db3ed68d12981298ceb20029f156c142d21b4c4c` | #230 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-monthly-statement-core-20261127` | `490dc0fdddb43eca234718a76142819e71f6208a` | #203 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-personal-estimates-2026-11-30` | `4db6180fad0ef151de3480d2a6e5fa77db6ddef2` | #248 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-personal-statements-2026-11-30` | `e3832ea1d3b557da21ec35d73144760e91aff0fb` | #249 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-profile-storage-20261124` | `a0e947fd73a79ffd720d2eb25c16ec32d071ac37` | #181 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-source-assignment-verification-20261129` | `986eed3f47006fe0d7ad8630c6bf6062aad8f20a` | #232 merged | MERGED PR ASSOCIATION |
| `feat/shift-pay-transfer-evidence-mapping-20261129` | `ffbce10bc5e12ec28ba89e4c9a53bd6cd9349e42` | #231 merged | MERGED PR ASSOCIATION |
| `feat/shift-transaction-api-mutations-20261119` | `86762ab9efacdf3fe4f184adffcb909f345a6e6f` | #119 merged | MERGED PR ASSOCIATION |
| `feat/shift-transaction-ledger-api` | `8adaaa6b7de20ee4958bf31db3acffcf636de9cf` | #88 merged | MERGED PR ASSOCIATION |
| `feat/shift-transaction-participant-directory-20261119` | `fb68631579e11d35e7182dd796b12f1decd0a0be` | #121 merged | MERGED PR ASSOCIATION |
| `feat/shift-transaction-schedule-projection-20261119` | `db49757b59cd8c1a79b133b92455eabd563f2a4f` | #122 merged | MERGED PR ASSOCIATION |
| `feat/shift-transaction-structured-calendar-events-20261125` | `a635d3b133c4f6ee8a9def6c77b842f60b11d623` | #190 merged | MERGED PR ASSOCIATION |
| `feat/shift-transaction-workflows-ui-20261119` | `912abcca5c85c7121b1b835299e7980cdf669795` | #123 merged | MERGED PR ASSOCIATION |
| `feat/three-mode-shift-pay-and-public-auth-20261124` | `d523372ce47742e695d57fa08de55d1d468ea6ef` | #180 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/timeline-archive-resumable-sync` | `0d3d809d50ad49fb46e98662b70ae70a3a4fb781` | #54 merged | MERGED PR ASSOCIATION |
| `feat/timeline-historical-sync-button` | `9fb51844e9f3959daecec43db41c67771b25b440` | #41 merged | MERGED PR ASSOCIATION |
| `feat/transaction-calendar-preview-fulfillment-20261119` | `40442724e35e852207724939d93a5d495e7efd9c` | #125 merged | MERGED PR ASSOCIATION |
| `feat/transaction-participant-resolution-20261119` | `950b1b5c26adb7a58ef201ec43aee86e9e2578f7` | #120 merged | MERGED PR ASSOCIATION |
| `feat/transaction-timeline-detail-20261119` | `d9d8c71c49f99806274ea143e5fae64b51b2a7fb` | #126 merged | MERGED PR ASSOCIATION |
| `feat/unified-google-auth-cross-platform` | `34d65e462ff6c48c5434791112b82cb28f98f180` | #63 merged | MERGED PR ASSOCIATION |
| `feat/unified-google-integration-scopes-20261128` | `3281f9d89fc5dc2589cc925cc2f1a11ad95ec047` | #221 merged | MERGED PR ASSOCIATION |
| `feat/universal-roster-axis-parser-2026-11-27` | `f88e94d9978820d568da8f73f417ed78ab9f2bfa` | #200 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/universal-roster-grid-reconciled-2026-11-25` | `b00a98dfcde0d37c4d4f92554090184794798031` | #192 merged | MERGED PR ASSOCIATION |
| `feat/web-push-background-notifications-20261123` | `b1235497926918c9040d6e8bd7225ac837fa7a39` | #168 merged | MERGED PR ASSOCIATION |
| `feat/year-calendar-overview-20261122` | `fa5ed81675df3ba50aea8bc2a1979c0595d82901` | #163 closed (unmerged) | CLOSED UNMERGED PR |
| `feat/year-calendar-overview-main-20261122` | `912b1537c4a3286a3c02b5fe1b0907143581e17d` | #165 merged | MERGED PR ASSOCIATION |
| `feature/organization-member-approval` | `fa965658b306590da47140b79652a9561fd45004` | #82 merged | MERGED PR ASSOCIATION |
| `feature/shift-transaction-api` | `3cd1ee7963000ec5045b95ca08ce49a935648cd1` | #79 merged | MERGED PR ASSOCIATION |
| `feature/shift-transaction-foundation` | `1fe1d0820125c7f58439c519cc04beb6d51fea75` | #78 merged | MERGED PR ASSOCIATION |
| `fix/api-error-request-id-body` | `d23add35624c3efe6a725a62f704fc703c116b9a` | #269 merged | MERGED PR ASSOCIATION |
| `fix/audit-log-actor-attribution` | `4e728a0c660791a33634ad2b89bf5476944aaca8` | #51 merged | MERGED PR ASSOCIATION |
| `fix/backend-google-token-security-and-ci-20261120` | `0e91d9ca5df1a16d362f25362c68de8c315c127e` | #147 merged | MERGED PR ASSOCIATION |
| `fix/calendar-sync-etag-concurrency-2026-11-26` | `6128c97984bbd8bb15e2a0758498f5fc28c792bf` | #196 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/calendar-sync-insert-idempotency-20261120` | `e1fa55dfb6335e23e595d7c24bc6da0328bda4de` | #148 merged | MERGED PR ASSOCIATION |
| `fix/calendar-sync-stale-preview-guard-20261128` | `134e067d8870de4aea3ceb66698ef2754a93a4cb` | #226 merged | MERGED PR ASSOCIATION |
| `fix/calendar-sync-three-month-lookback` | `9e0450fee6dc8227a2fe170e43f60d092c4e4a46` | #85 merged | MERGED PR ASSOCIATION |
| `fix/calendar-verification-history-panel-20261129` | `df42551ff600733296e7c51197cb5a9bd4a566c7` | — | NO PR ASSOCIATION |
| `fix/calendar-verification-history-panel-current-20261129` | `4cfd094bd9d1936201e78ac1a3801e827ae3f324` | — | NO PR ASSOCIATION |
| `fix/calendar-verification-history-panel-trailing-dup-20261129` | `2d72218136220a99b9da40d607b57106389f0459` | — | NO PR ASSOCIATION |
| `fix/ci-cancel-obsolete-xcode-runs` | `6173905dfaf775375a16284b8eead3fe9c029726` | #281 merged | MERGED PR ASSOCIATION |
| `fix/ci-linux-apt-retry` | `549c69a94215535809cb610fc419627a968face0` | #272 merged | MERGED PR ASSOCIATION |
| `fix/ci-retry-cancelled-xcode-runs-2026-12-02` | `4dc9d5265475ecda106c0e077e5a28dd7c717e65` | #284 merged | MERGED PR ASSOCIATION |
| `fix/ci-retry-unstarted-xcode-jobs` | `6c9dfff5769ef665c01e92e7bdbefbaabc0c0c7f` | #274 merged | MERGED PR ASSOCIATION |
| `fix/ci-skip-stale-xcode-retries` | `428fb8d61a58a49a88485d4aeb7578382894ee12` | #277 merged | MERGED PR ASSOCIATION |
| `fix/configure-google-web-client-id` | `b3e21e0c1719a24adcbadd1897fb7a22754af72d` | #40 merged | MERGED PR ASSOCIATION |
| `fix/core-pr-gate-match-exact-head-20261129` | `253e4a0ca9499c544207d03f3cc8ccefe10581d5` | #238 merged | MERGED PR ASSOCIATION |
| `fix/date-first-hospital-roster-parser-e2e` | `8b41ebe63db56d4256991d0d2850d0cb34db6901` | #116 merged | MERGED PR ASSOCIATION |
| `fix/diskpath-count-after-pr27` | `8d3f2fe44f7c3d32599a4e16d64fa5a56a361cda` | #30 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/diskpath-manifest-refresh` | `df7dfe694d23695e62cc1798589323e8d4f4e65f` | #159 merged, #157 merged | MERGED PR ASSOCIATION |
| `fix/diskpath-manifest-refresh-v2` | `6df6734b264115ccf3099a6f3d2d989eab4e717d` | #266 merged | MERGED PR ASSOCIATION |
| `fix/documentation-api-error-correlation` | `1b21d8bfa98ab2b8232f57f3f64d34133eb7aabf` | #278 merged | MERGED PR ASSOCIATION |
| `fix/empty-roster-sync-diagnostics-20261120` | `a041f5b8fdf8fb5ea0cd04c69aec540cf5fcebca` | #136 merged | MERGED PR ASSOCIATION |
| `fix/explicit-calendar-sync-confirmation` | `b45b46213b9491b82e096878cdb4b48295a4d200` | #81 merged | MERGED PR ASSOCIATION |
| `fix/final-gate-evidence-wait-window` | `7a192d1dc0334906a5b70ca66f5d23fc21cff661` | #15 merged | MERGED PR ASSOCIATION |
| `fix/final-gate-local-only-deploy-evidence` | `1c858982c34191c07387e32535a72468eeb35153` | #287 merged | MERGED PR ASSOCIATION |
| `fix/final-gate-report-pages-deployment-state-20261128` | `76cf908e4caebd7a94ce91daf189d80c78b2d59c` | #217 merged | MERGED PR ASSOCIATION |
| `fix/final-gate-single-collector` | `81512600b1eee42c038f5cf072807c0ed295a0f8` | #16 merged | MERGED PR ASSOCIATION |
| `fix/final-gate-web-workflow-source-20261128` | `d95e57e5f336eeb6ef300c88c04b0ad14da20b27` | #227 merged | MERGED PR ASSOCIATION |
| `fix/full-week-cross-month-views-20261122` | `c5d5baf3530a07f82c813617a03461896e111ff8` | #162 merged | MERGED PR ASSOCIATION |
| `fix/github-pages-deploy` | `8913e2fcf6b67af0f852a3cde4d988c497c157ec` | #33 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/github-pages-deploy-1` | `963b99662c66330e956940bf027164799a724d42` | #34 merged | MERGED PR ASSOCIATION |
| `fix/google-api-request-timeout` | `a0723622b5e33905c70fec3d8d3df5509cbb1fb7` | #3 merged | MERGED PR ASSOCIATION |
| `fix/google-calendar-incremental-write-consent-20261128` | `daa4c184658265bd803f5313bb2b00e233d4fa4c` | #225 merged | MERGED PR ASSOCIATION |
| `fix/google-sheets-picker-deselect` | `8cb47e6c496c88304463c5a6a355a1ea4c931fb4` | #27 merged | MERGED PR ASSOCIATION |
| `fix/google-sync-oauth-persistence` | `a0ec894c6365d356db2417546745d07c5e62594b` | #38 merged | MERGED PR ASSOCIATION |
| `fix/import-template-review-e2e-20261118` | `319ee846ae3a8b56c2734d509896789a3e8eff41` | #107 merged | MERGED PR ASSOCIATION |
| `fix/ios-macos-xcode-runner-labels` | `47969983f2a59f1ca38f7addef1b6c34fa3d00ae` | #273 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/laravel-ci-test-environment-20261120-v2` | `f762f0e200b73b7ef5662a24b53cbc04f6c67a83` | #146 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/laravel-ci-test-environment-file-20261120` | `8725ff7ac4ae9f871887a987ed73029d5070bb24` | #142 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/laravel-email-validation-length-guard-20261120` | `01a11d1c200e4b52a79ab58b6b50f3e7c8a1e7a5` | #149 merged | MERGED PR ASSOCIATION |
| `fix/live-preview-roster-diagnostics` | `1d9bf08c73b9d32469e31807e7b03f30bc8c2d43` | #69 merged | MERGED PR ASSOCIATION |
| `fix/macos-google-oauth-client-wiring-2026-12-02` | `d387086fa43f85f3f172e21daf837a0e5c77923b` | #283 merged | MERGED PR ASSOCIATION |
| `fix/monthly-roster-reader-audit` | `d4d6e10a49ea1f3d91966463af6d47a9645e6da7` | #67 merged | MERGED PR ASSOCIATION |
| `fix/monthly-roster-split-sections-20261120` | `43893b2808b83dc9086dc9a2dccfd6542e730b33` | #135 merged | MERGED PR ASSOCIATION |
| `fix/monthly-section-period-precedence` | `a897cf0f4038c4ed585a243c054ecfaf92ac63d0` | #76 merged | MERGED PR ASSOCIATION |
| `fix/monthly-sheet-calendar-sync` | `5958281330441086a4306d83118f02c3022c7e43` | #25 merged | MERGED PR ASSOCIATION |
| `fix/nov-dec-empty-calendar-preview-guard-20261119` | `dc551662ca2ee89e0d2a65c9c59d48ed956b32ec` | #129 merged | MERGED PR ASSOCIATION |
| `fix/pages-auto-deploy-and-verify-20261122` | `2a4fb37e4f6d9a703ec5952f53d0250d2705451a` | #161 merged | MERGED PR ASSOCIATION |
| `fix/pages-deploy-explicit-only-20261119` | `3cbb0791928a3e3beac7f36e5ded09fdbc82133c` | #117 merged | MERGED PR ASSOCIATION |
| `fix/personal-edition-first-login-setup` | `fd99f142e85f26553b14e483b5f48ee48fe23f22` | #23 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/personal-edition-first-login-setup-clean` | `6cc685a942ba117f2cb9a78e085805dd2156c8d1` | #32 merged | MERGED PR ASSOCIATION |
| `fix/personal-edition-first-login-setup-mainline` | `47db401c8aec5c2a277e4afcf1283797c45c00a2` | #24 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/pr134-history-panel-structure-20261120` | `ae7d3077050d326ffebb33fc6d3a77de742f9faf` | — | NO PR ASSOCIATION |
| `fix/preserve-roster-timeline-history` | `4fdb27e9ff48942d80f27b31ebed65cc341885b0` | #75 merged | MERGED PR ASSOCIATION |
| `fix/reject-fractional-roster-date-values-20261120` | `79dd98f5409a8d34ae73013ff8ed1922ea25a03c` | #139 merged | MERGED PR ASSOCIATION |
| `fix/research-os-bridge-runtime-port-20261124` | `e9cad2bbec474fa395ea310676c17ef69f295a13` | #177 merged | MERGED PR ASSOCIATION |
| `fix/restore-original-google-login-button` | `142eeff8a70c4ae04fd0b40dce4993e246666fe8` | #39 merged | MERGED PR ASSOCIATION |
| `fix/roster-month-context-precedence` | `bafd6ae7e66b3a32d06e9ff838f5f7fc38634e24` | #72 merged | MERGED PR ASSOCIATION |
| `fix/roster-month-selection-retain-all-periods` | `2b88db468bca9e928e6a7658c4104e6bfa1913d5` | #31 merged | MERGED PR ASSOCIATION |
| `fix/roster-period-heading-after-date-row-20261120` | `f36026e661441f87cb6b92e5d76a2b9b5127ae13` | #138 merged | MERGED PR ASSOCIATION |
| `fix/roster-source-buttons-connection-audit` | `730d46fc8c80419f8248a24fa560e41912074031` | #26 merged | MERGED PR ASSOCIATION |
| `fix/roster-sync-selected-month` | `c9a94184f059b028473c0add886ea929fbcfa189` | #28 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/security-google-token-audience-validation-20261120` | `8fd7034de57ae05a3f9122da33eee50fd92f2265` | #140 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/selected-month-roster-sync` | `39c18d274fc79c0e75c6e8195ed048b551a8cf1d` | #29 merged | MERGED PR ASSOCIATION |
| `fix/shift-pay-half-up-rounding-parity` | `affcc78b148b84a219271f80894681ab5fa34d62` | #279 merged | MERGED PR ASSOCIATION |
| `fix/shift-pay-rounding-parity-20261125` | `ca947bfc257016d0c843bacc623514f145ea68b9` | #189 merged | MERGED PR ASSOCIATION |
| `fix/shift-pay-rule-conflicts-2026-11-27` | `989400992c1b974adb89ab11e51e775a488aad41` | #201 merged | MERGED PR ASSOCIATION |
| `fix/sync-response-stream-timeout` | `9173562b98abd06cbddfb6985356878968cad027` | #49 merged | MERGED PR ASSOCIATION |
| `fix/timeline-date-first-revision-parser-20261119` | `6b34dc72c9abad691e3b1cffd9c14686681556c1` | #133 merged | MERGED PR ASSOCIATION |
| `fix/timeline-description-duplicate` | `b05f3f374962a78684433dac4d3ec1e445103275` | #64 merged | MERGED PR ASSOCIATION |
| `fix/timeline-history-gap-diagnostics-20261119` | `6c7be9b32ec678da9231405ce1d17d211878032f` | #132 merged | MERGED PR ASSOCIATION |
| `fix/timeline-newline-escaping` | `548fe00495ec3870fd92bf40b4138158d46ac3a7` | #65 merged | MERGED PR ASSOCIATION |
| `fix/timeline-partial-revision-failures` | `1491ce053a4edce26f2fe1bd3768fb364a620989` | #53 merged | MERGED PR ASSOCIATION |
| `fix/timeline-report-skipped-revisions-20261120` | `05a15e54741e334b2b0e18195e0ee203ae49fada` | — | NO PR ASSOCIATION |
| `fix/timeline-revision-429-backoff` | `440905f45e1b9562025cf29aa5b77f069edcfebc` | #45 merged | MERGED PR ASSOCIATION |
| `fix/timeline-revision-download-recursion` | `d7640ee3f0a4510c566ee909220201e27e293818` | #50 merged | MERGED PR ASSOCIATION |
| `fix/transaction-api-structured-errors` | `a443e033f508385b0ed1c2d6dd10d36dd02b692f` | #268 closed (unmerged) | CLOSED UNMERGED PR |
| `fix/transaction-api-structured-errors-rebased` | `044e9e22fd0802effbfc914378a24c06d8f6c3a7` | #270 merged | MERGED PR ASSOCIATION |
| `fix/transaction-history-month-filter-20261119` | `7255fc410fc54d911a46aab54588b9d7efa6035a` | #118 merged | MERGED PR ASSOCIATION |
| `fix/verify-recipient-effective-schedule-sync-id` | `a636657b9b62a71caa1a3ccbe7acdfb01985829a` | #239 merged | MERGED PR ASSOCIATION |
| `fix/web-push-https-and-request-correlation` | `3d55cae549fc92d067dac591473802765707f09a` | #276 merged | MERGED PR ASSOCIATION |
| `fix/wire-transfer-sync-identities-20261129` | `610cb94916e18ff379d5a38d69595e2160daba3a` | #235 merged | MERGED PR ASSOCIATION |
| `fix/xcode-runner-queue-coalescing-2026-11-25` | `20973ff9f48ae4476a74b060769cbab93821f5ea` | #193 merged | MERGED PR ASSOCIATION |
| `gov01/reconcile-mainline-330-20261206` | `ad06770fe91061306c94eb3ba9cb4f1f22de6705` | #331 merged | MERGED PR ASSOCIATION |
| `gov02/refresh-live-work-index-after-pr331-20261206` | `93ecee93eb64655991b68ed2310deeb0f31aaa0e` | #334 open | OPEN PR |
| `imp03/image-camera-capture-path-20261205` | `9efa535b3c70567079931a0bfee080788bc1df68` | #324 merged | MERGED PR ASSOCIATION |
| `imp03/image-ocr-date-order-diagnostics-20261205` | `3a6e82077db384bab442fc3ff00673b2e94abb12` | #322 merged | MERGED PR ASSOCIATION |
| `integration/calendar-sync-notifications-on-main-20261128` | `2f4aaab0bf4593fbf5fe4613d45b1373dc193f16` | #212 merged | MERGED PR ASSOCIATION |
| `integration/history-restore-on-current-main-20261128` | `de7f252ef059dfe5a7d31dc59a82b2256e58c065` | #211 merged | MERGED PR ASSOCIATION |
| `integration/roster-orientation-on-main-20261128` | `f39d27e97c142bc1560aed4d3978d1d9cd0614a8` | #210 merged | MERGED PR ASSOCIATION |
| `main` | `91c47b36462c05338cb71a8b2492813e9da76b80` | #9 merged, #8 merged | MERGED PR ASSOCIATION |
| `patch-1` | `2264e59db8f5776176d71dd2abb705f37973317d` | — | NO PR ASSOCIATION |
| `perf/timeline-background-after-roster` | `67264d0e7da05b2017087c09a36edf0beffd8fde` | #87 merged | MERGED PR ASSOCIATION |
| `perf/timeline-lazy-refresh-runtime-guard` | `fafdf88ae6b104156f933e7c2e95757070dbd286` | #77 merged | MERGED PR ASSOCIATION |
| `phakphum12345-chore/auto-generate-diskpath-md` | `220fc275b8d30d9adc4c15a39259d3eef1bb2b56` | — | NO PR ASSOCIATION |
| `phakphum12345-Generate-the-canonical-DISKPATH` | `f92156efb8499a6c5ff124e0576a681c6363449d` | #6 merged | MERGED PR ASSOCIATION |
| `phakphum12345-patch-1` | `64f5d9174325c338766aba8d3d61d00c996ac788` | — | NO PR ASSOCIATION |
| `reconcile/pr-310-on-main-20261205` | `cf84811748e58a655871bec3f69f25ae33821e9c` | — | NO PR ASSOCIATION |
| `refactor/navigation-model-phase1-20261118` | `e5fa5f0e8ecd046afde44cbd6fb4d72a23025a8b` | #115 merged | MERGED PR ASSOCIATION |
| `repair/roster-xopd-fidelity-clean-20261201` | `74844dd6c1d064e6f2506c3c85f4771da6e0600f` | — | NO PR ASSOCIATION |
| `revert-82-feature/organization-member-approval` | `991c7b6da44149482d1190128ec9fe1c5cf9cd29` | #83 merged | MERGED PR ASSOCIATION |
| `revert-83-revert-82-feature/organization-member-approval` | `92e76c84c9128e8bbe72e44953d05b42cd12e79f` | #84 merged | MERGED PR ASSOCIATION |
| `safety/pr-310-before-reconcile-20261205` | `7f4abd81210e5b3d07a1f50b5c01cb5ebcd59ce0` | — | NO PR ASSOCIATION |
| `sec01/org-tenant-isolation-settings-matrix-20261206` | `abdd80e0c376080726e4866dea915294894b0305` | #325 merged | MERGED PR ASSOCIATION |
| `sec01/org-transaction-revocation-e2e-20261206` | `a6bc4338bac7e1905a441bdc9c35506e31d5efdc` | #327 merged | MERGED PR ASSOCIATION |
| `sec01/shift-pay-revocation-access-20261206` | `aadae62c84b1b8b2a7d910da028fb8cee1ec091d` | #328 merged | MERGED PR ASSOCIATION |
| `sec01/transaction-participant-id-or-acceptance-20261206` | `9ae7d29e7428204dc9ef31eb5749c201f2730459` | #326 merged | MERGED PR ASSOCIATION |
| `security/bound-shift-transaction-metadata-20261120` | `69770fb912e4db690132bfbd7321adb3e1a07929` | #151 merged | MERGED PR ASSOCIATION |
| `security/composer-advisory-remediation-20261120` | `fe86d977bd4d2fcafbbf05beb5bc569df50218d5` | #154 merged | MERGED PR ASSOCIATION |
| `security/diskpath-pr-readonly-20261116` | `6fedf4a0b4b73e93e4663f6a6d7c1c0a95c3b0b1` | #92 merged | MERGED PR ASSOCIATION |
| `security/laravel-framework-13-44-1` | `88122119ac0ffa0a793828d3c27b67535bb47096` | #308 merged | MERGED PR ASSOCIATION |
| `security/omit-client-diagnostic-text-from-logs-20261120` | `7aacb90594fcbb88624af44310105a69ce2a2e7b` | #152 merged | MERGED PR ASSOCIATION |
| `test/api-error-envelope-status-matrix-20261205` | `1405ec025a26fea12924e66c39cec09f8c4d131f` | #318 merged | MERGED PR ASSOCIATION |
| `test/app-controller-nov-dec-roster-e2e-20261120` | `9953ba535a37c7cbf58f2eab70db0a43c8137c40` | #141 closed (unmerged) | CLOSED UNMERGED PR |
| `test/app-controller-nov-dec-roster-e2e-20261120-v2` | `0fe99663be025e5d064e62041fa42de0b5bdd748` | #144 merged | MERGED PR ASSOCIATION |
| `test/backup-restore-conflict-preserves-current-revision` | `f3885899ea9e57c43bff5dc79734b4864c9d6e5e` | #264 merged | MERGED PR ASSOCIATION |
| `test/calendar-sync-coordination-api-coverage-20261128` | `b3eb4f08e0d6c1a2ebe69f437596997993b407aa` | #214 merged | MERGED PR ASSOCIATION |
| `test/complex-synthetic-roster-cases-20261117` | `2539c6623f3c8e201d3383220c41dac4f7a4344f` | #96 merged | MERGED PR ASSOCIATION |
| `test/expand-synthetic-roster-corpus-20261118` | `ac837c8fe2006689f66da69ee840e6319c93ec53` | #102 merged | MERGED PR ASSOCIATION |
| `test/import-preview-review-confirm-20261118` | `8e72d22f67cd1ab046350aaadfc9e0f198e0485a` | #104 merged | MERGED PR ASSOCIATION |
| `test/import-staging-persistence-e2e-20261118` | `a737a83f822d5cb09ab5d6edf18279995358ee6a` | #113 merged | MERGED PR ASSOCIATION |
| `test/november-december-roster-sync-e2e-20261120` | `49f0a941dfe36ad9b6346c6a5345aa85ca418c4b` | #137 merged | MERGED PR ASSOCIATION |
| `test/roster-import-calendar-preview-e2e-20261119` | `f6385a7d4c962cbea5639ea37b65b9f36fe24a58` | #128 merged | MERGED PR ASSOCIATION |
| `test/roster-xopd-header-fidelity-2026-11-30` | `74844dd6c1d064e6f2506c3c85f4771da6e0600f` | #255 merged | MERGED PR ASSOCIATION |
| `test/schedule-protocol-v1-restart-recovery-20261130` | `39e6fe887256f69bb10215b29a874ba62f19ea84` | #252 merged | MERGED PR ASSOCIATION |
| `test/shift-transaction-return-fulfillment` | `16db5bb74cc9d80a6b70b125dfd0cb226cb66c61` | #271 merged | MERGED PR ASSOCIATION |
| `test/synthetic-roster-corpus-20261117` | `7b4372e09361d1732d14c49ac3abbc2c15da15eb` | #95 merged | MERGED PR ASSOCIATION |
| `test/transaction-timeline-participant-e2e-20261119` | `c40b9d5b960f4c4a41ab00b96f06e7712d439a01` | #127 merged | MERGED PR ASSOCIATION |
| `test/verify-dynamic-shift-template-catalog-20261118` | `57f61e39800227428ab9be09fa4fefca105e3c2b` | #103 merged | MERGED PR ASSOCIATION |
| `work/api-error-correlation-parity-20261205` | `a8e3d0676d19e31f117cf1990674a914ee199315` | #316 merged | MERGED PR ASSOCIATION |
| `work/e2e-completion-2026-11-29` | `d64c0c09a3a988d81ffeeecc075b30f337d16e68` | #242 merged | MERGED PR ASSOCIATION |
| `work/e2e-followup-2026-11-29` | `4e395d23e3c4f1bc2fabe9782a96caf2a06c3fff` | — | NO PR ASSOCIATION |
| `work/gov-api-reconcile-20261205` | `a434487ceccd7d18e92e4419d989bfd25e06e4bd` | #315 merged | MERGED PR ASSOCIATION |
| `work/security-tenant-acceptance-2026-11-29` | `25ae7ed73c0e30e60799120cd5eb6feadc8ffd69` | #243 merged | MERGED PR ASSOCIATION |


## Current repository delta after the historical 353-ref snapshot — 2026-12-06

The table above is intentionally retained as a point-in-time inventory at main `91c47b36462c05338cb71a8b2492813e9da76b80`. A fresh GitHub API read after opening PRs #341 and #342 gives the following current aggregate state:

- Production `main`: `919a370c6242eeda6ac71bb83a610709a459b3c4` (PR #342 merge).
- Branch refs: **362**.
- All-state pull requests: **342**; **338** targeted `main`, of which **295 merged**, **42 closed without merge** and **1 remains open**. Four additional PRs merged into non-main base branches.
- Open PRs: **1** — #341 documentation reconciliation. PR #342 merged at `919a370c6242eeda6ac71bb83a610709a459b3c4`.
- Main branch protection: disabled (`protected=false`); required status checks are not enforced by branch protection.
- All 11 post-merge push workflows for PR #342's merge SHA completed successfully. GitHub Pages is published at `https://phakphum12345.github.io/phakphum-calendar/` in local-only mode, and the deploy job verified `/deployment.json` matches the exact merge SHA. This does not prove a shared Laravel backend is deployed.

This is an aggregate delta, not a replacement for the branch-by-branch table above. The 362 current branch tips have not yet all been classified by ancestry and file-level uniqueness against current main. Closed-unmerged PRs and unassociated branch refs are not automatically obsolete or safe to delete. Preserve all refs until the unique-work audit is complete.

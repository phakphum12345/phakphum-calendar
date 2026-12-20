> **Historical branch/PR reference inventory — 2026-12-10.** The branch, pull-request, settings and ancestry findings below are dated evidence, not current GitHub state. Re-query GitHub before acting. Use [Master Work Index](../REMAINING_WORK_INDEX.md) and [Delivery Status](../DELIVERY_STATUS.md) for live work and delivery evidence.

# Branch and Pull Request Reference Inventory — 2026-12-10

**Repository:** `phakphum12345/phakphum-calendar`  
**Production baseline:** `main` @ `4a5e91574f7d389bba7ca42d4d08b66cbff00f61`  
**Inventory date:** 2026-12-10  
**Scope:** GitHub pull-request records, branch refs, repository issue setting, ancestry comparisons and selected source-level supersession checks.

## Verified repository inventory

| Item | Verified result |
|---|---:|
| Default branch | `main` |
| Repository Issues enabled | Yes (`has_issues: true`) |
| Pull-request records across all pages | 358 |
| Merged pull requests | 314 |
| Closed, unmerged pull requests | 43 |
| Open pull requests | 1 — #359 |
| Branch refs across all pages | 378 |
| Branch refs not matching any current PR head branch | 26 |
| Non-PR issue records | 1 — #358 |

All pull-request, branch and issue listing pages were exhausted using GitHub's REST pagination (100 records/page). The only current open PR is Draft #359, targeting the verified main SHA above. The only actual Issue record is the master tracker #358; the remaining entries in the Issues endpoint are pull-request records.

## Closed-unmerged pull requests

All 43 closed/unmerged PR head SHAs were compared with the current production main SHA. A non-zero `ahead_by` value means commit ancestry differs; it does **not** prove that the code or documentation is still missing, because later PRs may have delivered equivalent or improved content.

- PR #19 has `ahead_by=0`; its head is already an ancestor of current main despite the PR record being closed without a merge event.
- PR #163 has no file diff against current main (tree-equivalent at the compared refs).
- The remaining closed/unmerged refs are divergent by ancestry. Selected high-risk source checks confirmed later delivery on main for:
  - #343 blank-shift-label XLSX regression coverage.
  - #332/#307 request-correlation and transport-failure handling across organization, Schedule, Calendar coordination and roster-journal gateways.
  - #291 organization Schedule-sharing scope clarification ADR.
  - #273 Xcode runner configuration.
  - #268 structured transaction API errors.
  - #205 reviewer-selected roster orientation and date-axis correction.
  - #204 Drive history restore workflow.
  - #200/#199/#198 vertical roster parsing and axis mapping.
  - #196 conditional Calendar ETag protection.
  - #191 notification outbox and Web Push delivery worker.
  - #185 Calendar sync coordination and reconciliation.
  - #184 Shift Pay calculation snapshots and profile APIs.
  - #170 organization membership audit UI.
  - #141 November/December roster regression tests.
  - #140 Google certificate token audience validation.
  - #2 legacy timeline/source-selection code has been superseded by the current controller and Calendar workflow architecture.
- Documentation-only reconciliation PRs #334, #317, #265, #241, #218, #209, #180, #178, #172 and #150 are historical snapshots superseded by later live documentation and governance updates. Do not restore their old baseline claims.
- Legacy deployment/DISKPATH/first-run PRs #36, #35, #33, #30, #28, #24 and #23 are not to be merged as historical branch bundles; current main owns the active deployment, manifest and setup implementations.

No closed PR was reopened, no branch was deleted, and no commit was force-pushed. A closed PR's unique historical commits must not be merged merely because its head is ahead of main.

## Unlinked branch refs

The following 26 branch refs do not match any current PR head branch:

| Branch | Current disposition |
|---|---|
| `Feat/rebase-line-merge` | One-commit experimental Research OS/Calendar bridge; not part of the approved product scope. Preserve; do not merge without a specific requirement and security review. |
| `api01/preserve-request-ids-across-remaining-gateways-20261206` | Its transport-failure correlation behavior and regression tests are present on current main; superseded. |
| `automation/composer-security-refresh-20261120` | Historical Composer refresh workflow/artifact branch. Its post-update audit reported zero advisories, but its lockfile is now older than main for eight packages (including Laravel and Symfony); current main has newer package versions plus Composer audit/dependency-security checks. Preserve; do not import stale lockfile or generated audit artifacts. |
| `chore/dart-format-baseline` | Historical formatting/DISKPATH workflow branch; current main has an exact-head format audit. No direct merge. |
| `chore/dart-format-batch-01` | Formatting-only batch branch; current main has evolved source files and current format audit. No functional work identified for direct adoption. |
| `chore/diskpath-canonical-manifest-1` | Duplicate historical generator-workflow attempt; superseded. |
| `chore/diskpath-canonical-manifest-2` | Duplicate historical generator-workflow attempt; superseded. |
| `chore/diskpath-canonical-manifest-4` | Tree-equivalent to main at comparison time; superseded. |
| `docs/current-main-documentation-tree-20261125` | Historical documentation tree snapshot; superseded. |
| `docs/reconcile-current-status-2026-11-27` | Historical documentation reconciliation; superseded by current main documentation. |
| `docs/universal-roster-intelligence-masterplan-2026-11-24` | Historical masterplan implementation branch; current main contains later roster import/provenance implementation. Preserve as history. |
| `feat/devcontainer-quickstart` | Stale development-container/agent configuration, downloaded web/Windows build artifacts, duplicate Composer setup scripts and a legacy `SwapWorkflowPage` using demo/local request state. Current main's `shift_exchange` service/API/page supersedes the old swap implementation; do not import the branch bundle. |
| `feat/import-staging-review-ui-20261118` | Behind main with no file diff; no unique tree content. |
| `feat/roster-universal-layout-acceptance` | Behind main with no file diff; no unique tree content. |
| `fix/calendar-verification-history-panel-20261129` | Historical implementation branch; current main contains Calendar event verification and transaction-history UI. |
| `fix/calendar-verification-history-panel-current-20261129` | Duplicate/successor history-panel branch; current main contains the delivered feature. |
| `fix/calendar-verification-history-panel-trailing-dup-20261129` | Duplicate history-panel branch; current main contains the delivered feature. |
| `fix/pr134-history-panel-structure-20261120` | Historical history-panel structure branch; current main contains the later panel implementation. |
| `fix/timeline-report-skipped-revisions-20261120` | Its skipped-revision callback and regression tests are present on current main; superseded. |
| `patch-1` | Historical DISKPATH generator workflow attempt; superseded. |
| `phakphum12345-chore/auto-generate-diskpath-md` | Generator implementation is present on current main; superseded. |
| `phakphum12345-patch-1` | Duplicate generator branch; superseded. |
| `reconcile/pr-310-on-main-20261205` | Behind main with no file diff; no unique tree content. |
| `repair/roster-xopd-fidelity-clean-20261201` | Its X-OPD blank-weekday/date-cell fidelity regression tests are present on current main; superseded. |
| `safety/pr-310-before-reconcile-20261205` | Behind main with no file diff; no unique tree content. |
| `work/e2e-followup-2026-11-29` | Historical Shift Pay/employment-profile follow-up; current main contains the employment profile and organization membership implementation. Preserve as history. |

The unlinked refs are preserved. The experimental Research OS bridge, stale devcontainer artifacts, Composer refresh automation and historical formatting branches are not silently merged. If a later requirement revives any of them, review only the minimal source change against the current main and current PR head.

## Governance findings and remaining work

- The repository's Issues feature is enabled. Historical documentation that says Issues are disabled is stale; Issue #358 is the current master tracker.
- The inventory is exhaustive for the PR, branch and issue listing endpoints on 2026-12-10. It is not a license to treat every divergent commit as unique product work.
- The selected source checks above establish supersession for the named features. The remaining historical PR/branch contents are retained and should be re-opened only if a current requirement or failing test points to a specific missing behavior.
- The current integration PR #359 remains the sole open PR and is still Draft. Its exact head and CI outcomes are maintained in Issue #358; this inventory does not certify CI or feature acceptance.

# Project Completion Protocol — E2E One-Pass

## Objective
Deliver the complete Phakphum Calendar project through small, dependency-ordered, reviewable PRs while continuously executing independent work in parallel. Completion is evidence-based; green CI alone is not product acceptance.

## Governing rules
- Repository: `phakphum12345/phakphum-calendar`; production branch: `main`. Do not mix with `prag`, `universal-platform` or unrelated projects.
- Preserve user data, source provenance, confirmed settings, API contracts and migration compatibility. Never silently overwrite confirmed rules or infer missing roster facts.
- Personal local import/review must not require Google sign-in. Cloud, organization and Calendar actions require their own authorization.
- Each result is tied to an immutable commit SHA. Pending, skipped-required, cancelled, stale, missing or unknown checks are not PASS.
- Keep implementation, tests, CI, review, merge, post-merge, live-provider and production states distinct.

## Execution loop
1. **READ:** inspect exact main SHA, target PR head/base, branch state, full diff, changed files, callers, models, serializers, persistence, APIs/migrations, workflows, tests, reviews and unresolved threads.
2. **INVENTORY:** search all open/closed PRs and issues relevant to the scope; detect duplicate, superseded, blocked and orphaned work.
3. **DOCUMENT INGESTION:** read current specifications, completion criteria, dependency maps, release policy and historical checkpoints. Preserve history but mark stale snapshots.
4. **RECONCILE:** compare docs with live GitHub, source implementation, tests and external evidence. Use statuses IMPLEMENTED, TESTED, CI-PASS, REVIEWED, MERGED, POST-MERGE-VERIFIED and LIVE-ACCEPTED.
5. **GAP ANALYSIS:** enumerate every missing, partial, failing, unsupported, unverified and production-blocked acceptance item.
6. **DEPENDENCY PLAN:** split work into narrow PRs. Run independent docs, platform, parser, security and UX tasks in parallel only when they do not share mutable files, schemas or contracts. Serialize shared migrations, API contract changes and integration branches.
7. **IMPLEMENT:** make the smallest compatible change; update docs, migrations and telemetry where needed. Do not weaken tests or delete source evidence to make CI pass.
8. **TEST:** run focused regression, analyzer/formatter, unit/widget/integration tests and platform/backend tests applicable to changed paths. Add negative tests for ambiguity, stale data, tenant boundaries and failure recovery.
9. **SECURITY AUDIT:** inspect authorization, tenant isolation, secrets, untrusted files, formula/XML/ZIP handling, privacy, replay/idempotency and dependency risk.
10. **PR:** create/update a branch from current main, include scope, acceptance IDs, dependency, test evidence, known limits and external blockers. Avoid long-lived integration branches.
11. **CI:** fetch checks for the exact PR head SHA. On failure, inspect the first actionable job log, trace related code/tests/workflows, fix root cause, add regression, push and re-fetch the new exact SHA. Retry only when evidence shows transient infrastructure/rate-limit failure.
12. **REVIEW:** inspect review submissions and every inline thread. Resolve substantive findings with code/tests; do not self-approve or bypass required review policy.
13. **MERGE:** re-fetch base/head, mergeability, review state, threads and required checks immediately before merge. Merge only the exact reviewed head; use expected-head SHA protection.
14. **POST-MERGE VERIFY:** confirm merge commit is reachable from current main, inspect post-merge workflows, release/deployment evidence and regression status. Update canonical docs and Issue #358.
15. **NEXT DEPENDENCY:** start the next unblocked work item without waiting for another user prompt. Keep independent tasks moving while unrelated CI runs.
16. **FINAL DELIVERY:** provide a complete acceptance matrix with evidence links, exact SHAs, remaining external dependencies and explicit UNKNOWN/BLOCKED states.

## Parallelization policy
- Parallelize documentation/specification, read-only audits, independent test suites, platform-specific fixes and isolated feature slices.
- Do not parallelize writes to the same file, overlapping migrations, generated lockfiles, shared API contracts or the same branch ref.
- Before integrating concurrent work, rebase/retarget to current main and re-run all required exact-head checks.
- Maintain a dependency graph and a PR queue; when one slice merges, unblock its dependents immediately.
- A CI failure does not stop unrelated work. The failing slice remains blocked until repaired.

## Required PR work item template
Each PR must state:
- Workstream and acceptance IDs;
- user-visible behavior and explicit non-goals;
- dependency PRs/contracts and migration/rollback strategy;
- source/provenance and data-compatibility impact;
- focused tests, full-suite evidence and platform matrix;
- security/privacy/tenant impact;
- exact-head CI and review state;
- post-merge verification plan;
- external acceptance required (real account, production service, device, signing or deployment).

## Merge gate
Merge only when:
- PR targets current main and is mergeable;
- latest exact head has all required checks successful (no pending/failed/skipped-required/unknown);
- required review approval is present and no unresolved blocking threads remain;
- diff and migrations are reviewed, compatible and recoverable;
- security findings are resolved or explicitly accepted by the owner with scope and expiry;
- the merge uses the expected head SHA.

## Failure handling
- Classify failure as source defect, test defect, workflow/config defect, dependency incompatibility, infrastructure/rate-limit, secret/environment absence or external provider failure.
- For transient network/rate-limit failures, retry the affected job and verify; do not change application code or weaken validation without evidence.
- For source failures, trace direct callers, shared models, persistence, serialization and coupled platform paths; add regression coverage before retry.
- Never report a retry request as a passing result.

## External acceptance register
Keep separate gates for:
- ordinary non-owner Google OAuth and live Calendar create/update/delete/read-back, ETag and syncToken recovery;
- owner-controlled Laravel HTTPS origin, production DB, secrets, migrations, backup/restore, scheduler, workers and monitoring;
- actual Web Push/VAPID delivery to a registered browser/device;
- permissioned original roster sources and installed-app intake acceptance;
- signed clean-device installation, update/rollback and deployed SHA/health verification.

## Completion definition
A workstream is complete only when all its acceptance criteria are implemented, tested on exact SHAs, reviewed, merged, post-merge verified and (where applicable) live-accepted. If an external dependency is unavailable, mark the workstream code-complete but externally blocked; do not claim full project completion.

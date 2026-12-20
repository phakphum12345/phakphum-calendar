# Product and Engineering Roadmap

> **Scope authority:** `docs/product/PRODUCT_SCOPE_AND_USER_MODES.md` owns public product identity and product boundaries. This roadmap owns package-level engineering scope and acceptance criteria only; it is not the live backlog or status snapshot. Historical sprint and dated execution plans remain historical unless explicitly refreshed against current source/tests/CI.

This roadmap is evidence-driven. A phase is complete only when implementation, tests, security review, documentation and exact-head CI agree. Roadmap presence is not proof of implementation. For current repository SHA, PR, CI and package status, use the live [Master Work Index](docs/REMAINING_WORK_INDEX.md); this roadmap records package scope and acceptance, not a substitute status snapshot.

## Phase 1 — Core roster and calendar workflows

**Existing foundation**
- Roster import, date-first validation and preview.
- Day, week, month and year schedule modes.
- Guarded Google Calendar synchronization, reconciliation and resume behavior.
- Shift give-up, exchange and exchange-and-return transaction flows.

**Remaining acceptance work**
- Verify year overview and week-boundary behavior with focused widget/E2E tests.
- Validate the original X-OPD November 2569 and US Clinic ภปร.4 workbooks without guessing date headers.
- Verify authorized Google Calendar behavior and ambiguous network recovery in a controlled test account.

## Phase 2 — Organization administration and audit

**Merged foundation — PR #171**
- Organization membership administration with authenticated membership-audit gateway and UI.
- Cursor pagination, organization-scoped event history, stale-response protection and tenant-isolation regression coverage.

**Post-merge qualification**
- Verify owner/admin boundaries and audit refresh behavior on current main.

**Acceptance criteria**
- Owner/admin-only actions enforced by the backend, not only hidden in the UI.
- Tenant-isolation tests cover cross-organization reads and pagination.
- Audit history refreshes after membership approval, role change and removal, and ignores stale requests (covered by PR #171 tests; retain post-merge verification).
- Exact-head CI passes; merge and post-merge main verification are recorded.

## Phase 3 — Shift Pay and Calendar Sync backend foundations

**Merged foundation**
- PR #181: Personal/Organization/Hybrid source resolution with explicit precedence and no double-counting.
- PR #183: user Shift Pay profile persistence and organization-owned rules with authorization.
- PR #186: backend calculation and immutable, idempotent historical snapshots.
- PR #187: durable Calendar Sync attempt history and per-transfer event reconciliation, preserving the legacy completion payload.
- Later merged work adds approved work confirmations, assignment-bound immutable calculation snapshots, correction history, organization statements, personal estimates, and Personal-only statement issue/history/correction APIs. See the live [Master Work Index](docs/REMAINING_WORK_INDEX.md) for the current evidence checkpoint.

**Remaining acceptance work**
- Verify complete Personal, Organization and Hybrid user journeys, including offline behavior and supported-platform statement export.
- Complete recipient-linked per-task transfer evidence and statement reconciliation; sender-side quantities alone are not authoritative proof of receipt.
- Define configurable break, overtime, holiday and partial-month salary policies. Do not hard-code statutory or organization-specific rules without an accepted policy.
- Verify decimal precision/rounding parity, production-database concurrency and immutable historical statement reproduction.
- Implement and accept actual Google Calendar provider calls, timeout handling and provider-side idempotency. PR #187 records sync outcomes; it does not itself prove live provider writes.

## Phase 4 — Notifications and reminders

**Implemented foundations — partial**
- Backend Web Push subscription management, VAPID token generation, payload encryption, transactional outbox, worker delivery records, retries/dead-letter handling and expired-subscription cleanup exist in source and automated tests.
- Flutter Web subscription client and service-worker integration exist in source and tests.

**Remaining acceptance work**
- Configure real VAPID secrets and operate the scheduler/worker in the intended self-hosted environment.
- Verify delivery, renewal, unsubscribe, expiry and retry behavior on a registered supported browser/device.
- Define and verify notification preferences, timezone/daylight-saving behavior, permission denial, rescheduling, cancellation and duplicate-delivery behavior.
- Determine whether native local/background notifications are in scope for Android/iOS/desktop and implement/test only the accepted platform targets.
- A fake transport or passing unit test is not proof of real device delivery.

**Safety**
- No secrets or roster/patient data may be exposed in notification payloads or logs.
- Browser Web Push must not be represented as native iOS/Android push acceptance.

## Phase 5 — Historical roster recovery

**Existing foundation**
- Read-only Google Drive revision listing/export and timeline generation.

**Missing capability**
- A safe restore workflow that writes a selected historical state back to the source.

**Acceptance criteria**
- Read-only preview with before/after diff and date/assignment validation.
- Explicit user confirmation immediately before any write.
- Conflict detection if the source changed after preview.
- Append-only audit record and recoverable failure handling.
- Any OAuth Drive write-scope expansion must be separately reviewed and explicitly approved. No automatic writes.

## Phase 6 — Reliability, security and performance

- Verify Composer audit and backend authorization on current source.
- Review local roster/revision persistence, encryption, retention and data deletion semantics.
- Complete mobile/tablet/desktop responsive and accessibility audit.
- Add reproducible benchmarks for large workbooks, event volume, memory and long histories.
- Add property/fuzz coverage for malformed workbooks and API payloads.

## Phase 7 — Release and operational readiness

- Keep CI evidence tied to exact commit SHAs; SKIPPED/UNKNOWN never count as PASS.
- Build all supported targets and verify signed/release artifacts separately from unsigned CI artifacts.
- Deploy GitHub Pages only from the approved main SHA and verify the published `deployment.json` matches it.
- Verify production API health/readiness and OAuth redirect configuration without exposing credentials.
- Record rollback, incident and data-recovery procedures before production readiness is declared.

## Merge and safety gates

1. Reconcile the PR against the latest `main`; inspect the complete diff and changed-file list.
2. Resolve all review findings and verify no unintended file deletions or unrelated changes.
3. Require all applicable exact-head checks to complete successfully.
4. Confirm the PR is not empty, stale, superseded or dependent on an unmerged branch.
5. Merge only after the owner authorizes the merge; verify merge commit and post-merge main evidence.
6. Never directly commit to `main`, reset shared branches, delete user data or expand OAuth scopes without explicit approval.

## Universal Roster Intelligence expansion

| Phase | Milestone | Scope | Completion evidence |
|---|---|---|---|
| 0 | Repository baseline | Exact SHA/PR/CI audit, source inventory, documentation reconciliation and preservation of local work | Capability matrix and evidence-backed baseline |
| 1 | Parser reliability | Section-local parsing, Thai/BE/Gregorian date ranges, column integrity and malformed-header diagnostics | Golden fixtures and parser regression tests |
| 2 | Universal structure | Provider/reader contracts, multi-section detection, layout profiles and source coordinates | Multiple independent layouts pass structure tests |
| 3 | Canonical roster model | People, shifts, assignments, availability, relationships and provenance | Mapping/round-trip tests without data loss |
| 4 | Reconciliation | Source fingerprints, revisions, duplicate detection and proposed change sets | Re-import and conflict tests prove non-destructive behavior |
| 5 | Review and recovery | Evidence, confidence, partial import, approvals, audit and safe recovery | Invalid/ambiguous records cannot bypass review |
| 6 | Template and generator | Reusable profiles, mapping rules, preview, document/calendar export | Generated output matches approved records |
| 7 | Calendar integration | Idempotent writes, retry, resume, ambiguous-outcome reconciliation and history | Authorized test-account E2E |
| 8 | UX and platform quality | Responsive review/import/sync flows, accessibility and platform capability checks | Target-width and platform test matrix passes |
| 9 | Security and scale | Privacy, tenant isolation, large-file performance and operational resilience | Security and reproducible benchmark evidence |
| 10 | System acceptance | Full end-to-end acceptance and release verification | All required checks pass on the exact release SHA |

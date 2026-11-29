# Product and Engineering Roadmap

## Current implementation checkpoint — 2026-11-29

Current main SHA: `6c43b5b3305b4e7e5749aceccb10ebd6fa162fb1`. Shift Pay organization work-to-payroll is implemented through immutable statements and exports; Web Push has an implementation foundation; public OAuth, live Google provider, AI provider/runtime, Drive restore, representative workbook, production backend and release acceptance remain open. Exact-head branch CI and post-merge main CI must be evaluated separately; pending, cancelled, skipped, missing or unknown checks are not PASS. See [Current execution index](docs/REMAINING_WORK_INDEX.md) and [Master execution roadmap](docs/MASTER_EXECUTION_ROADMAP_2026-11-28.md) for the live evidence ledger.


This roadmap is evidence-driven. A phase is complete only when implementation, tests, security review, documentation and exact-head CI agree. Roadmap presence is not proof of implementation.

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

## Phase 3 — Shift Pay and Calendar Sync

**Implemented on current main**
- Personal / Organization / Hybrid rule-source resolution with explicit precedence, effective dates, conflict rejection and version fencing.
- Versioned personal and organization employment/compensation profiles that keep relationship, term, compensation basis and payment frequency separate.
- Organization-owned canonical Schedule links, member self-attestation, independent owner/admin review, append-only work-confirmation events and revision fencing.
- Immutable organization monthly statements built from approved ordinary confirmations and fully reconciled recipient transfers with verified Google Calendar event identity, source Schedule fingerprint and recipient fulfillment chronology.
- Per-shift rule matching, monthly salary full-month line, hourly actual-hours evidence, daily workday units and manager-accepted task units.
- Reason-required immutable correction versions and formula-safe CSV / Thai-capable PDF exports.
- Backend and Flutter regression coverage for source selection, evidence gates, tenant isolation, idempotency and statement reconciliation.

**Remaining acceptance work**
- Define and implement employer-configurable break/overtime policy and explicit partial-month salary proration; do not infer statutory rules from shift duration.
- Personal-scope statements remain gated until an authenticated employee identity binding and independent reviewer model exist.
- Complete full three-mode/offline/sync and production-database concurrency/migration/rollback acceptance.
- Prove deployed-backend statement issuance and exports; CI fixtures are not production evidence.
- Implement real Google Calendar provider calls, timeout handling and provider-side idempotency. The existing Calendar Sync coordination API records sync outcomes but does not itself create external Google events.

## Phase 4 — Notifications and reminders

**Implemented foundation**
- Authenticated browser subscription management and per-device opt-in/out.
- Transactional, idempotent notification outbox; encrypted Web Push payloads; backend-owned VAPID signing; bounded retries, leases, stale-claim recovery and dead-letter behavior.
- Laravel scheduled worker command and overlap protection.
- Safe provider outcome classification and encrypted subscription credentials at rest.

**Remaining acceptance work**
- Configure production VAPID secrets and a real scheduler/worker on the owner-controlled backend.
- Verify delivery to a registered browser/device, including permission denial, browser restart, expired endpoints, throttling, retries and multi-worker contention.
- Add per-notification delivery/failure history UI and connect scheduled assignment reminders/preferences.
- Native local/background notifications on mobile and desktop remain separate work; browser Web Push does not imply native notification support.
- Never expose roster details or secrets in notification payloads/logs.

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

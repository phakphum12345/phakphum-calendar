# Shift Pay calculation correction history

- Status: merged in PR #247. The correction-chain UI passed the exact-head core gate, including iOS build; post-merge CI for `ae7478489adf5d62d4de35288b8c5852a3302b77` completed 18/18 successfully. Production-database concurrency and deployed-backend acceptance remain open.
- Scope: append-only audit links between an original immutable calculation snapshot and a later replacement snapshot
- This is calculation-history evidence, not monthly statement issuance, payroll approval, or proof of payment.

## Routes

- `POST /api/v1/shift-pay/snapshots/{snapshotId}/corrections`
- `GET /api/v1/shift-pay/snapshots/{snapshotId}/corrections`

Both routes require authentication and are scoped to snapshots owned by the authenticated user. The create request requires `replacement_snapshot_id`, a non-empty `reason` (maximum 2,000 characters), and an `Idempotency-Key` (1–128 characters).

## Correction contract

1. The caller first creates a replacement calculation through the normal calculation endpoint. This preserves the existing calculation engine, rule resolution, assignment validation, and immutable snapshot write path.
2. The caller links the original snapshot to the replacement with a reason. Both snapshots must belong to the same authenticated user.
3. The replacement must be calculated later than the original and retain the same organization, date, employment type, shift type, department, location, work point, assignment purpose, and canonical assignment identity (when bound).
4. A snapshot may have only one direct correction successor, and a replacement may not be linked as a replacement more than once. A corrected snapshot may itself become the original in the next link, producing a linear history rather than branches.
5. The correction row records original/replacement IDs, reason, actor, idempotency key, request hash, and creation time. Snapshot input, selected rule, result, and assignment evidence are never updated or deleted.
6. Retrying the same idempotency key and identical correction returns the existing correction. Reusing the key for different correction content conflicts.
7. The read route returns direct correction links touching the requested snapshot, including both immutable snapshot representations. Follow the replacement snapshot's correction route to traverse a longer chain.

## Flutter correction-chain UI

- The Settings history card starts from the authenticated user's recent immutable snapshots.
- Each snapshot lazily loads correction links when expanded, then allows navigation to the adjacent original or replacement snapshot and onward through later corrections.
- The UI tracks the current traversal path to avoid recursively revisiting a snapshot. It is read-only: it cannot create corrections or mutate snapshots.
- Widget tests cover a three-snapshot correction chain, UTF-8 reasons, and the unconfigured-backend state.

## Safety boundary and remaining work

- A correction link does not independently approve work, refresh stale Schedule evidence, or authorize monthly statement issuance. Assignment-bound calculation creation still requires an independently approved work confirmation and current Schedule identity.
- Cross-user snapshot access is hidden as not found. Cross-context, non-later, self-replacement, and duplicate-successor links fail closed.
- Exact-head Flutter cross-platform CI, migration acceptance on production database engines, concurrency tests, and deployed-backend acceptance remain open.

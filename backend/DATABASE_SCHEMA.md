# Backend Database Schema

**Source of truth:** `backend/database/migrations/`  
**Review date:** 2026-12-02

This document summarizes the current Laravel migrations. The migration files, not this document, define the actual schema.

## Application tables

### `users`

- Auto-incrementing integer primary key.
- `name`, unique `email`, nullable `google_subject` (unique), `email_verified_at`, password hash, remember token and timestamps.
- Google subject is hidden from serialized User model output.
- Organization and transaction records reference this table by user ID.

### `organizations`

- UUID primary key.
- Unique slug and display name.
- `created_by_user_id` references `users.id` with restricted deletion.
- Timestamps.

### `organization_memberships`

- Auto-incrementing primary key.
- `organization_id` references organizations with cascade delete.
- `user_id` references users with cascade delete.
- Employee ID, role, status and timestamps.
- Unique organization/user pair and unique organization/employee ID pair.
- Active membership and role checks are enforced in the service/controller layer.

### `organization_join_requests`

- Auto-incrementing primary key.
- Organization and user foreign keys cascade on delete.
- Employee ID, status, approved role, review timestamp and timestamps.
- Unique organization/user pair prevents duplicate requests for the same account.

### `organization_shift_policies`

- Auto-incrementing primary key.
- Organization foreign key cascades on delete.
- Workflow type, approval requirement and timestamps.
- Unique organization/workflow-type pair.

### `shift_transactions`

- UUID string primary key.
- Mode, transaction type, optional organization, creator user ID, status, sync status and optimistic-concurrency version.
- Required idempotency key and SHA-256 request hash.
- JSON metadata and timestamps.
- Creator user foreign key restricts deletion.
- Unique creator/idempotency-key pair.

### `shift_transaction_participants`

- Auto-incrementing primary key.
- Transaction foreign key uses `RESTRICT` on delete.
- User foreign key restricts deletion.
- Employee ID and participant role.
- Unique transaction/user pair; no database unique constraint is defined for participant role.

### `shift_transaction_transfers`

- Auto-incrementing primary key.
- Transaction foreign key uses `RESTRICT` on delete.
- Transfer key, shift ID, from/to employee IDs, shift code, optional canonical `shift_type_id` and `location`, start/end timestamps, purpose, fulfillment timestamp and timestamps.
- Unique transaction/transfer-key pair and unique transaction/shift-ID pair.
- Employee IDs are domain identifiers, not foreign keys to a separate employee table.
- Additive migration `2026_11_29_000001_add_shift_pay_context_to_shift_transaction_transfers.php` adds nullable `shift_type_id` and `location`; existing rows remain null and are not backfilled or inferred. Rollback drops only these two columns and preserves transfer rows and fulfillment history.

### `shift_transaction_sync_attempts`

- UUID primary key and transaction foreign key using `RESTRICT` on delete.
- Per-transaction attempt number with a unique transaction/attempt-number constraint.
- Status (`started`, `completed`, or `failed`), initiating user, optional failure reason, start/finish timestamps and timestamps.
- Supports auditable retries without overwriting previous failed attempts.

### `shift_transaction_calendar_events`

- Auto-incrementing primary key and transaction foreign key using `RESTRICT` on delete.
- One row per transfer key, enforced by a unique transaction/transfer-key constraint.
- Stores provider, optional calendar ID, provider event ID, optional ETag and sync timestamp.
- Legacy completion requests are retained and stored with provider `legacy`; structured requests retain provider-specific references.

### `shift_transaction_events`

- Auto-incrementing primary key.
- Transaction foreign key uses `RESTRICT` on delete.
- Nullable actor user foreign key restricts deletion.
- Event type, transaction version, JSON event data and occurrence timestamp. There is no sequence column.
- Indexes cover transaction/ID, organization/occurrence time and actor/occurrence time; no unique transaction/sequence constraint is defined.
- The service appends event rows during state transitions; append-only behavior is enforced by application flow, not a database trigger. The migration does not define an event sequence column or a uniqueness constraint for event sequence.

## Laravel infrastructure tables

The migrations also define standard framework tables for cache, cache locks, jobs, job batches, failed jobs, sessions and password reset tokens. Their presence does not imply that every configured queue/cache driver is enabled in production.

## Relationship overview

```mermaid
erDiagram
    USERS ||--o{ ORGANIZATION_MEMBERSHIPS : has
    ORGANIZATIONS ||--o{ ORGANIZATION_MEMBERSHIPS : contains
    USERS ||--o{ ORGANIZATION_JOIN_REQUESTS : requests
    ORGANIZATIONS ||--o{ ORGANIZATION_JOIN_REQUESTS : receives
    ORGANIZATIONS ||--o{ ORGANIZATION_SHIFT_POLICIES : configures
    USERS ||--o{ SHIFT_TRANSACTIONS : creates
    ORGANIZATIONS o|--o{ SHIFT_TRANSACTIONS : scopes
    SHIFT_TRANSACTIONS ||--o{ SHIFT_TRANSACTION_PARTICIPANTS : includes
    USERS ||--o{ SHIFT_TRANSACTION_PARTICIPANTS : participates
    SHIFT_TRANSACTIONS ||--o{ SHIFT_TRANSACTION_TRANSFERS : transfers
    SHIFT_TRANSACTIONS ||--o{ SHIFT_TRANSACTION_EVENTS : records
    SHIFT_TRANSACTIONS ||--o{ SHIFT_TRANSACTION_SYNC_ATTEMPTS : retries
    SHIFT_TRANSACTIONS ||--o{ SHIFT_TRANSACTION_CALENDAR_EVENTS : reconciles
    USERS o|--o{ SHIFT_TRANSACTION_EVENTS : acts
```

## Integrity and lifecycle rules

- Transaction creation and state transitions use database transactions.
- The service locks transaction rows during transitions and increments a version to prevent stale concurrent updates.
- Idempotency keys are unique per creator; a repeated key with a different request hash is rejected.
- Calendar sync attempts are retained individually; a retry creates a new attempt instead of overwriting a failed attempt.
- Calendar event mappings are unique per transaction transfer leg; completed sync cannot be overwritten by different provider references.
- Foreign-key delete behavior is `RESTRICT` for transaction, participant, transfer and event relationships in the shift-transaction migration. Do not change it without reviewing historical data and authorization implications.
- No production database reset or destructive migration was performed as part of the 2026-11-20 repository work.
- Do not delete user, membership, transaction or event data to make a migration or test pass.

## Migration inventory

Review the exact files under `backend/database/migrations/` before changing the schema. Every schema change must include a migration, feature tests for constraints and relationships, and an explicit rollback/data-preservation assessment.


## Shift Pay configuration tables (additive)

### `user_shift_pay_profiles`

- One row per user, keyed by `user_id` with a restrictive user foreign key.
- Stores mode (`personal`, `organization`, `hybrid`), selected organization ID, hybrid precedence, currency code, decimal precision, personal rule JSON and a monotonically incremented configuration version.
- Organization selection is checked against active membership by the API.

### `organization_shift_pay_profiles`

- One row per organization, with a restrictive organization foreign key.
- Stores organization-owned rule JSON, currency code, decimal precision and configuration version.
- Read access requires active membership; writes require owner/admin role.
- Existing `organization_shift_policies` and their approval semantics remain unchanged.

Both tables are new and additive. Existing users, organizations, policies, shift transactions, participants, transfers and event history are not rewritten. The JSON rule payload is validated against the shared Flutter Shift Pay vocabulary by the API. The tables persist configuration only; no historical payroll snapshot is inferred or backfilled.


### shift_pay_calculation_snapshots

- UUID primary key; references the calculating user and optional selected organization with restricted deletion.
- Stores an idempotency key and request hash unique per user.
- Stores mode, selected source, calculation engine version, personal/organization configuration versions, exact input JSON, selected rule JSON, result JSON and calculation timestamp.
- Has no update timestamp or update endpoint; application flow inserts snapshots and only reads them afterward.
- User/calculation-time and organization/calculation-time indexes support scoped history retrieval.
- Snapshots preserve historical inputs and selected rule data; changing a profile does not rewrite prior results.


## Documentation Library

The documentation-library migrations are the source of truth for the following tables:

- `documentation_documents`: stable document UUID, personal/organization scope, owner/organization scope key, folder path compatibility projection, nullable `folder_id`, title, Markdown filename, current revision pointer/version, soft-delete timestamp and timestamps.
- `documentation_revisions`: immutable encrypted Markdown revisions with SHA-256, author, revision number, change note and optional idempotency key.
- `documentation_folders`: stable folder UUID, scope owner, nullable parent UUID, parent key, display name, normalized sibling key, persisted relative path, optimistic version, creator/updater and soft-delete timestamp. A unique scope/path index protects canonical folder paths; a sibling lookup index supports case-insensitive collision checks.
- `documentation_audit_events`: document lifecycle events with actor, document/revision IDs, action, request correlation, safe metadata and creation timestamp.
- `documentation_folder_audit_events`: folder lifecycle events with actor, folder ID, action, idempotency key/request hash, request correlation and safe metadata.\n- `documentation_backup_restore_runs`: scope-bound restore idempotency ledger with actor, payload checksum, inserted/skipped counts and creation timestamp.

The folder migration backfills existing non-empty `documentation_documents.folder_path` values into folder entities and sets `folder_id` without changing document IDs, revision IDs or Markdown payloads. Folder moves/renames update descendant paths and the associated document `folder_path` projection. Folder deletion is soft-delete; non-empty folders are rejected and deleted paths are tombstoned to permit safe recreation.

## Notification outbox and provider correlation

### `notification_outbox`

- Stores one idempotent notification intent per user and idempotency key, including a canonical JSON payload, delivery status, attempts, availability time, claim lease, sent/dead-letter timestamps and a safe error code.
- `request_id` is a nullable, indexed correlation identifier (8–128 safe ASCII characters). It is copied from the validated API request context and is not included in the user-visible push payload.
- The worker carries this identifier to each Web Push transport call as the `X-Request-ID` provider request header. Older outbox rows without a request ID remain deliverable without the header.
- Replays with the same idempotency key do not replace the original request ID or create another notification intent.

### `notification_deliveries`

- Records delivery state per outbox intent and Web Push subscription, with attempt count, claim lease, safe error code and sent/expired timestamps.
- A successful device delivery is not repeated when another device requires a retry.

### `web_push_subscriptions`

- Stores encrypted provider endpoint and auth token, the public P-256 key, content encoding, user agent and expiration metadata.
- Provider endpoints and credentials must never be written to logs or copied into notification payloads.

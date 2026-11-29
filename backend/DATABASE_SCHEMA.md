# Backend Database Schema

**Source of truth:** `backend/database/migrations/`  
**Review date:** 2026-11-20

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

## Organization work confirmation and monthly statements

### `organization_schedule_links`
- One organization-scoped link to a creator-owned canonical Schedule, recording the Schedule owner, ID, generation, SHA-256 fingerprint, linking manager and timestamps.
- Unique by organization and Schedule ID. The source Schedule is not copied into this table; every evidence/statement operation re-reads and verifies the current source.

### `shift_work_confirmations`
- Organization-scoped employee self-attestation against one canonical assignment: Schedule owner/ID/generation/fingerprint, stable assignment identity, roster-local date, employee, shift type/code, location, submission status, submitter, submitted time, scheduled end, reviewer and review time/reason.
- Idempotency is scoped by organization and submitting account. Assignment/status and queue indexes support duplicate prevention and manager review.
- Additive evidence columns store employee-submitted `actual_hours`, `workday_units`, `task_description`, `task_units`, and manager-accepted `accepted_task_units`. Scheduled duration is never substituted for actual hours; task payable quantity is the independently accepted value.

### `shift_work_confirmation_events`
- Append-only lifecycle evidence with organization, confirmation, actor, event type, from/to status, optional reason and event data. Submit/approve/reject transitions are written in the same transaction as the confirmation update.

### `employee_compensation_profiles`
- Versioned personal or organization compensation terms: creator, personal owner or organization scope, employee identity, scope key, employment relationship, term, work-time arrangement, compensation basis, legacy rule classification, payment frequency, currency, base amount, effective interval, version, idempotency key and request hash.
- Unique creator/idempotency key and scope/employee/version constraints. Personal rows are owner-scoped; organization rows are manager-authorized and tenant-scoped.

### `shift_pay_monthly_statements`
- Immutable organization/employee/month/version record with superseded statement link, correction reason, status, issuer, idempotency key/request hash, currency, decimal total, line count, JSON snapshot and issue timestamp.
- Unique organization/employee/period/version and issuer/idempotency key. Corrections insert a new version; the original statement and snapshot are not updated or deleted.

Migration notes:
- The 2026-11-29 migrations create the above tables and add evidence columns in additive steps. The migration files remain the authoritative schema and rollback definitions.
- These tables are organization-scoped; personal compensation profiles do not imply personal monthly statement issuance. Personal statements remain gated until the employee identity and independent-review contract is established.
- CI migration tests do not replace staging/production migration, rollback, locking, backup and restore acceptance.

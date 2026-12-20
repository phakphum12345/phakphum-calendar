# Documentation Library API v1

**Implementation sequence:** PR #257 (document API), #258 (safe Markdown preview), #259 (document activity/audit), #260 (managed folders), and #261 (integrity-checked backup/restore).

The initial v1 document, safe Markdown preview, audit, folder lifecycle and integrity-checked backup/restore flows are implemented. The staged restore preview is implemented in the current follow-up slice. Offline conflict resolution and large-scope/chunked backup remain outside this acceptance.

## Authentication and scope

All routes inherit the authenticated API v1 middleware and request correlation. Personal ownership is derived from the authenticated principal. Organization operations require active membership; reads are available to active members, while writes require owner/admin. Client-side controls are not an authorization boundary.

## Resource model

### Folder

A folder has a stable UUID, scope owner, nullable parent UUID, display name, normalized sibling key, persisted relative path, and optimistic version. Parent and child must share the same scope owner. Moves reject self/descendant cycles. Folder deletion is soft-delete and is rejected while active child folders or documents remain.

### Document

A document has a stable UUID and immutable revisions. folder_id is the managed folder relationship; folder_path remains a compatibility/display projection and is updated when a folder or ancestor is renamed or moved. The migration backfills folder entities from existing non-empty document paths.

### Revision

Revision bodies are encrypted with Laravel Crypt. Each revision stores a SHA-256 checksum, author, creation time, optional change note and optional idempotency key. Restore appends a new revision; it never rewrites earlier revisions.

### Audit

Document and folder lifecycle events are append-only application records. Events include actor, scope, target ID, action, request ID when available, timestamp and allowlisted metadata. Markdown bodies are not copied into audit metadata. Folder rename/move records descendant path rebases.

## Endpoints

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/documentation/backup/export` | Export an integrity-checked scope backup |
| POST | `/api/v1/documentation/backup/preview` | Validate a backup and show planned insert/skip counts without writing |\n| POST | `/api/v1/documentation/backup/restore` | Revalidate and merge missing records from a backup |
| GET | `/api/v1/documentation/folders` | List folders in the authorized scope |
| GET | `/api/v1/documentation/tree` | List child folders and documents under a parent |
| POST | `/api/v1/documentation/folders` | Create a folder |
| PATCH | `/api/v1/documentation/folders/{uuid}` | Rename or move a folder using expected version |
| DELETE | `/api/v1/documentation/folders/{uuid}` | Soft-delete an empty folder |
| GET | `/api/v1/documentation/folders/{uuid}/activity` | Read folder audit history |
| GET | `/api/v1/documentation` | List documents |
| POST | `/api/v1/documentation` | Import/create a Markdown document |
| GET | `/api/v1/documentation/{uuid}` | Read current document and content |
| PUT | `/api/v1/documentation/{uuid}` | Append a new revision |
| GET | `/api/v1/documentation/{uuid}/revisions` | List revision metadata |
| GET | `/api/v1/documentation/{uuid}/activity` | Read document activity history |
| POST | `/api/v1/documentation/{uuid}/restore` | Restore a prior revision as a new revision |
| DELETE | `/api/v1/documentation/{uuid}` | Soft-delete a document |

## Folder write contract

Folder create requires name and idempotency_key; scope and optional parent_id identify its location. Rename/move requires expected_version and idempotency_key, plus at least one of name or parent_id. Delete requires expected_version and idempotency_key.

- Names are trimmed, bounded to 128 characters, and reject separators, control characters, empty names, . and ..
- Sibling name collisions are case-insensitive and return HTTP 409.
- Stale versions return HTTP 409 and do not mutate the folder.
- Moves reject self/descendant cycles.
- Non-empty folders cannot be deleted; the API returns a conflict with child/document counts.
- Reusing an idempotency key for the same operation replays its result; reusing it for a different payload returns idempotency_key_conflict.

## Document and import contract

Create requires title, filename and content; optional fields include scope, organization_id, folder_path, change_note and idempotency_key. Existing folder paths are mapped to managed folder entities when documents are imported.

- Content must be non-empty UTF-8 and no larger than 2 MiB.
- Filenames must end in .md, contain no path separators/control characters, and be unique within the same scope and folder path.
- Folder path segments cannot be empty, . or .., or contain control characters.
- Update/restore use compare-and-set revision tokens; stale writes return HTTP 409.
- Missing or out-of-scope documents return HTTP 404; inactive/non-member organization access and unauthorized organization writes return HTTP 403.

## Backup and restore contract

Export includes folders, documents, encrypted immutable revisions, document audit events and folder audit events, including soft-deleted records. The manifest binds the scope, schema version, record counts, canonical payload SHA-256, application-key HMAC, byte count and an application-key fingerprint. The v1 payload is limited to 5 MiB and bounded record counts; the API returns HTTP 413 rather than silently truncating larger scopes.

Restore preview (`POST /api/v1/documentation/backup/preview`) runs the same scope, schema, count, checksum, HMAC, encryption, relationship and collision checks as restore, but performs no inserts and creates no restore-ledger entry. It returns planned insert/skip counts; any conflict returns HTTP 409 with no changes. The client must show these server-computed counts and obtain explicit confirmation. The subsequent restore request repeats every validation under its own transaction, so a change between preview and apply becomes a conflict rather than a stale approval.\n\nRestore requires an owner/admin for organization scope and the same scope owner key and application encryption key fingerprint. It verifies the manifest record counts against every payload collection, checksum and HMAC, validates folder/document/revision/audit references and decrypts each revision to verify its content checksum. Restore is merge-only: exact existing rows are skipped, missing rows are inserted, and any differing ID, path, filename, revision or audit identity conflict aborts the entire transaction. An idempotency ledger makes a repeated restore request replay-safe. It never overwrites or deletes existing data.

The backup contains encrypted revision ciphertext, not plaintext Markdown. Restoring requires the original Laravel APP_KEY and compatible user/organization identities. Keep the APP_KEY and database identity records in a separate protected operational backup; this JSON export alone is not a complete disaster-recovery package.

## Flutter behavior

The library supports personal/organization scopes, folder navigation and breadcrumbs, folder create/rename/move/delete, folder activity, Markdown import into the selected folder, document preview through the conservative Safe Markdown Renderer, document editing as a new revision, revision history/restore, and document activity.

## Remaining acceptance

Still not implemented or accepted: full CommonMark/GFM parity, tables/task lists/syntax highlighting/clickable links, large-scope/chunked backup streaming, external Drive backup scheduling, offline drafts, reconnect sync and three-way conflict UI, retention/deletion policy, collaborative editing, and full disaster-recovery acceptance. No claim of full disaster recovery is made.

## Verification

The backend feature suite covers folder scope isolation, nested tree navigation, legacy path-to-folder linkage, rename/move propagation, cycle prevention, collision/version conflicts, non-empty deletion, idempotency and folder audit history. The initial feature series #257–#261 is merged; staged restore preview remains subject to exact-head CI and merge in the current follow-up. Future changes must pass exact-head Laravel, Flutter, platform and security checks. CI does not replace live owner/admin, browser/device, backup-key recovery or disaster-recovery acceptance.
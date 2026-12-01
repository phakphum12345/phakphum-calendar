# Documentation Library API v1

**Implementation sequence:** PR #257 (document API), PR #258 (safe Markdown preview), PR #259 (document activity/audit), PR #260 (managed folders; this branch).

This is an incremental implementation record. It does not claim that backup/restore or offline conflict resolution is complete.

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

## Flutter behavior

The library supports personal/organization scopes, folder navigation and breadcrumbs, folder create/rename/move/delete, folder activity, Markdown import into the selected folder, document preview through the conservative Safe Markdown Renderer, document editing as a new revision, revision history/restore, and document activity.

## Remaining acceptance

Still not implemented or accepted: full CommonMark/GFM parity, tables/task lists/syntax highlighting/clickable links, export and complete backup/restore, offline drafts, reconnect sync and three-way conflict UI, retention/deletion policy, collaborative editing, and large-file streaming. No claim of full disaster recovery is made.

## Verification

The backend feature suite covers folder scope isolation, nested tree navigation, legacy path-to-folder linkage, rename/move propagation, cycle prevention, collision/version conflicts, non-empty deletion, idempotency and folder audit history. Exact-head Laravel, Flutter, platform and security checks remain mandatory before merge.
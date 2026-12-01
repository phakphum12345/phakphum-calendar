# Documentation Library API v1

**Implementation baseline:** PR #257, branch \`feat/documentation-library-api-v1\`.

This page documents the first backend and Flutter application slice. It is not a claim that the full documentation-tree product is complete.

## Authentication and scope

All routes are inside the existing authenticated API v1 middleware group. Send a Google ID token as a Bearer token. The authenticated user is the only source of personal ownership; clients cannot submit an owner user ID.

- \`personal\`: only the authenticated account can list, read, create, update, restore revisions, and delete its documents.
- \`organization\`: the user must have an active membership in the supplied organization. Active members can read; only \`owner\` and \`admin\` can write.
- The organization role is checked server-side for each write. UI visibility is only a convenience and is not an authorization boundary.

Use \`GET /api/v1/organizations\` to obtain organization IDs and the caller's membership role.

## Resource model

### Document

| Field | Meaning |
|---|---|
| \`id\` | UUID |
| \`scope\` | \`personal\` or \`organization\` |
| \`organization_id\` | Set only for organization scope |
| \`folder_path\` | Relative path metadata; currently not a managed folder entity |
| \`title\` | Human-readable title |
| \`filename\` | Markdown filename ending in \`.md\` |
| \`revision_id\` | Current immutable revision UUID |
| \`revision_number\` | Monotonically increasing revision number |
| \`revision\` | Compare-and-set token: \`v{number}:{sha256}\` |

### Revision

Revision bodies are encrypted with Laravel \`Crypt\` before storage. Each revision records its SHA-256 checksum, author, creation time, optional change note, and optional idempotency key. Prior revision rows are not edited when a new revision is created or restored.

## Endpoints

| Method | Path | Purpose |
|---|---|---|
| GET | \`/api/v1/documentation?scope=personal\` | List personal documents |
| GET | \`/api/v1/documentation?scope=organization&organization_id={uuid}\` | List organization documents |
| POST | \`/api/v1/documentation\` | Import/create a Markdown document |
| GET | \`/api/v1/documentation/{uuid}\` | Read current document and content |
| PUT | \`/api/v1/documentation/{uuid}\` | Append a new revision |
| GET | \`/api/v1/documentation/{uuid}/revisions\` | List revision metadata |
| POST | \`/api/v1/documentation/{uuid}/restore\` | Restore a prior revision as a new revision |
| DELETE | \`/api/v1/documentation/{uuid}\` | Soft-delete document |

### Create

Required fields: \`title\`, \`filename\`, \`content\`. Optional fields: \`scope\`, \`organization_id\`, \`folder_path\`, \`change_note\`, \`idempotency_key\`.

\`\`\`json
{
  "scope": "personal",
  "title": "Ward handbook",
  "filename": "ward-handbook.md",
  "folder_path": "policies/ward",
  "content": "# Ward handbook\n\nMarkdown source.",
  "idempotency_key": "client-generated-key"
}
\`\`\`

### Update

\`expected_revision\`, \`content\`, and \`idempotency_key\` are required. A stale revision returns HTTP 409 and does not overwrite the latest document. An idempotency key replay with the same content is safe; reusing a key for different content returns \`idempotency_key_conflict\`.

### Restore

Supply the current \`expected_revision\`, the historical \`target_revision_id\`, and an \`idempotency_key\`. Restore appends a new revision containing the selected historical content; it does not mutate or delete intervening history.

## Validation and error behavior

- Content must be non-empty UTF-8 and no larger than 2 MiB.
- Filenames must end in \`.md\`, must not contain path separators or control characters, and must be unique within the same scope and folder path.
- Folder path segments cannot be empty, \`.\`, \`..\`, or contain control characters.
- List page size is capped at 100.
- Revision conflicts return HTTP 409 with \`documentation_revision_conflict\` and the current revision token.
- Duplicate filenames return HTTP 409 with \`document_name_conflict\`.
- Missing or out-of-scope documents return HTTP 404 to avoid disclosing their existence.
- Inactive/non-member organization access and unauthorized organization writes return HTTP 403.

## Current implementation boundary

Implemented in this slice: authenticated personal/organization scope, membership-based access, owner/admin write checks, Markdown import/read/update, encrypted immutable revisions, revision restore, compare-and-set, idempotency, soft delete, app navigation, local \`.md\` file picking, and plain-source editor/history actions.

Not yet implemented or accepted: managed folder entities and tree CRUD, folder move/rename/cycle validation, Flutter activity timeline UI, export/backup/restore integration, offline drafts and conflict resolution, collaborative editing, retention policy, and large-file streaming. The safe renderer supports a deliberately conservative Markdown subset; full CommonMark/GFM, tables, task lists, syntax highlighting and clickable links are not claimed. The current UI deliberately displays Markdown as selectable plain text; it does not interpret HTML or execute file content.

## Verification

The API feature suite covers personal isolation, organization member read/write boundaries, duplicate and invalid inputs, stale revision rejection, immutable history and restore, and soft-delete behavior. Exact-head Laravel, Flutter, cross-platform and security checks remain required before merge.

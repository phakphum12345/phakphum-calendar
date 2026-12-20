# Documentation library and Markdown import specification

- Status: the initial document API, safe Markdown preview, audit history, managed folder tree and integrity-checked backup/restore flows are implemented in PRs #257–#261. Staged restore preview is implemented in the current follow-up slice; offline conflict resolution, chunked large-scope backup, scheduled cloud backup and full disaster recovery remain unimplemented or unaccepted.
- Reviewed: 2026-12-01.
- Scope: browse a documentation tree, create/edit Markdown documents and import an existing `.md` file without silently overwriting another version.
- Related: [product scope](PRODUCT_SCOPE_AND_USER_MODES.md), [user journeys](USER_JOURNEYS_AND_CAPABILITY_BOUNDARIES.md), [API error/request correlation](../protocols/API_ERROR_AND_REQUEST_CORRELATION_CONTRACT_2026-11-30.md), [security/tenant isolation](../domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md), [backup/restore](../domain/BACKUP_RESTORE_RECOVERY_MATRIX_2026-11-30.md).

## 1. Product intent

Provide an in-app documentation library for the calendar product. Users can browse folders and Markdown files, search within their authorized scope, preview a document, upload a local `.md` file and create a new revision of an existing document.

This is not a general-purpose file manager and is not an arbitrary code execution surface. The first release handles Markdown text only; images, PDFs, office files, remote embeds and arbitrary attachments are out of scope until separately specified.

## 2. Ownership and access model

Two scopes are supported in the initial implementation:

| Scope | Read | Create/update | Delete/restore |
|---|---|---|---|
| Personal | Owner only | Owner only | Owner only |
| Organization | Active organization members | Owner/admin initially; configurable later | Owner/admin initially |

Every document has a stable immutable document ID. Folder placement and display path are metadata, not identity. Moving or renaming a document must not change its ID or break revision links.

The API must derive the personal owner from the authenticated principal. For organization documents it must re-check active membership and the required role on every operation. Never trust a client-supplied owner ID, organization role or path as authorization.

If the product later wants ordinary organization members to edit documents, that is an explicit policy change with role-matrix tests, not an implicit client-side permission.

## 3. Tree and document model

Implemented entities (offline synchronization and full disaster-recovery behavior remain outside the initial scope):

- `documentation_folders`: folder ID, scope, owner/organization ID, parent folder ID, display name, normalized sibling-name key, relative path, optimistic version, timestamps and deleted timestamp.
- `documentation_documents`: document ID, scope, owner/organization ID, folder ID, title, normalized filename, current revision ID and revision number, timestamps and deleted timestamp. The v1 upload/preview contract accepts Markdown only; no MIME-type column is required.
- `documentation_revisions`: revision ID, document ID, monotonically increasing revision number, content checksum, encrypted Markdown content, author ID, created timestamp, optional change note.
- `documentation_audit_events`: append-only create/move/rename/upload/update/delete/restore events with actor, request ID, target IDs and safe metadata.

Constraints:
- Folder/document IDs are UUIDs or equivalent non-guessable stable identifiers.
- A normalized filename is unique within a folder/scope; conflicts are explicit.
- Parent folder must belong to the same scope and owner/organization.
- Cycles are rejected; deleting a folder with children requires explicit move or recursive-delete preview.
- Revisions are immutable. Updating a document creates a new revision and advances the current revision pointer using compare-and-set.
- A revision stores the author and checksum. The latest document content is a projection of its current revision, not the only copy.

## 4. Markdown upload contract

First release accepts only a local file with:
- extension `.md` (case-insensitive);
- valid UTF-8 content;
- non-empty content after whitespace normalization;
- configurable bounded size (proposed default 2 MiB);
- no path separators, traversal components, NUL bytes or control characters in the filename.

The client must:
1. read the selected file locally;
2. show filename, detected title, size and a rendered preview;
3. let the user choose an authorized destination folder;
4. detect same-name conflicts before upload;
5. submit the file with expected document revision or explicit create intent;
6. display the resulting document/revision ID and status.

A same-name file must never silently overwrite an existing document. The user must choose create a separate copy, replace by creating a new revision (with expected revision), or cancel.

## 5. Markdown safety and rendering

Treat uploaded Markdown as untrusted content.

- Disable raw HTML by default, or sanitize it through a strict allowlist before rendering.
- Never execute scripts, event handlers, embedded forms, iframes, arbitrary CSS, data URLs or JavaScript URLs.
- Allow safe headings, paragraphs, lists, tables, code blocks, blockquotes and local document links.
- External links must use HTTPS where possible and open through a controlled link handler; do not auto-fetch remote content.
- Images are not part of the first upload contract. Do not fetch remote images automatically.
- Code blocks render as text; never execute code or Mermaid/diagram source as an application action.
- Prevent stored XSS in browser and mobile WebView rendering.
- Escape document titles, filenames and metadata independently of Markdown body sanitization.

## 6. API contract proposal

All endpoints live under the authenticated API group and inherit request-ID middleware. Implemented route names and remaining target behavior are documented in [Documentation Library API v1](../api/DOCUMENTATION_LIBRARY_API_V1.md).

| Method | Proposed route | Purpose |
|---|---|---|
| GET | `/api/v1/documentation/tree` | List folders/documents for an authorized scope, paginated |
| POST | `/api/v1/documentation/folders` | Create folder |
| PATCH | `/api/v1/documentation/folders/{folderId}` | Rename/move folder with expected revision |
| POST | `/api/v1/documentation/documents` | Create Markdown document or import file |
| GET | `/api/v1/documentation/documents/{documentId}` | Read metadata and current revision |
| PUT | `/api/v1/documentation/documents/{documentId}` | Create new revision with expected current revision |
| GET | `/api/v1/documentation/documents/{documentId}/revisions` | List revision metadata |
| POST | `/api/v1/documentation/documents/{documentId}/restore` | Restore a prior revision by creating a new current revision |
| DELETE | `/api/v1/documentation/documents/{documentId}` | Soft-delete with audit event |

All writes require request correlation and an idempotency key scoped to the authorized owner/organization scope and operation. The server records the authenticated actor and request ID in append-only audit events. Update/restore operations require expected revision. A stale revision returns conflict and must preserve the local draft.

## 7. Offline and conflict behavior

- Cache the authorized tree and current document revisions locally for read-only offline access.
- Offline edits remain local drafts; they are not represented as committed server revisions.
- On reconnect, compare the server current revision with the draft's base revision.
- If unchanged, submit with compare-and-set.
- If changed, preserve both versions and present a three-way conflict view; never last-write-wins silently.
- A deleted/revoked document or lost organization membership must not be resurrected by an offline queue.

## 8. Search, navigation and accessibility

- Search title and Markdown text only within the caller's authorized scope.
- Tree listing is paginated and bounded; do not download every document body to render the folder tree.
- Provide breadcrumb navigation, empty/loading/error states, keyboard navigation and screen-reader labels.
- Preserve heading hierarchy, code-block copy, table semantics and focus order.
- Search results must not reveal titles or snippets from inaccessible organizations or personal scopes.

## 9. Storage, privacy and recovery

- Store content server-side in the existing Laravel backend with owner/organization scoping and encryption at rest for document revision payloads.
- Never store Google access/refresh tokens in document content or audit metadata.
- Do not include private Markdown bodies in routine logs or analytics.
- Export and backup must preserve document IDs, folder relationships, revision history, checksums and scope ownership.
- Restore must validate ownership and schema in a no-write preview, show planned insert/skip counts, then revalidate atomically on apply and avoid overwriting newer documents.
- Define retention and deletion behavior for soft-deleted documents, immutable revisions and audit events before production.

## 10. Acceptance tests

- Personal user cannot list/read/write another user's folder or document by guessing IDs.
- Organization member cannot access another organization's document; inactive membership is denied immediately.
- Owner/admin policy is enforced server-side for writes/deletes/restores.
- Filename collisions, path traversal, Unicode normalization, duplicate uploads and stale revision updates are handled deterministically.
- Invalid UTF-8, oversized file, empty file, raw HTML/script, JavaScript URL, data URL and malformed Markdown are rejected or safely rendered.
- Raw HTML cannot execute in browser/WebView.
- Offline draft survives app restart; stale sync preserves both versions.
- Folder move cannot create cycles or cross scope.
- Revision restore creates a new immutable revision; previous history remains.
- Backup/restore preserves document/folder/revision relationships and does not cross tenant boundaries. Preview performs no writes, reports planned insert/skip counts, and detects conflicts before apply.
- Search never leaks inaccessible titles/snippets.
- Tests cover Android, iOS, Web and Windows navigation/rendering behavior.

## 11. Open decisions before production acceptance

The following are proposed defaults, not user-approved product policy:
- maximum upload size (default 2 MiB);
- whether organization members may edit or only owner/admin;
- whether folders can be shared across departments;
- whether image attachments are needed in v1;
- offline editing vs read-only offline mode;
- retention period and export format;
- whether imported Markdown is editable in-app or initially read-only.

Implementation must not silently choose broader permissions, arbitrary attachment support or last-write-wins behavior.

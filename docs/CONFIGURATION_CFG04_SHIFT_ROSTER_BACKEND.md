# CFG-04 — Shift Templates and Roster Catalog Backend Persistence

Status: implementation contract; no production repository is switched to remote persistence by this document alone.

## Goal

Move the two user-authored configuration aggregates to the versioned Laravel configuration-document API introduced by CFG-02/CFG-03, while retaining the existing local stores as an offline cache and migration source:

- `shift.templates.v1`: editable shift definitions (code, display labels, time interval, color, working hours, location/calendar metadata, reminder, rate, active state and order).
- `roster.template-catalog.v1`: reviewer-approved reusable layout records, scopes and their append-only revisions.

Personal and organization documents must use their matching API scope. A personal document must never be copied into an organization scope implicitly, and organization data must never leak into a personal namespace.

## Non-negotiable data safety rules

1. Existing SharedPreferences data is user data. Do not clear, replace, or silently re-seed it during rollout.
2. A missing server document is version 0 with a null payload. It is not proof that the local store is empty.
3. A null/empty server payload must never overwrite a non-empty local snapshot.
4. A first migration is an explicit, idempotent operation. Upload the complete local snapshot using `expected_version: 0`; only mark it migrated after the server returns and the client validates the persisted document and version.
5. If the server already has a non-empty document and local data differs, stop and expose a conflict requiring an explicit choice. Never use last-write-wins.
6. Every write uses the last observed server version. A 409 is a conflict, not a retry signal. Reload the remote snapshot and preserve the local pending snapshot for comparison.
7. A transport failure after a write is ambiguous. Do not retry automatically. Read the document before deciding whether the write committed.
8. Offline edits remain in the local store with a durable pending state. They must not be represented as synchronized.
9. Account changes invalidate in-flight operations and cache access. Personal cache keys must include a stable authenticated account namespace; organization keys must include organization ID and configuration key.
10. Confirmed user configuration is immutable from the perspective of imports. Import analysis may propose changes, but only an explicit user action may change confirmed configuration.

## Payload contracts

### Shift templates

The document payload is a JSON object:

- `formatVersion`: codec version.
- `templates`: complete list encoded by the existing `ShiftTemplateJsonCodec`.

The server document version is separate from the payload codec version. Preserve every field and stable template ID. No global shift labels, time intervals, or clinic assumptions may be introduced by this migration.

### Roster template catalog

The document payload is a JSON object:

- `formatVersion`: codec version.
- `templates`: complete list encoded by the existing `RosterTemplateCatalogCodec`.

Preserve template scope, identity, semantic fingerprint, source fingerprint, reviewer identity/time, layout and the entire contiguous revision history. The catalog must continue to exclude staff names, assignments and raw OCR text.

## Local metadata

Persist synchronization metadata separately from the user payload. Minimum fields:

- authenticated owner namespace;
- scope type and scope ID;
- config key and payload format version;
- last confirmed server document version;
- last confirmed payload digest;
- migration state (`not_started`, `pending_upload`, `synchronized`, `conflict`, `ambiguous_write`);
- pending local payload digest and last error/request ID, when present.

Metadata writes must be atomic from the repository's perspective and verified by read-back. Do not store bearer or ID tokens.

## Read and write algorithm

### First read / migration

1. Load and validate the local snapshot and its metadata.
2. Fetch the remote document for the exact authenticated scope.
3. If the remote version is 0 and local data is non-empty, preserve the local snapshot and stage a one-time migration proposal. Upload only through the explicit migration confirmation path.
4. If both sides are empty, return an empty catalog; existing controller defaults may be seeded locally only under their current explicit empty-store behavior. Do not silently upload defaults as user choices.
5. If remote is non-empty and local has no prior server digest, compare snapshots. Adopt remote only if local is empty; if both contain data and differ, surface a conflict.
6. If metadata proves the local cache matches the previously confirmed remote digest, refresh it from the newer remote version. If local has pending edits, do not replace them.

### Save

1. Validate and encode the complete aggregate.
2. Persist a local pending snapshot before network activity, then read it back.
3. Send one PUT with the last observed `expected_version`; never retry a PUT after timeout/connection loss.
4. On success, validate scope, config key, payload and strictly increasing version; persist the returned snapshot and synchronized metadata, then read back.
5. On 409, preserve the pending local payload and current remote version; return a conflict result for explicit resolution.
6. On network/auth failure, keep the pending local snapshot and report offline/unauthenticated state. Never claim the data is synchronized.

### Delete

A removed template is represented by the complete updated aggregate and versioned document write. Do not delete the configuration document or revision history. Preserve the existing soft-deactivation behavior for shift templates where schedule history references the template.

## Implementation slices

- **CFG-04A:** Add typed codecs/payload adapters, local sync metadata, digest comparison, and deterministic migration/conflict state machine with unit tests. No production DI switch yet.
- **CFG-04B:** Add remote-backed shift-template repository and inject it only when `ORGANIZATION_API_BASE_URL` is configured. Keep local-only behavior unchanged otherwise.
- **CFG-04C:** Add remote-backed roster catalog repository using lazy authenticated-user resolution; preserve account-switch guards and serialized mutations.
- **CFG-04D:** Add organization-scope support, explicit migration/conflict resolution UI entry points, audit/revision read-back and end-to-end tests.

## Required test matrix

- Existing local data + remote version 0: local snapshot preserved; migration is staged; no silent upload.
- Empty local + empty remote: empty result; no destructive write.
- Empty local + non-empty remote: remote adopted and cached.
- Matching local cache + newer remote version: refresh only when there are no pending local edits.
- Different local and remote snapshots: conflict; neither side overwritten.
- Offline save: local pending snapshot survives restart; no false synchronized state.
- 409: no retry; local pending data remains available for resolution.
- Ambiguous timeout after PUT: no retry; subsequent GET resolves commit status.
- Account switch during GET/PUT: result discarded; no cross-account cache write.
- Organization membership revoked: API denial leaves local pending data intact.
- Round-trip codec tests preserve every shift-template field and every roster-template revision.
- Deactivation/deletion preserves historical schedule references and never deletes revision history.
- Importing a roster never mutates confirmed shift templates or catalog records without explicit approval.

## Release gate

Do not enable remote-backed repositories in production until all slices and the test matrix pass on the exact PR head, including Laravel feature tests, Flutter unit/widget tests, web build, Android build, Windows/Linux quality gates and the repository's final evidence gate. A docs-only or CI-only pass is not evidence that runtime persistence is complete.

# Backup, restore and recovery evidence matrix

- Status: source-reconciled recovery contract; the documentation-library backup/restore slice is implemented in PR #261 and a verified single-Schedule backup/restore slice is implemented in PR #292. Complete application backup/restore remains unimplemented.
- Reviewed: 2026-12-03.
- Code baseline rechecked: `main` `d0a64c021cc7eed71c2149dafaae4da6b92d7dd3`.
- Sources inspected: `TimelineArchiveService`, `RosterRevisionService`, `RosterHistoryRestoreWorkflow`, `GridRosterImportWorkflow`, `GridRosterBundleJournal`, `DriveArchiveService`, `CanonicalScheduleBackupArtifactCodec`, `CanonicalScheduleBackupService`, Schedule Workspace backup/restore actions and tests, Schedule repository/API, `DocumentationBackupController`, `DocumentationBackupService`, documentation migrations, `DocumentationBackupApiTest` and [ADR-0012](../adr/ADR-0012-timeline-persistence-and-drive-backup.md).
- Related: [integration protocol](../protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md), [schedule/domain lifecycle](DOMAIN_RULES_AND_LIFECYCLES.md), [roster import reliability](../ROSTER_PARSER_RELIABILITY_SPEC.md).

## 1. Recovery assets are distinct

The current project has several recovery-related stores and workflows. They must not be described as one complete backup system.

| Asset | Observed implementation | What it protects | What it does not prove |
|---|---|---|---|
| Canonical Schedule persistence | Local Schedule repository plus owner-scoped Laravel Schedule API with revision/CAS and encrypted payload | Current canonical schedule state and conditional remote persistence | Complete source workbook fidelity, all app settings, cross-tenant ownership transfer or full application backup |
| Canonical Schedule backup artifact (PR #292) | Versioned `shift-tools.schedule-backup` JSON artifact; exports one persisted Schedule with source revision, UTC timestamp and SHA-256 payload fingerprint; restore validates schema/identity/fingerprint and uses absent-revision conditional create with read-back verification | Portable export and non-destructive restore of one canonical Schedule identity; refuses overwrite and tombstoned identity recreation | Not an account-wide backup; plaintext and unencrypted; SHA-256 is not authentication/encryption; excludes settings, workbooks, transactions/Shift Pay, notifications, organization membership, Google Calendar events and tombstones |
| Grid import journal | Local two-slot PREPARED/COMMITTED bundle journal plus optional authenticated, owner-scoped backend journal; canonical Schedule payload and provenance are encrypted in the backend | Cross-device recovery of an accepted Grid Schedule + privacy-minimized import provenance, with explicit conflict assessment | Full workbook/source snapshot, all app data, transactions/pay/organization backup, or a distributed atomic transaction |
| Local Timeline archive | `TimelineArchiveService` in SharedPreferences | Google Drive revision snapshots and resumable per-file checkpoints | Cloud backup, device-loss recovery, full account export or atomic multi-entity backup |
| Drive revision reader | `RosterRevisionService` reads Google Drive revision metadata and XLSX exports | Read-only source history when provider revisions/export links are available | Guaranteed indefinite history, full workbook metadata preservation or a backup writer |
| History restore workflow | `RosterHistoryRestoreWorkflow` scans a Drive revision, asks for review/decisions, converts and commits via import workflow | A reviewed Drive revision can be restored into a canonical Schedule using conditional commit | Restoration of transactions, pay statements, settings, all local history or a lossless workbook round-trip |
| Monthly Drive archive | `DriveArchiveService` makes idempotent monthly copies of the original file | Separate source-file copy in user-visible Drive | Timeline archive backup, canonical Schedule backup or verified restore |
| Documentation library backup | PR #261 adds a scope-bound Laravel export/restore API for folders, documents, encrypted revisions and document/folder audit events, with SHA-256, APP_KEY HMAC, count validation and merge-only restore | Documentation-library data in the same compatible user/organization scope and APP_KEY | Schedules, transactions, Shift Pay, user settings, OAuth/session secrets, chunked large scopes or complete disaster recovery |
| Cloud Timeline backup | No complete implementation found; ADR-0012 remains proposed | Not available | Cross-device recovery and disaster recovery must not be claimed |

The Grid import journal is a separate recovery mechanism, not the Timeline archive. The local `GridRosterBundleJournal` keeps two alternating records and verifies PREPARED/COMMITTED writes by read-back. When the backend gateway is configured, `ScheduleImportJournalController` stores owner-scoped PREPARED/COMMITTED records, requires a matching PREPARED record before COMMITTED, validates the accepted Schedule fingerprint and encrypts Schedule/provenance payloads with Laravel Crypt. `GridRosterImportWorkflow` discovers local/remote records, shows a read-only recovery assessment and requires explicit user confirmation before replay. It refuses stale base revisions and recognizes an already-applied accepted fingerprint.

This is useful cross-device recovery for a reviewed Grid import bundle, but it is not a general-purpose backup: the provenance envelope omits raw workbook bytes/cell values, and it does not cover transaction, Shift Pay, settings or all organization records. Local, remote-journal and canonical Schedule writes are separate stages with recovery logic, not one distributed transaction.

## 2. Local Timeline archive behavior

Observed `TimelineArchiveService`:
- persists revision records, an index and checkpoints in SharedPreferences;
- hashes the supplied account ID and source file ID into a local storage scope;
- hashes revision IDs for record keys;
- writes the revision record before updating the revision index;
- stores snapshot title, spreadsheet/sheet identifiers, hidden state, rows and background colors;
- stores checkpoint next index, total, completion flag, update time and optional last error;
- reads records in batches with event-loop yields;
- reports missing/corrupt records through a callback rather than silently treating them as valid;
- can merge a legacy account scope forward without deleting legacy records.

The account scope is based on the caller-supplied `accountId`; tests use an email-like account identifier. The inspected service does not itself prove that every caller supplies a stable immutable Google subject. Account identity migration and account switching therefore remain acceptance items.

The archive is local to the device's SharedPreferences store. It is not encrypted by this service and is not a remote backup. A lost/uninstalled device can lose this archive unless another independently verified backup exists.

## 3. Google Drive revision retrieval
Google's current Drive API documentation explicitly warns that `revisions.list` can return an incomplete history for files with large revision histories, including frequently edited Google Sheets, and that older revisions may be omitted. Google also documents that older blob revisions can be purged automatically (typically after 30 days, or earlier when the file has 100 non-Keep-Forever revisions and another revision is uploaded). Google Workspace editor revisions can be merged, so the API list is not guaranteed to expose every edit. Therefore, even a successful paginated `RosterRevisionService` read cannot be treated as a complete immutable backup or as proof that every historical version is recoverable.

External references:
- [Drive API revisions.list](https://developers.google.com/workspace/drive/api/reference/rest/v3/revisions/list)
- [Drive API changes and revisions overview](https://developers.google.com/workspace/drive/api/guides/change-overview)
- [Drive API manage revisions](https://developers.google.com/workspace/drive/api/guides/manage-revisions)


Observed `RosterRevisionService`:
- lists Drive revisions using paginated API calls;
- sorts revisions by modified time;
- downloads XLSX revision exports in small batches;
- retries selected transient HTTP statuses with bounded backoff and capped Retry-After;
- has a transient read path that filters already-known revision IDs before downloading;
- reports skipped revisions in the transient path;
- has a normal read path with a process-memory cache.

It is a read-only revision reader. A missing export link, unavailable revision, download error or parse error can mean that revision is not returned. Provider history availability is not a substitute for a verified backup policy.

## 4. Reviewed revision restore

Observed `RosterHistoryRestoreWorkflow`:
1. Requires a non-empty Drive revision ID.
2. Computes a SHA-256 source fingerprint from revision ID, modified time and snapshot content.
3. Scans the revision snapshots through the workbook scanner.
4. Prepares the normal grid-import review context for a target Schedule.
5. Requires explicit assignment decisions and employee/shift-template mappings during conversion.
6. Commits through `GridRosterImportWorkflow`, including the existing journal and conditional Schedule write path.

This is safer than blindly replacing the current Schedule, but it is a domain-specific roster revision restore. The snapshot model currently stores rows/background colors and sheet metadata; it does not establish lossless preservation of every original workbook formula, merged-cell/style detail, external link, drawing or arbitrary binary asset.

## 5. Monthly Drive archive is not a backup system

`DriveArchiveService` searches for a prior monthly copy using app properties `sourceApp`, `sourceFileId` and `period`. If found, it returns the existing copy; otherwise, it copies the original Drive file and records those properties.

This feature is an idempotent source-file archival copy. It does not back up local Timeline checkpoints, canonical Schedule state, user settings, transaction evidence, Shift Pay snapshots/statements or organization records. It does not implement restore validation or a verified backup manifest.

## 6. Canonical Schedule remote persistence

The Laravel Schedule API:
- scopes records to authenticated `owner_user_id` and `schedule_id`;
- requires `expected_revision` on writes/deletes;
- returns explicit live/deleted/absent state;
- stores a versioned canonical schedule payload;
- encrypts payloads using Laravel Crypt with an `enc:v1:` prefix while retaining a legacy read path.

This is remote canonical persistence with concurrency control. It is not a full export of all application data, a cross-device conflict-free merge engine or a complete backup/restore service.

### 6.1 Per-Schedule portable backup and safe restore (PR #292)

The Schedule Workspace now exposes JSON export/import for one canonical Schedule. `CanonicalScheduleBackupArtifactCodec` writes format `shift-tools.schedule-backup`, version 1, the persisted Schedule payload, source Schedule ID/revision, UTC export timestamp and SHA-256 fingerprint of the canonical payload. Decode rejects unsupported format/version, malformed schema, invalid UTC metadata, Schedule identity mismatch and fingerprint mismatch.

`CanonicalScheduleBackupService.exportPersistedSchedule` reads the persisted repository snapshot and its exact revision; it does not export unsaved editor changes. `restoreOnlyIfAbsent` requires revision-aware repository capabilities and an explicit absent revision, writes through conditional `saveIfRevision`, refuses an existing Schedule and a tombstoned identity, then reads the Schedule back and compares canonical payload values. The Workspace reloads after successful verification.

The UI warns that the JSON contains roster/employee information and is not encrypted. The fingerprint detects payload changes relative to the artifact's embedded digest; it is not a signature, authentication mechanism or confidentiality control. This is a single-Schedule recovery artifact, not a complete application backup or an automatic local-to-backend migration. The feature has codec/service unit coverage in `test/canonical_schedule_backup_service_test.dart`.

## 7. Target complete backup/restore protocol

Before implementation, define the backup boundary explicitly. At minimum, distinguish:
- canonical schedules and their revisions;
- employees, departments, shift templates and user settings;
- import provenance and journals;
- transaction participants, transfer legs, approvals, Calendar verification and fulfillment events;
- Shift Pay profiles, rule versions, calculation snapshots, work confirmations, statements and corrections;
- Timeline archives and checkpoints;
- organization membership and policy data, subject to ownership and privacy rules.

Target workflow:
1. Build a versioned manifest with owner/tenant scope, included resource types, schema versions, source revisions, creation time and integrity digests.
2. Exclude OAuth tokens, access/refresh credentials, secrets and transient session state.
3. Encrypt sensitive backup data and define key ownership, rotation, recovery and revocation.
4. Upload immutable backup objects; publish the manifest only after each payload is verified.
5. On restore, download into an isolated staging area and verify signature/checksum, ownership, schema and all referenced IDs.
6. Produce a preview and conflict report; never overwrite a newer live Schedule or merge organization data without explicit authorization.
7. Commit through transactional/revision-aware boundaries where possible; retain a recovery point and rollback path.
8. Record a restore audit event and verify counts, references, totals and domain invariants.
9. Preserve source evidence and legacy stores until post-restore validation is complete.

## 8. Required recovery acceptance matrix

| Scenario | Required outcome | Current evidence |
|---|---|---|
| App restart | Local archive/checkpoint can be reloaded | SharedPreferences tests cover this |
| Duplicate revision download | No duplicate archive record | Local archive idempotency test |
| Corrupt/missing revision record | Report skipped evidence; do not silently accept | Local archive test |
| Interrupted Drive history retrieval | Resume safely without advancing past unpersisted revision | Revision-before-index ordering; full crash/restart matrix pending |
| Restore old revision over newer Schedule | Conflict/preview; no stale overwrite | Conditional commit foundation; user-facing three-way recovery acceptance pending |
| Device loss/reinstall | Restore from remote verified backup | Not implemented |
| Account switch | No cross-account data exposure | Local scope hashing tests; stable-subject integration acceptance pending |
| Organization restore | Verify tenant authorization and ownership | Not implemented as complete backup/restore |
| Transaction/pay history recovery | Restore immutable lifecycle/pay evidence consistently | Not implemented as full backup/restore |
| Partial/corrupt cloud backup | Do not activate; keep existing data intact | Cloud backup not implemented |
| Key loss/rotation | Documented recoverability without exposing plaintext | Not implemented |

## 9. Explicit delivery status

- Local Timeline revision persistence: implemented foundation.
- Drive revision retrieval: implemented read-only foundation.
- Reviewed Drive revision → canonical Schedule restore: implemented foundation with tests.
- Monthly original-file Drive copies: implemented as a separate feature.
- Canonical Schedule remote persistence/CAS: implemented foundation.
- One persisted canonical Schedule JSON export and create-only, verified restore: **implemented in PR #292**; plaintext and single-Schedule scope only.
- Complete cross-device application backup: **not implemented**.
- Documentation-library backup/restore: **initial scoped implementation in PR #261; not an application-wide backup**.
- Complete restore of transactions, Shift Pay, organization state and all settings: **not implemented**.
- Backup encryption/key recovery, retention, restore drills and disaster-recovery acceptance: **pending**.

The proposed ADR-0012 must remain proposed until its migration, cloud backup, restore and multi-platform acceptance gates are implemented and verified.

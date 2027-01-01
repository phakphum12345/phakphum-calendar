# Personal workspace backup inventory — 2027-01-01

- Repository: `phakphum12345/phakphum-calendar`
- Source baseline reviewed: `c1dff689c57bf7cebdc10a2b336a7e436042ed79`
- Parent acceptance: Issue #460 (workspace backup/restore expansion)
- Status: **PARTIAL — source inventory verified; full export/restore not implemented**

This inventory records what the current source actually persists and what the first personal-workspace archive can safely carry. It is not a claim that a complete workspace can already be restored.

## Verified persistence surfaces

| Record family | Current source evidence | Backup status | Important boundary |
|---|---|---|---|
| Canonical Schedule and deletion tombstones | `ScheduleWorkspaceBackupService`, `ScheduleWorkspaceBackupCodec`, `ScheduleCollectionReader`, revision/CAS writer interfaces | Implemented in Schedule workspace archive | Stable double-read snapshot, versioned records, tombstone provenance, preview-first create-only restore, per-record revision checks and read-back are covered by tests. |
| Employees | `SharedPreferencesEmployeeRepository`, `EmployeeJsonCodec`, `NamespacedEmployeeKeyValueStore` | Included by `PersonalWorkspaceBackupCodec` v1 | Employee repository exposes find/save/delete, but no repository-level revision/CAS contract. Namespaced storage exists as a wrapper; the archive owner namespace is not itself a restore authorization decision. |
| Personal shift templates | `SharedPreferencesShiftTemplateRepository`, `ShiftTemplateJsonCodec` | Included by `PersonalWorkspaceBackupCodec` v1 | Repository supports a configurable storage-key override, but its interface has no revision/CAS or immutable revision-history API. |
| Configuration sync metadata | `SharedPreferencesConfigurationSyncMetadataStore`, `ConfigurationSyncMetadata` | Not included | This stores synchronization metadata keyed by owner/scope/config identity, not the configuration document payload or complete settings state. |
| Configuration documents | `ConfigurationDocumentApiClient` | Not included | Personal/organization documents are server-owned versioned payloads with server-side CAS; a local sync-metadata store is not a backup of those documents. |
| Shift Pay / compensation | `ShiftPayBackendConfiguration`, server-backed Shift Pay flows, `ShiftPayStatementExportService` | Not included | The export service renders a server-owned immutable statement snapshot; it is not a local editable compensation-rule/evidence repository. Do not archive statements or payroll data without a separately accepted privacy/ownership contract. |

## Personal workspace archive v1

`PersonalWorkspaceBackupCodec` currently wraps exactly three sections:

1. `schedules` — existing Schedule/tombstone archive.
2. `employees` — employee JSON codec output.
3. `shift_templates` — shift-template JSON codec output.

The envelope has an explicit non-empty `owner_namespace`, UTC export timestamp, per-section SHA-256 digests and a manifest digest. It rejects duplicate section kinds, missing/unknown section kinds, duplicate record IDs, unsupported fields and tampered payloads. Its source comment explicitly excludes credentials, tokens and source-file bytes.

**Critical limitation:** this is a codec-only first slice. It does not currently export all the record families above, validate cross-record references, perform a namespace-authorized restore, apply employee/template writes, or prove post-restore read-back for the complete personal workspace.

## Required next implementation slices

1. Add owner-scoped collection/export adapters for employees and shift templates; define stable record identity, deletion semantics, schema version and source revision before adding restore writes.
2. Inventory actual user settings and local clinic/location configuration stores. Do not mistake configuration sync metadata for the configuration payload.
3. Define a separate accepted policy for Shift Pay rules, evidence and immutable statements; keep credentials, tokens and original XLSX/PDF/image bytes excluded.
4. Add cross-record reference validation (Schedule assignment → employee/template, template/location and any accepted pay-rule references) and actionable preview diagnostics.
5. Add preview-first, create-only restore with explicit per-record conflict/update decisions, exact revision checks, idempotent retries, interruption recovery and read-back.
6. Prove guest/personal/account/organization namespace isolation. The archive's `owner_namespace` field alone must never authorize crossing a destination namespace.

## Existing automated evidence

- `test/schedule_workspace_backup_service_test.dart` covers Schedule/tombstone archive round-trip, stable collection export, preview/confirmation, create-only restore, tombstone replay, idempotent retry and destination revision conflict.
- `test/personal_workspace_backup_codec_test.dart` covers the three-section envelope, owner namespace presence, duplicate employee IDs, tampered section payload and missing section rejection.
- These tests do not establish a complete personal-workspace restore or installed-device backup acceptance.

## Acceptance boundary

Issue #460 remains open. Do not claim full workspace backup/restore until every supported record kind has a verified owner-scoped export and safe restore contract, exact-head CI passes, and installed-app restore/read-back is accepted. Production multi-device reconciliation remains blocked on the separate API tenancy and authorization acceptance in #425.

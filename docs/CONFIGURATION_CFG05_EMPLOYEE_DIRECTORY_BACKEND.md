# CFG-05 — Personal Employee Directory Backend Persistence

## Scope

Persist the personal employee directory through the versioned Laravel configuration-document API while keeping a separate account-scoped offline cache.

- Configuration key: \`employee.directory.v1\`.
- Scope: authenticated personal account only. Organization-wide directory sharing is a separate authorization and membership workflow; this slice does not copy personal employees into an organization.
- Flutter composition selects this repository only when \`ORGANIZATION_API_BASE_URL\` is configured. Local-only builds retain the existing SharedPreferences repository.
- The legacy device-wide SharedPreferences directory remains untouched and is exposed only through an explicit migration preview.

## Safety contract

1. The signed-in Google account is resolved at operation time and rechecked after asynchronous boundaries.
2. The local cache key is a SHA-256 digest of the account namespace; raw account identifiers are not used as preference keys.
3. Ordinary startup reads never import legacy device-wide data or upload a first migration.
4. A first migration requires an explicit confirmation, an exact snapshot comparison against the preview, and remote version zero.
5. Existing remote documents are never replaced by an unreviewed local snapshot.
6. Writes use the server's expected-version compare-and-swap contract and a read-back digest check.
7. HTTP 409 becomes a durable conflict state. A transport failure with an unknown outcome becomes an ambiguous-write state and is not automatically retried.
8. Offline local changes remain cached. They are not described as synchronized until the server read-back matches.
9. The legacy source remains in place after migration; cleanup is not part of this workflow.

## UI behavior

The Employee Directory exposes a separate “ตรวจสอบข้อมูลเดิมในอุปกรณ์” action only when the backend repository is active. It reads the candidate only after the user requests it, shows a preview, explains that the old device-wide data is not automatically associated with the current account, and requires confirmation before migration.

## Not claimed by this slice

- Organization-shared employee directory or cross-organization membership mapping.
- Automatic merge of independently edited directories across devices.
- Live production Laravel deployment or database concurrency acceptance.
- Google Contacts synchronization as a substitute for the canonical backend directory.
- Deletion of legacy local data.

## Acceptance

- Account A and account B have separate local caches.
- Remote empty document does not overwrite or implicitly import legacy local data.
- Explicit migration rejects missing approval, changed preview snapshots, and non-empty remote documents.
- Successful migration uses expected version zero and verifies the returned payload digest.
- Offline and ambiguous writes retain local data and durable sync metadata.

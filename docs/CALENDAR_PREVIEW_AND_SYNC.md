# Calendar preview and synchronization contract

- Status: source-reconciled implementation foundation; live provider acceptance remains partial.
- Reviewed: 2026-11-30.
- Code baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Primary sources: `GoogleCalendarSyncGateway`, `CalendarSyncPlanBuilder`, `ResilientCalendarSyncExecutor`, `ResumeSyncService`, `BackendCalendarSyncCoordinationGateway`, sync history and failed-operation repositories, and their tests.
- Related: [integration protocols](protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md), [transaction Calendar E2E](SHIFT_TRANSACTION_CALENDAR_SYNC_E2E.md), [ADR-0004](adr/ADR-0004-calendar-sync.md).

## 1. Preview and mutation boundary

The synchronization flow separates desired schedule data, a comparison plan, explicit user preview/confirmation and provider execution.

The plan builder compares desired events against managed provider events using stable sync identity and creates insert, update and delete operations. The preview layer can also represent unchanged and blocked/conflict cases. The executor receives an already-confirmed plan; it must not infer business meaning from a cell color or parse a workbook during provider mutation.

The application must preserve:
- unmanaged Calendar events;
- user-owned event fields not managed by the app;
- source schedule and transaction history;
- user-confirmed overrides and their provenance.

A successful provider mutation is not transaction fulfillment. For a shift transaction, the separate transaction verifier must read back and validate each mapped event; actual-work fulfillment is another recipient/time/evidence-gated action.

## 2. Managed event identity

Current managed events use the private extended property `sceSyncId`. The gateway also recognizes legacy markers (`syncId` and `managedBy=phakphum-calendar`) for compatibility. The previous CalendarService format is eligible for legacy adoption only when its private properties contain `sourceApp=phakphum_shift_calendar` and a non-empty `sourceKey`.

Unmarked Calendar events are personal/unmanaged data and are not candidates for automatic legacy adoption, even when their title and time happen to match a roster shift. Supporting an older event without an ownership marker requires a separate explicit review/mapping path; title/time similarity alone is not proof of app ownership.

The plan builder maps a desired event to the existing event by sync ID. An update carries the event ID, expected ETag and expected managed identity. A delete carries the same preconditions. Legacy deletes are ordered before writes so that compatibility migration does not accidentally duplicate the old event.

The deterministic event ID and managed sync identity are distinct identifiers with an explicit mapping; neither should be reused as the source-cell or transaction-transfer ID.

## 3. Current provider read behavior

`GoogleCalendarSyncGateway` currently:
- lists events for an explicit `timeMin`/`timeMax` window;
- uses `singleEvents: true` and paginates with `nextPageToken`;
- requests up to 2,500 events per page;
- defaults the calendar ID to `primary` unless a selected ID is supplied;
- applies a 20-second provider request timeout;
- interprets event timestamps using the current hard-coded `Asia/Bangkok` wall-time offset in this gateway;
- filters managed and legacy-comparable events separately.

**Important limitation:** this is bounded time-window listing with page-token pagination. The inspected gateway does not persist or send Google Calendar `syncToken` values and does not implement token-based incremental inbound synchronization. It re-lists the selected time window. Do not describe this implementation as Google incremental sync.

Google's official incremental-sync protocol requires an initial full sync, persistence of `nextSyncToken`, subsequent requests using that token, pagination with the same query parameters, and a full resynchronization when the server returns HTTP 410 for an invalidated sync token. The current app has not implemented that cursor contract.

## 4. Conditional writes and conflict handling

For conditional update/delete, the gateway re-reads the target event and checks:
- the event still has the expected managed sync identity;
- an ETag exists and matches the value captured by preview;
- the provider mutation uses `If-Match`.

A 412 precondition failure is a conflict: stop and refresh preview. It is not permission to overwrite a newer user/provider edit.

For delete, a missing event (404/410) is already the desired terminal state and is treated as an idempotent delete retry. This is distinct from a Calendar list request receiving 410 because its sync token expired; the current gateway does not send a sync token.

## 5. Retry, history and shared coordination

`ResilientCalendarSyncExecutor`:
- writes local sync history;
- performs bounded retries (default maximum two attempts);
- tracks each insert/update/delete operation;
- persists failed operations for later resume;
- uses insert reconciliation to look for an already-created deterministic event after an ambiguous insert outcome;
- uses conditional ETag/managed-identity operations for update/delete;
- reports success, partial success or failure rather than hiding failed operations.

When backend coordination is configured, a stable Schedule ID is required. The client acquires a server lease, heartbeats it, records operation key/type/payload hash/payload, updates operation state and releases the lease. The default lease TTL is 60 seconds and the client validates a configured TTL range. Resume can recover a failed server run only when a durable operation ledger exists; it does not blindly replay a run with missing ledger evidence.

Local failed-operation records and backend coordination records serve different purposes. Neither is a complete backup of the canonical Schedule or transaction ledger.

## 6. Timezone and source-of-truth constraints

The inspected engine gateway currently hard-codes `Asia/Bangkok` for wall-time conversion. This must be reconciled with per-user and per-organization roster timezone settings before claiming multi-timezone support. A date-only roster day, an offset-aware instant and a provider wall-time are different values.

The source schedule, effective schedule, provider Calendar projection, transaction event verification and actual-work fulfillment remain separate evidence layers.

## 7. Target incremental sync protocol

If the product adopts Calendar sync tokens:
1. Perform an initial full sync for a stable collection/query.
2. Persist `nextSyncToken` only after all pages and corresponding local changes commit.
3. Reuse the same compatible query parameters for each incremental page sequence.
4. Persist the next token only after the final page succeeds.
5. Process deleted entries as tombstones.
6. On HTTP 410 for an invalid sync token, invalidate the cursor and perform a controlled full resync without deleting unrelated local history.
7. Make the resync idempotent and reconcile managed IDs before creating or deleting provider events.
8. Test pagination interruption, token invalidation, ACL changes, deleted events, duplicate retries and competing clients.

This is a target extension, not an existing capability.

## 8. Acceptance matrix

| Scenario | Current evidence | Remaining acceptance |
|---|---|---|
| Preview before write | Plan and UI confirmation flow | Live user journey |
| Managed event discovery | Extended properties and bounded range list | Real account and large result sets |
| Pagination | nextPageToken loop | Interrupted multi-page provider test |
| Conditional update/delete | ETag + managed identity; 412 fails closed | Live concurrent edit tests |
| Ambiguous insert | Deterministic ID reconciliation | Provider timeout-after-commit test |
| Partial failure/resume | Local failed store and backend operation ledger | Live crash/restart and cross-device recovery |
| Shared run contention | Backend lease/heartbeat | Competing real devices and expired lease |
| Incremental inbound sync | Not implemented; time-window relisting only | syncToken persistence and 410 full resync |
| Multi-timezone roster | Engine gateway currently hard-codes Asia/Bangkok | Per-organization/user timezone acceptance |
| Transaction fulfillment | Separate verified event and recipient fulfillment guards | Live two-account provider acceptance |

## 9. External protocol references

- [Google Calendar API: Synchronize resources efficiently](https://developers.google.com/workspace/calendar/api/guides/sync) — full/incremental sync tokens, pagination and HTTP 410 recovery.
- [Google Calendar API: Handle API errors](https://developers.google.com/workspace/calendar/api/guides/errors) — status-specific provider error handling.
- [Flutter app architecture guide](https://docs.flutter.dev/app-architecture/guide) — separation of UI/data layers, repositories/services and testability.

These references guide protocol design; they do not imply that the application has implemented every provider feature described by Google.

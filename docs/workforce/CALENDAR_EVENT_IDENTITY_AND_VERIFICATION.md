# Calendar provider event identity

The transaction Calendar mapping stores the provider reference and the stable
roster event identity separately:

- `transfer_key`: the transaction transfer leg.
- `provider`, `calendar_id`, `event_id`: the external provider reference.
- `sync_id`: the stable event identity emitted by the canonical schedule mapper.
- `etag`: the provider version observed by the client at sync time.

The `sync_id` column is nullable for backward compatibility. Legacy mappings
and older clients remain readable, but a missing sync identity is not proof
that the provider event exists or still represents the intended assignment.
Never infer it from the event ID, transfer key, title, or timestamps.

The sync completion API records a client-reported write result and is not itself
provider verification. The server-side verification endpoint
`POST /api/v1/shift-transactions/{id}/calendar-sync/verify` now:

- accepts a short-lived Google Calendar access token for the transaction creator;
- calls Google's OpenID Connect UserInfo endpoint with the access token
  and requires its stable `sub` to match the authenticated transaction creator;
- requires the `openid` scope for UserInfo; subsequent Calendar Events.get
  calls themselves enforce that the token is current and has sufficient Calendar
  read permission;
- loads the creator-owned, encrypted canonical Schedule and requires an
  explicitly configured personal or organization roster timezone;
- resolves each persisted transfer against exactly one canonical source
  assignment;
- independently calls Google Calendar Events.get for every stored event and
  checks the deterministic event ID, private `sceSyncId`, confirmed status,
  ETag, and exact start/end instants;
- stores verification metadata and an append-only timeline event, but never
  stores the Google access token.

A transfer can be fulfilled only after its Calendar mapping has a successful
server-side verification record. Legacy mappings without a stable `sync_id`
cannot pass this verification.

The Flutter workflow still needs to request a scoped access token and call this
endpoint after sync; until that client integration is merged and exercised
against a real Google test calendar, the verification workflow is not end-to-end
available. The server currently verifies the provider event against the
persisted source transfer; a later hardening step must independently derive the
recipient-side canonical `sync_id` from the effective projected Schedule
before this result can be treated as payable evidence.

Even after provider readback is integrated, Calendar sync and recipient
fulfillment are not by themselves a verified payable monthly statement. Do
not represent them as such until recipient-side assignment identity, post-shift
fulfillment, authoritative employment rules, and immutable statement
calculation are independently validated.

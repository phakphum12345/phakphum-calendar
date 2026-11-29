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

This change only persists correlation metadata. The sync completion API still
records a client-reported write result; it does not perform provider readback.
A future verified-fulfillment integration must independently fetch the event
from Google Calendar using an authorized account, compare its managed private
properties and exact time range against the persisted transfer and canonical
source assignment, and fail closed on missing credentials, deleted events,
mismatched identities, changed event content, or unavailable provider APIs.

Until that server-side provider verification exists, Calendar sync plus a
recipient's fulfillment confirmation must not be represented as independently
verified evidence for a payable monthly statement.

# Authoritative timezone configuration

## Two distinct settings

- **Personal timezone** (`users.timezone`) controls the signed-in user's own display preference. It is not a substitute for the timezone of a shared roster.
- **Organization roster timezone** (`organizations.roster_timezone`) defines the authoritative wall-clock timezone for interpreting roster dates and shift start/end values for that organization.

Both fields are nullable for backward compatibility. Existing accounts and organizations remain unconfigured after migration; the migration does not infer a timezone from server configuration, browser locale, IP address, or the current user's preference.

## API

Authenticated endpoints (Google account middleware):

| Method | Endpoint | Access |
|---|---|---|
| GET | `/api/v1/me/timezone` | Signed-in user |
| PUT | `/api/v1/me/timezone` | Signed-in user |
| GET | `/api/v1/organizations/{organizationId}/roster-timezone` | Active organization member |
| PUT | `/api/v1/organizations/{organizationId}/roster-timezone` | Organization owner or admin |

PUT requests require an IANA timezone identifier accepted by PHP's timezone database, for example `Asia/Bangkok` or `America/New_York`. Fixed-offset strings such as `UTC+07:00` are intentionally rejected.

GET responses expose both the nullable value and a `configured` boolean. A null value is an explicit not-configured state, not an implicit UTC setting.

## Shift Pay and schedule verification gate

A verified monthly statement or source-assignment matcher integration must read the organization's `roster_timezone`. If it is null, the operation must fail closed with a configuration-required response. It must not fall back to `users.timezone`, PHP's application timezone, device timezone, or a hard-coded regional default.

Changing the organization roster timezone changes how future roster wall-clock values are interpreted. Before using it to verify historical transfers, the statement workflow must preserve or require the timezone context applicable to the original schedule/transfer; this setting alone is not retroactive proof of historical timezone configuration.

This API establishes storage and access control only. It does not yet change schedule parsing, calendar synchronization, transfer fulfillment, or calculation snapshots.
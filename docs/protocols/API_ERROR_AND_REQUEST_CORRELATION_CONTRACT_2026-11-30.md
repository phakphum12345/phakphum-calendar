# API error and request-correlation contract

> ## Current source reconciliation — 2026-12-05
>
> - Reviewed against main baseline `5070763299338e268a5a27807f0e506654788564` (PR #316 merge).
> - Laravel API middleware validates `X-Request-ID` against `^[A-Za-z0-9._-]{8,128}# API error and request-correlation contract

> ## Current source reconciliation — 2026-12-05
>
> - Reviewed against main baseline `5070763299338e268a5a27807f0e506654788564` (PR #316 merge).
> - Laravel API middleware , creates a UUID when absent/invalid, stores it on the request, and returns it in the response header.
> - PR #282 is merged and persists the request ID on notification outbox intents and forwards it to the Web Push provider as `X-Request-ID`. This is a proven notification path, not proof that every queue, scheduler and provider adapter propagates it.
> - PR #306 is merged: Schedule, Calendar Coordination and Grid Import Journal clients use shared correlation/error-contract foundations. The merge alone does not establish complete route-wide acceptance.
> - PR #316 merged at `5070763299338e268a5a27807f0e506654788564` and implements shared UUID Request ID generation/validation and `ApiError` parsing for Organization Admin, Documentation, Shift Transaction and Web Push Flutter clients. Its exact head `a8e3d0676d19e31f117cf1990674a914ee199315` passed 29/29 applicable check runs; one retry helper was skipped because no retry was needed. Post-merge workflows were still running at the latest retrieval. This is client-level CI evidence, not route-wide or provider acceptance.
> - Shared client resolution order in PR #316: valid response `X-Request-ID` header, then valid response-body `request_id`, then the locally generated valid request ID. Syntax: `^[A-Za-z0-9._-]{8,128}# API error and request-correlation contract

> ## Current source reconciliation — 2026-12-05
>
> - Reviewed against main baseline `5070763299338e268a5a27807f0e506654788564` (PR #316 merge).
> - Laravel API middleware validates `X-Request-ID` against `^[A-Za-z0-9._-]{8,128}# API error and request-correlation contract

> ## Current source reconciliation — 2026-12-05
>
> - Reviewed against main baseline `5070763299338e268a5a27807f0e506654788564` (PR #316 merge).
> - Laravel API middleware , creates a UUID when absent/invalid, stores it on the request, and returns it in the response header.
> - PR #282 is merged and persists the request ID on notification outbox intents and forwards it to the Web Push provider as `X-Request-ID`. This is a proven notification path, not proof that every queue, scheduler and provider adapter propagates it.
> - PR #306 is merged: Schedule, Calendar Coordination and Grid Import Journal clients use shared correlation/error-contract foundations. The merge alone does not establish complete route-wide acceptance.
> - PR #316 merged at `5070763299338e268a5a27807f0e506654788564` and implements shared UUID Request ID generation/validation and `ApiError` parsing for Organization Admin, Documentation, Shift Transaction and Web Push Flutter clients. Its exact head `a8e3d0676d19e31f117cf1990674a914ee199315` passed 29/29 applicable check runs; one retry helper was skipped because no retry was needed. Post-merge workflows were still running at the latest retrieval. This is client-level CI evidence, not route-wide or provider acceptance.
> - Shared client resolution order in PR #316: valid response `X-Request-ID` header, then valid response-body `request_id`, then the locally generated valid request ID. ; UUID v4 is the default generator.
> - Shared `ApiError` parsing preserves stable code, safe message and map-shaped details. Documentation additionally preserves top-level `current_revision`; feature exceptions retain existing HTTP status and typed fields.
> - Remaining: inventory all Laravel routes and Flutter clients; verify normalized envelopes for framework validation/auth/authz/rate-limit/5xx; prove IDs through all jobs/scheduler/retry/dead-letter/provider paths; test redaction and same-ID header/body behavior; preserve `Retry-After`; run live provider/queue acceptance.
> - The sections below are the original protocol specification and historical source audit. Where observations conflict with this dated addendum, this addendum describes the newer reviewed state. No end-to-end acceptance is claimed by documentation or PR-branch tests alone.

---

- Status: source-reconciled transport contract; cross-feature standardization remains incomplete.
- Reviewed: 2026-12-01.
- Code baseline rechecked: `main` `a6accebc5af256e73cb653817569b1bd57e493ad`.
- Sources inspected: `backend/app/Http/Middleware/AttachRequestId.php`, `backend/bootstrap/app.php`, `backend/app/Http/Middleware/AuthenticateGoogleAccount.php`, `backend/app/Http/Requests/StoreClientErrorRequest.php`, `backend/app/Http/Controllers/Api/V1/ClientErrorController.php`, `lib/features/shift_exchange/infrastructure/shift_transaction_api_client.dart`, `lib/features/api/domain/api_contract.dart`, and related tests.
- Related: [integration protocol](INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md), [API security matrix](../domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md).

## 1. Request ID transport

### 1.1 Observed backend behavior

The Laravel API middleware stack prepends `AttachRequestId` to API requests. It:

1. Reads `X-Request-ID`.
2. Accepts only `^[A-Za-z0-9._-]{8,128}$`.
3. Generates a UUID when the incoming value is missing or invalid.
4. Stores the selected value as request attribute `request_id`.
5. Adds the selected value to the response `X-Request-ID` header.

This applies to the API middleware group, including API routes that do not require Google account authentication. It does not establish that every downstream log line, queued job, provider request or external service receives the same ID.

### 1.2 Observed Flutter transaction client

`ShiftTransactionApiClient`:

- generates a fresh 16-byte cryptographically random request ID per GET/POST, encoded as unpadded Base64URL (22 characters);
- sends it as `X-Request-ID`;
- reads the server `x-request-id` response header and falls back to its locally generated ID;
- attaches the resulting correlation ID to `ShiftTransactionApiException` for invalid JSON, non-map responses and HTTP error responses;
- requires HTTPS except for explicit loopback development origins.

The current test verifies that separate API calls receive distinct IDs and that a server response ID is surfaced on an API error.

This is concrete evidence for the transaction client, not proof that every Flutter API client or provider gateway uses the same implementation.

## 2. Client-error diagnostics endpoint

The route `POST /api/v1/diagnostics/client-errors` is outside the `google.account` route group and has a 30-per-minute throttle. Its request validator explicitly permits only structured error code/category/message/platform/version/time fields and prohibits `access_token`, `refresh_token`, `schedule` and `roster`.

The controller:
- extracts only the allowlisted fields;
- records message length but removes the message content before logging;
- logs the request ID with the structured metadata;
- returns HTTP 202 with `status: accepted`, `request_id` and the request ID response header.

Feature tests verify correlation response behavior, that client message content containing a bearer token/email is not written to logs, and that sensitive/unstructured fields are rejected.

The endpoint is intentionally unauthenticated in the current route file. Continue to treat it as an abuse surface: throttle, input bounds, allowlisting and log redaction must remain tested.

## 3. Current error response behavior

The repository does not yet demonstrate one fully adopted error envelope across every Laravel endpoint and Flutter client.

Observed differences include:
- Google authentication middleware emits a nested `error.code` and `error.message` shape for its own 401/409/503 responses.
- Laravel validation and framework-rendered exceptions can use framework JSON structures rather than the custom nested `error` object.
- The transaction API client looks for `error.message`; when absent, it emits a generic fallback message. It does not preserve a server error code or structured field details in `ShiftTransactionApiException`.
- `lib/features/api/domain/api_contract.dart` defines `ApiError`, `ApiResponse` and correlation metadata, but that type definition alone is not evidence that all feature clients use a shared transport/error adapter.
- `AttachRequestId` ensures a response header, but it does not rewrite every exception body to include `request_id`.

Therefore, the current system has useful correlation plumbing and some safe error handling, but not a proven cross-feature stable error contract.

## 4. Target normalized error contract

The following is the target contract to adopt additively after auditing all existing clients. It is not a claim that all endpoints currently emit it.

| Field | Requirement |
|---|---|
| `error.code` | Stable machine-readable code; never derive client logic from message text |
| `error.message` | Safe user-facing message; no stack trace, secret, raw provider payload or private tenant data |
| `error.details` | Optional field/domain diagnostics, allowlisted and bounded |
| `request_id` | Same value as response `X-Request-ID` |
| HTTP status | Remains authoritative for broad transport class |
| `Retry-After` | Preserve provider/server retry guidance where applicable |

Target status mapping:
- 400/422: malformed or invalid input; show field diagnostics, do not retry unchanged input.
- 401: missing/expired/invalid authentication; preserve the user's draft and request re-authentication.
- 403: authenticated but not authorized; stop without silently switching organization or widening scope.
- 404: missing resource; respect privacy and do not infer cross-tenant existence.
- 409/412: state/revision/ETag conflict; reload and reconcile, never blindly replay a stale write.
- 429: bounded backoff and respect `Retry-After`.
- 5xx/network: retry only when operation semantics make it safe.
- ambiguous provider outcome: reconcile by stable operation identity before retrying.

## 5. Idempotency is not request correlation

A request ID is a diagnostic reference. It is not an idempotency key, authentication credential, transaction version or authorization token.

Observed write idempotency is operation-specific:
- shift transaction creation scopes `Idempotency-Key` to the creator and binds it to a canonical request hash; same-key/same-request replays, different request conflicts;
- Shift Pay calculations and corrections have their own persisted key/hash semantics;
- Calendar sync uses operation identities and payload hashes;
- the generic Dart `IdempotencyService` performs repository read → operation → write, but this implementation alone does not prove an atomic cross-process claim or server-side durable idempotency.

Do not reuse one key across different operation types or assume that all these implementations have interchangeable retention/replay behavior.

## 6. Required end-to-end acceptance

- Test valid, missing, malformed, oversized and hostile `X-Request-ID` values.
- Verify the same ID appears in response header and safe error body for all API exception classes.
- Verify IDs are propagated through application logs, queued jobs and provider reconciliation where operationally required.
- Ensure IDs are not used as secrets, authorization or idempotency.
- Test every Flutter API client for fresh IDs, server ID precedence and preservation in typed exceptions.
- Normalize framework validation/authentication/authorization/conflict/rate-limit/server errors without breaking existing clients.
- Preserve safe field diagnostics and stable error codes.
- Test that secrets, tokens, roster content, personal data and raw provider responses are absent from logs and error bodies.
- Test duplicate-key replay, same-key/different-payload conflict, concurrent requests and ambiguous provider outcomes independently from request ID behavior.

Current status: **correlation implemented in backend API middleware and transaction client; normalized cross-feature error contract and full propagation acceptance remain partial.**

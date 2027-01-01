## Current source reconciliation — 2027-01-01

- Re-audited API source against `main@0247481ea4c3f8cee1c11d56b647ec4a962cbabe`. Documentation PR #518 merged as `211a602a51c3936cd3c1db85505c8b5c6af4b2dd`; canonical DISKPATH refresh advanced main to `37125db68aec046c2b7c86f0196012d57fa2516c`; PR #519 then merged as `7310e41458e2f1174a7ba0b4ea891add9cfd20ff`. These subsequent commits changed documentation/manifests only; no API source paths changed.
- Current `backend/routes/api.php` still declares three public routes outside `google.account`: `GET /api/v1/health`, `GET /api/v1/ready`, and `POST /api/v1/diagnostics/client-errors` (the diagnostics route has `throttle:30,1`). The remaining declared v1 application routes are grouped under `throttle:120,1` and `google.account`. Re-check this boundary whenever routes change.
- Current `backend/tests/Feature/ProtectedApiRouteAcceptanceTest.php` enumerates every declared v1 route outside the explicit public allowlist and asserts anonymous 401 responses with correlated `X-Request-ID`, `request_id`, and `unauthenticated`. This proves anonymous denial only; it does not prove authenticated route-by-route IDOR, tenant isolation, role matrix, revocation race, or nonce/replay behavior.
- Current feature-test evidence includes organization owner/member/outsider role cases and membership lifecycle in `OrganizationApiTest`; personal/organization Shift Pay profile version/CAS and owner/admin restrictions in `ShiftPayProfileApiTest`; monthly statement idempotency, immutable correction history, and membership-derived employee visibility in `ShiftPayMonthlyStatementApiTest`; and owner-scoped calendar-sync leases, encrypted operation payloads, idempotency and cross-owner history isolation in `CalendarSyncCoordinationApiTest`. These are targeted tests, not a complete authorization matrix for every controller and route.
- Current route inventory includes organization/department, schedules/import journals, calendar-sync coordination, Shift Pay profile/calculation/statements/work confirmations, notification delivery/preferences/subscriptions, roster analysis, configuration, and Documentation Library endpoints. Presence inside the authenticated middleware group must not be mistaken for resource-level authorization proof.
- Production acceptance remains open under #425: authenticated IDOR and nested-resource tenant matrix across all controllers; owner/admin/manager/incharge/staff capability decisions; membership revocation races and stale-token/session policy; nonce/replay and account recovery/linking; diagnostics abuse/privacy review; production database concurrency, migrations/rollback, HTTPS/secrets/readiness/monitoring and owner-controlled penetration/production evidence.
- This document is a source/test inventory, not a penetration-test report, production security certification, or proof of live deployment.

# API identity, authorization and tenant-isolation matrix

- Status: historical source-reconciled security contract snapshot; production/security acceptance remains partial.
- Source snapshot reviewed: 2026-11-30.
- Code baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Sources inspected: `backend/routes/api.php`, `AuthenticateGoogleAccount`, `GoogleCertificateIdentityTokenVerifier`, `OrganizationController`, `ScheduleController`, `ShiftTransactionService`, `ShiftTransactionCalendarEventVerifier`, `ShiftPayProfileController`, `ShiftPayCalculationController`, and related migrations.
- Live status authority: [remaining work index](../REMAINING_WORK_INDEX.md) and [requirement traceability](../governance/REQUIREMENT_TO_SOURCE_TEST_TRACEABILITY_2026-11-30.md). Re-audit current routes/middleware before treating source observations below as current.
- Related: [integration protocol](../protocols/INTEGRATION_PROTOCOLS_AND_STATE_MACHINES.md), [product operating modes](../product/PRODUCT_SCOPE_AND_USER_MODES.md), [domain lifecycle contract](DOMAIN_RULES_AND_LIFECYCLES.md), [shift transaction lifecycle matrix](SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md).

## Live source reconciliation addendum — 2026-12-20

- Current source baseline: `main@2a180fdcba957d58e95b34b90ed77d40387836c3`. The dated sections below remain a historical 2026-11-30 snapshot; this addendum records the current route/middleware audit only.
- Current route boundary: `GET /api/v1/health`, `GET /api/v1/ready` and `POST /api/v1/diagnostics/client-errors` are outside the `google.account` middleware group. The diagnostics endpoint has `throttle:30,1`; the remaining declared v1 application routes are inside `throttle:120,1` and `google.account`. Do not describe every v1 route as authenticated.
- `ProtectedApiRouteAcceptanceTest` enumerates declared v1 routes outside the explicit public allowlist and verifies anonymous requests receive a correlated 401 `unauthenticated` response. This is an anonymous-route regression guard, not a route-by-route authenticated IDOR/tenant/role test.
- `AuthenticateGoogleAccount` verifies the Google ID token through the certificate verifier, resolves the application account by stable Google `sub`, rejects duplicate-email linking collisions with 409, and does not silently merge accounts. No complete account-linking/recovery workflow was found in the audited routes.
- The inspected verifier checks RS256 signature, Google issuer, configured audience/authorized party and time claims; it does not implement an application nonce challenge/replay store. The bearer ID-token model must document its short lifetime, transport and revocation/session limitations. OIDC nonce and account-linking requirements remain open design/acceptance work, not implied by successful signature verification.
- Organization configuration access is checked against active membership and owner/admin role for writes; configuration updates use database locks around organization and membership rows. The full cross-controller role matrix, IDOR coverage, nested-resource tenant isolation and membership-revocation races have not yet been accepted end-to-end.
- Current CFG scope boundary: personal and organization roster catalogs are supported. Clinic, unit and department scopes are explicitly rejected by the Flutter service/backend repository and must remain blocked until #425 supplies route-level tenant/membership authorization and revocation-race evidence.
- Public-source references for framework behavior: [Laravel routing](https://laravel.com/docs/12.x/routing), [middleware](https://laravel.com/docs/12.x/middleware), and [authorization](https://laravel.com/docs/12.x/authorization). Existing Google OIDC references below remain primary sources for token validation and identity claims.
- Open acceptance in #425: route-by-route IDOR and tenant tests; owner/admin/manager/incharge/staff matrix; nonce/replay and account recovery/linking policy; safe diagnostics abuse controls; privacy/log redaction; production DB concurrency, migrations/rollback, HTTPS/secrets/readiness/monitoring and owner-controlled production evidence. A green CI run is not penetration-test or production-security certification.

## 1. Security boundary model

The current Laravel API uses Google ID-token authentication to establish an application account. It does not make Google identity equivalent to organization membership, role, employee identity, schedule ownership or permission to perform an operation.

Authorization is enforced separately by resource owner checks, active organization membership, role checks, transaction participant checks and operation-specific guards. A client-supplied user ID, employee ID, organization ID, role or schedule ID is input to validate; it is never authority by itself.

This document records observed source behavior. It is not a penetration-test report or a production deployment attestation.

## 2. Route authentication and throttling

At the inspected route baseline:

| Route group | Authentication | Throttle | Notes |
|---|---|---:|---|
| `GET /api/v1/health` | No `google.account` middleware | Not declared in this route file | Liveness endpoint |
| `GET /api/v1/ready` | No `google.account` middleware | Not declared in this route file | Readiness endpoint |
| `POST /api/v1/diagnostics/client-errors` | No `google.account` middleware | 30/minute | Public diagnostics ingestion; payload handling and abuse controls require separate review |
| Remaining declared v1 API routes | `google.account` | 120/minute | Custom Google ID-token middleware wraps the route group |

The route file does not apply the same authentication middleware to the health/readiness and client-error endpoints as it applies to the application API. Do not describe every v1 route as authenticated. Re-audit this table whenever routes move between groups.

## 3. Google ID-token verification and account resolution
External Google identity guidance:
- [Google OpenID Connect](https://developers.google.com/identity/openid-connect/openid-connect) requires signature, issuer, audience and expiry validation before relying on an ID token.
- [Authenticate with a backend server](https://developers.google.com/identity/sign-in/web/backend-auth) recommends using a verified ID token, HTTPS and the stable `sub` value as the account key; it cautions that `email_verified` alone is not authoritative for every non-Gmail, non-Workspace account.
- [OpenID Connect API reference](https://developers.google.com/identity/openid-connect/reference) documents `sub` as unique and never reused and describes the `nonce` claim for replay protection.

The current backend correctly resolves accounts by Google `sub` and performs local signature/issuer/audience/expiry checks. However, it marks the app email as verified for any token with `email_verified=true`, while the verifier does not require a hosted-domain claim or an independent email challenge for non-Gmail/non-Workspace identities. Because some transaction recipient flows rely on the application's `email_verified_at`, the product must decide whether to accept this class of Google identity for recipient eligibility or require an additional verification/linking step. Do not assume every Google-verified third-party email remains under Google's current authority.


### 3.1 Observed token checks

`GoogleCertificateIdentityTokenVerifier` currently:

- requires a three-part JWT with `RS256` and a key ID;
- retrieves Google signing certificates and caches them for 50 minutes; an unknown key causes a cache refresh and a second lookup;
- verifies the JWT signature with OpenSSL;
- accepts the Google issuer values `accounts.google.com` and `https://accounts.google.com`;
- requires configured allowed client IDs and validates every audience value against that allowlist;
- validates `azp` when present and requires it for multiple audiences;
- checks expiry, issued-at time (with a 60-second future allowance), and not-before time when present;
- requires a non-empty subject, valid email and `email_verified` truthy claim.

If certificate retrieval or another unexpected verification dependency fails, the middleware returns a temporary provider-unavailable response rather than treating the identity as authenticated.

### 3.2 Observed account behavior

`AuthenticateGoogleAccount`:

- accepts a bearer token and delegates verification to the verifier;
- resolves an existing account by stable Google `sub`;
- creates a new user when no subject exists and the verified email is not already attached to another account;
- generates a random password hash for that Google-created user and marks the verified email timestamp;
- rejects an email collision with `account_link_required` or `account_email_conflict` rather than silently merging accounts;
- refreshes the verified email/name on the account found by Google subject;
- sets the authenticated user and a request-local Google identity attribute for downstream code.

The inspected middleware does not itself provide an account-linking workflow. Email equality must not be treated as proof that two sign-in identities should be merged.

### 3.3 Explicitly unproven OAuth capabilities

The inspected verifier/middleware does not by itself prove:
- a complete account-linking or account-recovery journey;
- production configuration of all Web/Android/iOS OAuth client IDs and redirect origins;
- nonce validation, token revocation/session termination, or a complete account-switching/re-authentication UX;
- live behavior for revoked consent, disabled accounts, provider outage, key rotation or all device/browser combinations.

These require separate implementation and acceptance evidence. Basic Google ID-token authentication is not proof that Calendar data scopes have been granted. Google also recommends Cross Account Protection for security-event notifications; no such integration was found in the inspected tree.

## 4. Organization membership and role boundaries

### 4.1 Observed membership model

Organization access is scoped by `organization_id`, `user_id` and active membership status. Organization creation inserts the creator as an active `owner`. Organization listing returns only the authenticated user's active memberships. Membership changes are written to an organization membership audit-event table.

Observed membership role values include `owner`, `admin`, `manager`, `incharge` and `staff` in the organization-management paths. However, the shared manager guard inspected in `OrganizationController` and several domain services authorizes only `owner` and `admin`. The label `manager` must not be assumed to grant the same backend capabilities without a specific service guard.

### 4.2 Authorization matrix

| Capability | Observed authorization |
|---|---|
| List organizations | Authenticated user's active memberships |
| Read organization members | Active member required; response includes active memberships |
| Read membership audit | Active owner/admin required |
| Add/remove member or change member role | Owner/admin guard; owner membership is protected from role change/removal |
| Approve/reject join requests and update organization policies | Owner/admin manager guard in organization-management service paths |
| Read organization shift-pay rules | Active membership |
| Update organization shift-pay rules | Active owner/admin |
| Use organization Shift Pay mode/calculation | Active membership in the configured organization |
| Personal schedule persistence | Authenticated user is the schedule owner; records are queried by `owner_user_id` and schedule ID |
| Organization transaction | Both participants must be active members; employee IDs must match membership identities |
| Organization transaction approval | Active owner/admin |
| Personal transaction read | One of the two transaction participants |
| Organization transaction read | Active organization member |
| Google transaction event verification | Transaction creator/sync initiator; active membership also required for organization scope |

The detailed transaction action and fulfillment guards are in the [transaction lifecycle matrix](SHIFT_TRANSACTION_LIFECYCLE_MATRIX_2026-11-30.md).

### 4.3 Ownership is not transferred by linking

The canonical Schedule controller scopes schedule records to the authenticated `owner_user_id` and schedule ID. The existence of an organization schedule link or an active organization membership does not by itself transfer ownership of the source schedule. Schedule writes use an expected revision and owner-scoped lookup. Do not expose another user's schedule merely because a user belongs to the same organization.

## 5. Shift Pay and tenant scoping

Observed controller boundaries include:

- Personal Shift Pay profile reads/writes are scoped by authenticated user ID.
- An organization or hybrid profile requires an organization ID and active membership.
- Organization rule reads require active membership; organization rule updates require owner/admin.
- Organization-backed calculations require active membership.
- Assignment-bound calculations additionally require an organization-scoped approved work confirmation and matching linked schedule identity/fingerprint.
- Calculation snapshots and correction records are queried against the authenticated user; correction endpoints verify both snapshots belong to that user and preserve matching organization/date/assignment context.

These are controller/service checks, not a claim that every Shift Pay endpoint has identical access semantics. Audit statement read/export routes independently before broadening access.

## 6. Data protection and sensitive evidence

Observed schedule persistence encrypts the canonical schedule payload using Laravel Crypt with an `enc:v1:` prefix. The read path retains backward compatibility for older unprefixed payloads. Schedule lookup and conditional writes remain owner-scoped and require the caller's expected revision.

The Calendar event verifier documents that the short-lived Google access token is never stored or returned in transaction output/audit data. It validates the token against Google token-info and checks subject, configured audience, scope and expiry before reading event records.

The inspected evidence does not establish:
- encryption of every personal/organization data column or every backup/export;
- key rotation and recovery policy for encrypted schedules;
- complete redaction coverage in application, queue, proxy and observability logs;
- retention/deletion behavior across all event, notification, audit, statement and backup records.

These must be tracked as security work rather than inferred from schedule-payload encryption.

## 7. Required security invariants

1. Verify identity tokens cryptographically and validate issuer, audience, time bounds and verified account claims.
2. Resolve the requester from the authenticated principal, not request JSON.
3. Resolve recipients to registered, verified identities; do not merge accounts by email.
4. Re-check active organization membership at each organization-scoped operation.
5. Re-check the required role at each privileged operation; do not trust a client-side role flag.
6. Scope reads and writes by owner, participant or organization membership as appropriate.
7. Bind schedule writes to an observed expected revision and preserve conflict evidence.
8. Keep Calendar access-token authorization separate from sign-in identity.
9. Never treat Calendar event presence as actual-work proof; require the independent verification and fulfillment guards.
10. Avoid exposing credentials, raw provider tokens, or unrelated tenant data in API responses, errors and logs.

## 8. Security acceptance gaps

The following are not established by the source inspection above and require explicit tests/review:

- A route-by-route middleware inventory test to prevent accidental public routes.
- IDOR tests for every schedule, import journal, sync run, organization, member, transaction, work confirmation, pay snapshot and statement identifier.
- Cross-tenant tests for list filters, pagination, joins, nested resources and error responses.
- Full role matrix tests for `owner`, `admin`, `manager`, `incharge` and `staff`, especially where the shared manager guard only permits owner/admin.
- Account linking/recovery and duplicate-email migration UX; no automatic account merge.
- Policy for non-Gmail/non-Workspace Google accounts where `email_verified=true` may not prove current third-party email ownership; transaction recipient eligibility must be reviewed.
- OIDC nonce/replay policy and Google Cross Account Protection integration.
- Google OAuth platform/client configuration and live consent/revocation/device acceptance.
- Token replay/session policy, nonce policy, rate-limit behavior and provider key-rotation/outage drills.
- Backup/export encryption, key lifecycle, retention and restore authorization.
- Security review of public client-error ingestion and safe logging/redaction.
- Concurrency tests for membership revocation while a long-running transaction, sync or work-confirmation operation is in progress.

Until these are completed, the security posture is **source-backed foundations / acceptance partial**. A successful CI run is not a penetration test and is not production security certification.

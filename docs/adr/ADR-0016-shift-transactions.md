# ADR-0016: Shift transaction lifecycle and approval boundaries

- Status: Accepted; Flutter and Laravel implementation foundations merged; production acceptance ongoing
- Date: 2026-11-09

## Context

The Shift Exchange feature requires a shared, auditable lifecycle for giving up,
receiving, and exchanging shifts. Personal agreements must not be routed through
organization approval, while organization approval must be enforced by an
authorization boundary rather than a UI visibility flag.

The original device-global swap-request store was not sufficient for shared
multi-account transactions. The implementation has since moved beyond the
original domain-only proposal:

- Flutter domain, application, API-client, composer, history and Calendar
  projection components are present.
- Laravel exposes authenticated transaction endpoints through
  `ShiftTransactionController` and `ShiftTransactionService`.
- Transaction creation is idempotent and persisted atomically.
- Lifecycle mutations use row locking and version compare-and-swap.
- Transaction events are recorded in an append-only timeline.
- Calendar event mappings and independent event verification are represented
  separately from fulfillment.
- Fulfillment is confirmed by the receiving employee only after approval,
  verified Calendar synchronization and the scheduled shift end.

These are implementation foundations, not proof of live Google-account
acceptance, production deployment, or completion of every lifecycle edge case.

## Decision

Represent give-up, exchange, and exchange-and-return as distinct transaction
types with explicit shift-transfer legs and stable employee/account identities.

Keep these stages separate:

1. participant confirmation;
2. organization approval, only when the organization policy requires it;
3. preview and explicit user confirmation before Calendar synchronization;
4. verified Calendar synchronization;
5. actual fulfillment of every shift obligation.

Personal transactions cannot require organization approval. Organization
transactions carry an organization ID and are eligible for an approval decision
only after all participants confirm. Approval must be authorized against the
organization membership boundary.

Exchange-and-return contains one primary and one return transfer. The
transaction cannot become completed until both transfer obligations are marked
fulfilled. Calendar synchronization success alone is not fulfillment.

Repository and API implementations must provide idempotent creation and atomic
compare-and-swap updates using the transaction version. Every transition must
append an auditable event and preserve prior history. A stale version must fail
with a conflict rather than overwrite newer state.

## Implementation evidence

- Flutter domain: `lib/features/shift_exchange/domain/shift_transaction.dart`
  and `shift_transaction_types.dart`.
- Flutter application and Calendar projection:
  `lib/features/shift_exchange/application/shift_transaction_service.dart`,
  `shift_transaction_calendar_sync_mapper.dart`, and
  `shift_transaction_schedule_projector.dart`.
- Authenticated Flutter API:
  `lib/features/shift_exchange/infrastructure/shift_transaction_api_client.dart`.
- Laravel API boundary:
  `backend/app/Http/Controllers/Api/V1/ShiftTransactionController.php`.
- Laravel lifecycle, persistence, locking, fulfillment and timeline:
  `backend/app/Services/ShiftTransactions/ShiftTransactionService.php`.
- Independent Calendar event verification:
  `backend/app/Services/ShiftTransactions/ShiftTransactionCalendarEventVerifier.php`.
- Persistence schema:
  `backend/database/migrations/2026_11_16_000001_create_shift_transactions.php`
  and the subsequent sync-reconciliation/event-mapping migrations.
- Regression coverage:
  `backend/tests/Feature/ShiftTransactionApiTest.php`,
  `test/features/shift_transaction_api_client_test.dart`,
  `test/shift_transaction_service_test.dart`, and
  `integration_test/shift_transaction_calendar_e2e_test.dart`.

## Consequences

- Existing legacy `ShiftExchangeRequest` and `SwapRequest` records remain
  readable and are not silently discarded by the shared transaction model.
- Personal transactions do not require organization approval.
- Organization approval is checked against server-side membership and role
  authorization.
- Calendar event creation, Calendar verification, and recipient fulfillment
  remain distinct states. No sync success is treated as proof of fulfillment.
- Exchange-and-return cannot complete while any transfer leg remains
  unfulfilled.
- Replays and stale versions must be idempotent or fail with a conflict; they
  must not create duplicate fulfillment or erase audit history.

## Remaining acceptance

- Complete the transition and concurrency matrix, including exchange-back,
  multi-leg retries, cancellation races, and stale event ETags.
- Verify giver and receiver flows with separate real test accounts.
- Verify recipient-side fulfillment and notification delivery against live
  Calendar events, including deleted events and ambiguous provider outcomes.
- Prove given, received, canceled and user overrides survive Calendar resync.
- Complete tenant-isolation, IDOR, membership-revocation and production-database
  concurrency acceptance.
- Keep deployment and production readiness unverified until owner-controlled
  backend configuration and live acceptance are complete.

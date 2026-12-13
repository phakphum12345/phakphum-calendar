# Notification Outbox

## Current implementation

The repository contains a durable, user-scoped notification outbox connected transactionally to shift transaction events and a self-hosted Web Push delivery pipeline.

Implemented components:

- `NotificationOutboxService` persists idempotent intents in the same database transaction as business state changes. Reusing a key with different content returns a conflict.
- `WebPushPayloadEncryptor` implements the RFC 8291 `aes128gcm` payload encryption flow.
- `VapidTokenGenerator` creates ES256 VAPID authorization tokens from a deployment-owned P-256 key pair.
- `WebPushSender` validates HTTPS push endpoints, disables redirects, classifies provider responses, and stores safe error codes rather than arbitrary provider bodies.
- `NotificationOutboxWorker` claims due rows with leases and claim-token fencing, recovers stale claims, retries transient failures with bounded exponential backoff, and dead-letters permanent or exhausted work.
- `notification_deliveries` tracks each outbox item per browser subscription so successful devices are not resent when another device needs retry.
- Expired subscriptions are marked inactive; explicit unsubscribe removes only the current user's subscription.
- `php artisan notifications:deliver --limit=50` runs a bounded worker batch. Laravel scheduler invokes it every minute with overlap protection.
- The Flutter notification center exposes a per-device Web Push opt-in/out control.

## Event mapping

- New shift transaction: notify the resolved recipient.
- Confirm/reject: notify the other participant.
- Organization approve/reject: notify the transaction participants.
- Cancel: notify the other participant.
- Calendar sync complete/fail: notify the other participant.
- Fulfillment: notify the other participant.
- Calendar sync start is an internal provider step and is not notified.

Payloads contain a minimal transaction reference, status/version, display title/body, stable notification tag and same-origin application URL. They do not include push endpoints, auth secrets, provider event IDs or ETags.

## Operational configuration

- `WEB_PUSH_VAPID_PUBLIC_KEY`: public base64url P-256 point; passed to the Web build as a Dart define.
- `WEB_PUSH_VAPID_PRIVATE_KEY`: backend-only base64url P-256 private scalar.
- `WEB_PUSH_VAPID_SUBJECT`: valid `mailto:` or HTTPS contact URI.
- `WEB_PUSH_MAX_ATTEMPTS`: bounded attempts (default 8).
- Laravel `APP_KEY` must be configured and backed up because subscription endpoints and authentication secrets are encrypted at rest.
- Production must run Laravel's scheduler (`schedule:work` or the hosting platform's cron/scheduler).

Generate a key pair with `php artisan notifications:vapid-keys`. Never commit the private key or put it in Flutter assets, JavaScript, or Dart defines.

## Remaining acceptance work

- Deploy a backend with real VAPID secrets and an active scheduler.
- Register a real browser subscription and verify delivery while the app tab is closed, click navigation, permission denial, expired endpoints, browser restart, provider throttling and multi-worker contention.
- Implemented authenticated owner-scoped `GET /api/v1/notifications/deliveries` with pagination and aggregate per-device outcomes; Flutter notification center now displays status, attempts and safe error codes without exposing subscription endpoints/keys or raw payload URLs. A provider-accepted status is not proof of OS display.
- Per-category preferences are stored per user and checked by the worker before transport. Disabled events end in the explicit `suppressed` state with a safe `user_preference_disabled` code.
- Connect scheduled assignment reminders and user reminder preferences; current outbox events are primarily shift-transaction lifecycle notifications.
- Verify background behavior on supported browsers/OS combinations. Native Android/iOS/macOS/Windows/Linux local background notification delivery is not established.
- No production notification delivery has been verified or claimed.

## Safety

- Enqueueing makes no external network calls.
- Enqueueing and transaction state changes share one database transaction.
- Subscriptions are account-scoped and endpoints/secrets are encrypted.
- No notification payload contains Google access/refresh tokens or roster contents.
# Web Push Notifications

## Current implementation

The browser subscription bridge, service worker, authenticated subscription API, transactional shift-notification outbox, VAPID sender, RFC 8291 encryption, durable worker, and scheduled worker invocation are implemented.

- `web/push_notifications.js` requests browser permission, registers `web/push-scope/service-worker.js` in its own scope, and creates/removes Push API subscriptions.
- `WebPushSubscriptionClient` registers the subscription through the authenticated API for the currently signed-in Google account.
- `WebPushSubscriptionController` validates supported HTTPS push-service hosts and P-256 subscription keys, encrypts endpoint/authentication values at rest, and restricts unsubscribe to the current user.
- `NotificationOutboxService` creates idempotent user-scoped intents in the same transaction as shift transaction events.
- `WebPushPayloadEncryptor` uses P-256 ECDH, HKDF-SHA256 and AES-128-GCM (`aes128gcm`).
- `VapidTokenGenerator` signs ES256 VAPID JWTs using a backend-owned private key.
- `WebPushSender` disables redirects, classifies success, expired, throttled, transient and permanent provider outcomes, and stores safe error codes.
- `NotificationOutboxWorker` claims with leases and per-row claim tokens, reclaims stale work, retries with bounded backoff, and dead-letters permanent/exhausted work. Per-subscription delivery rows prevent successful devices from being resent.
- `php artisan notifications:deliver --limit=50` is scheduled every minute with overlap protection.
- The in-app notification center provides a per-device opt-in/out control and permission/configuration status.
- An authenticated, owner-scoped notification delivery-history endpoint and Flutter history card expose status, attempts and aggregate per-device outcomes without returning push endpoints, subscription keys or raw payload URLs. A provider-accepted `sent` status is not represented as proof that a device displayed the notification.
- Per-category preferences are owner-scoped and enforced by the outbox worker before any push transport call. Disabling a category records a terminal `suppressed` outbox outcome rather than sending or misreporting it as a provider failure.

## Required configuration

- `WEB_PUSH_VAPID_PUBLIC_KEY`: base64url uncompressed P-256 public point, passed to the Flutter Web build using `--dart-define`.
- `WEB_PUSH_VAPID_PRIVATE_KEY`: base64url 32-byte private scalar, stored only in backend deployment secrets.
- `WEB_PUSH_VAPID_SUBJECT`: valid `mailto:` or HTTPS contact URI.
- `WEB_PUSH_MAX_ATTEMPTS`: bounded attempts (default 8).
- Laravel `APP_KEY`: required to encrypt stored browser subscription endpoints and authentication secrets.
- Run `php artisan schedule:work` or configure the hosting platform's scheduler to invoke Laravel schedule every minute.

Generate a key pair with `php artisan notifications:vapid-keys`. The private key must never be committed or sent to the Flutter client.

## Remaining acceptance gates

- Production VAPID keys and scheduler are not verified as deployed configuration.
- No real browser/device delivery has been proven on the deployed backend. Unit/feature tests do not prove provider acceptance or delivery while the app is closed.
- Verify click navigation, denied permission, expired endpoint cleanup, browser restart, provider throttling and multi-worker contention in a controlled live environment.
- Real provider delivery and device display remain distinct: history reports provider acceptance and per-device worker outcomes, not proof that the operating system displayed a notification.
- Scheduled roster reminders are not yet implemented; no reminder category is exposed until the scheduler and time-zone-aware idempotency path exist.
- Scheduled assignment reminders and user reminder preferences are not yet connected to the outbox.
- Native local/background notifications on Android, iOS, macOS, Windows and Linux are not implemented/verified; Web Push support must not be generalized to those targets.

## Status

The implementation foundation is present, but production delivery remains **NOT VERIFIED** until deployment secrets, scheduler execution and real browser/device acceptance succeed. Do not report production notifications as sent based only on unit tests or a successful build.
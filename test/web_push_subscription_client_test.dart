import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/api/application/api_request_context.dart';
import 'package:phakphum_calendar/services/web_push_browser_bridge.dart';
import 'package:phakphum_calendar/services/web_push_subscription_client.dart';

class FakeWebPushBrowserBridge implements WebPushBrowserBridge {
  FakeWebPushBrowserBridge({
    this.subscription = const {
      'endpoint': 'https://fcm.googleapis.com/fcm/send/test-token',
      'keys': {'p256dh': 'public-key', 'auth': 'auth-key'},
      'contentEncoding': 'aes128gcm',
    },
    this.supported = true,
    this.currentPermission = 'default',
  });

  final Map<String, dynamic>? subscription;
  final bool supported;
  final String currentPermission;
  int subscribeCalls = 0;
  int unsubscribeCalls = 0;

  @override
  bool get isSupported => supported;

  @override
  String get permission => currentPermission;

  @override
  Future<Map<String, dynamic>?> currentSubscription() async => subscription;

  @override
  Future<Map<String, dynamic>?> subscribe(String publicKey) async {
    subscribeCalls++;
    return subscription;
  }

  @override
  Future<Map<String, dynamic>?> unsubscribe() async {
    unsubscribeCalls++;
    return subscription;
  }
}

void main() {
  group('WebPushSubscriptionClient', () {
    test('registers the browser subscription with the authenticated API', () async {
      final bridge = FakeWebPushBrowserBridge();
      var requestCount = 0;
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: bridge,
        httpClient: MockClient((request) async {
          requestCount++;
          expect(request.method, 'POST');
          expect(
            request.url.toString(),
            'https://api.example.test/api/v1/push-subscriptions',
          );
          expect(request.headers['authorization'], 'Bearer google-id-token');
          expect(
            ApiRequestContext.isValid(request.headers['x-request-id']),
            isTrue,
          );
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['endpoint'], contains('fcm.googleapis.com'));
          expect(body['keys']['p256dh'], 'public-key');
          return http.Response('{"status":"subscribed"}', 201);
        }),
      );

      expect(client.isConfigured, isTrue);
      await client.subscribe();

      expect(requestCount, 1);
      expect(bridge.subscribeCalls, 1);
    });

    test('loads and updates per-category notification preferences', () async {
      var putCalled = false;
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/v1/notifications/preferences');
          expect(request.headers['authorization'], 'Bearer google-id-token');
          expect(
            ApiRequestContext.isValid(request.headers['x-request-id']),
            isTrue,
          );
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'category': 'shift_transactions',
                    'label': 'Shift transaction updates',
                    'description': 'Transfer updates.',
                    'enabled': true,
                    'default_enabled': true,
                  },
                  {
                    'category': 'calendar_sync',
                    'label': 'Calendar sync updates',
                    'description': 'Calendar updates.',
                    'enabled': true,
                    'default_enabled': true,
                  },
                  {
                    'category': 'system_updates',
                    'label': 'System updates',
                    'description': 'Service announcements.',
                    'enabled': false,
                    'default_enabled': false,
                  },
                ],
              }),
              200,
            );
          }
          expect(request.method, 'PUT');
          expect(request.headers['content-type'], 'application/json');
          expect(
            jsonDecode(request.body),
            {'preferences': {'shift_transactions': false}},
          );
          putCalled = true;
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'category': 'shift_transactions',
                  'label': 'Shift transaction updates',
                  'description': 'Transfer updates.',
                  'enabled': false,
                  'default_enabled': true,
                },
                {
                  'category': 'calendar_sync',
                  'label': 'Calendar sync updates',
                  'description': 'Calendar updates.',
                  'enabled': true,
                  'default_enabled': true,
                },
                {
                  'category': 'system_updates',
                  'label': 'System updates',
                  'description': 'Service announcements.',
                  'enabled': false,
                  'default_enabled': false,
                },
              ],
            }),
            200,
          );
        }),
      );

      final defaults = await client.fetchNotificationPreferences();
      expect(defaults, hasLength(3));
      expect(defaults.first.enabled, isTrue);

      final updated = await client.updateNotificationPreferences(
        {'shift_transactions': false},
      );
      expect(putCalled, isTrue);
      expect(updated.first.enabled, isFalse);
      client.close();
    });

    test('loads owner-scoped notification delivery history with correlation', () async {
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        httpClient: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/v1/notifications/deliveries');
          expect(request.url.queryParameters['page'], '1');
          expect(request.url.queryParameters['limit'], '20');
          expect(request.headers['authorization'], 'Bearer google-id-token');
          expect(
            ApiRequestContext.isValid(request.headers['x-request-id']),
            isTrue,
          );
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 7,
                  'type': 'shift.transaction.approved',
                  'title': 'Shift approved',
                  'body': 'Your shift transfer was approved.',
                  'status': 'sent',
                  'attempts': 1,
                  'created_at': '2026-12-07T14:00:00Z',
                  'sent_at': '2026-12-07T14:01:00Z',
                  'last_error_code': null,
                  'delivery_summary': {
                    'total': 2,
                    'sent': 2,
                    'pending': 0,
                    'processing': 0,
                    'failed': 0,
                    'expired': 0,
                    'other': 0,
                  },
                },
              ],
              'meta': {
                'current_page': 1,
                'has_more': true,
                'per_page': 20,
                'total': 21,
              },
            }),
            200,
          );
        }),
      );

      final page = await client.fetchDeliveryHistory();

      expect(page.items, hasLength(1));
      expect(page.items.single.title, 'Shift approved');
      expect(page.items.single.status, 'sent');
      expect(page.items.single.deliverySummary['sent'], 2);
      expect(page.hasMore, isTrue);
      expect(page.total, 21);
      client.close();
    });

    test('rejects invalid notification history page sizes before network access', () async {
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        httpClient: MockClient((request) async => http.Response('{}', 200)),
      );

      await expectLater(
        client.fetchDeliveryHistory(limit: 100),
        throwsArgumentError,
      );
      client.close();
    });

    test('unsubscribes the browser subscription from the authenticated API', () async {
      final bridge = FakeWebPushBrowserBridge();
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test/',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: bridge,
        httpClient: MockClient((request) async {
          expect(request.method, 'DELETE');
          expect(request.headers['authorization'], 'Bearer google-id-token');
          expect(
            ApiRequestContext.isValid(request.headers['x-request-id']),
            isTrue,
          );
          expect(
            jsonDecode(request.body)['endpoint'],
            'https://fcm.googleapis.com/fcm/send/test-token',
          );
          return http.Response('{"status":"unsubscribed"}', 200);
        }),
      );

      expect(await client.unsubscribe(), isTrue);
      expect(bridge.unsubscribeCalls, 1);
    });

    test('keeps the browser subscription when server unsubscribe fails', () async {
      final bridge = FakeWebPushBrowserBridge();
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: bridge,
        httpClient: MockClient((request) async => http.Response('', 503)),
      );

      await expectLater(client.unsubscribe(), throwsA(isA<WebPushApiException>()));
      expect(bridge.unsubscribeCalls, 0);
    });

    test('rejects non-loopback HTTP API origins', () {
      expect(
        () => WebPushSubscriptionClient(
          baseUrl: 'http://api.example.test',
          idTokenProvider: () async => 'google-id-token',
        ),
        throwsArgumentError,
      );
    });

    test('allows HTTP only for explicit loopback development origins', () {
      for (final baseUrl in [
        'http://localhost',
        'http://127.0.0.1',
        'http://[::1]',
      ]) {
        final client = WebPushSubscriptionClient(
          baseUrl: baseUrl,
          idTokenProvider: () async => 'google-id-token',
        );
        expect(client.isApiConfigured, isTrue);
        client.close();
      }
    });

    test('preserves structured API error and request correlation', () async {
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: FakeWebPushBrowserBridge(),
        httpClient: MockClient((request) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'revision_conflict',
              'message': 'The subscription has changed.',
              'details': {'expected_revision': 3, 'actual_revision': 4},
            },
          }),
          409,
          headers: {'x-request-id': 'push-request-123'},
        )),
      );

      await expectLater(
        client.subscribe(),
        throwsA(isA<WebPushApiException>()
            .having((error) => error.statusCode, 'statusCode', 409)
            .having((error) => error.code, 'code', 'revision_conflict')
            .having((error) => error.message, 'message', 'The subscription has changed.')
            .having((error) => error.requestId, 'requestId', 'push-request-123')
            .having(
              (error) => error.details,
              'details',
              {'expected_revision': 3, 'actual_revision': 4},
            )),
      );
      client.close();
    });

    test('uses a valid response-body request ID when the response header is invalid', () async {
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: FakeWebPushBrowserBridge(),
        httpClient: MockClient((request) async => http.Response(
          jsonEncode({
            'request_id': 'web-push-body-request-123',
            'error': {
              'code': 'push_subscription_conflict',
              'message': 'The subscription changed.',
            },
          }),
          409,
          headers: {'x-request-id': 'invalid request id'},
        )),
      );

      await expectLater(
        client.subscribe(),
        throwsA(isA<WebPushApiException>().having(
          (error) => error.requestId,
          'requestId',
          'web-push-body-request-123',
        )),
      );
      client.close();
    });
    test('reports whether a browser subscription is already registered', () async {
      final active = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: FakeWebPushBrowserBridge(),
      );
      final inactive = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: FakeWebPushBrowserBridge(subscription: null),
      );

      expect(await active.isSubscribed, isTrue);
      expect(await inactive.isSubscribed, isFalse);
    });

    test('does not call the API when no browser subscription exists', () async {
      final bridge = FakeWebPushBrowserBridge(subscription: null);
      var requestCount = 0;
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: bridge,
        httpClient: MockClient((request) async {
          requestCount++;
          return http.Response('', 500);
        }),
      );

      expect(await client.unsubscribe(), isFalse);
      expect(requestCount, 0);
    });

    test('rejects subscription when VAPID public key is not configured', () async {
      final bridge = FakeWebPushBrowserBridge();
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        browserBridge: bridge,
      );

      expect(client.isConfigured, isFalse);
      await expectLater(client.subscribe(), throwsStateError);
      expect(bridge.subscribeCalls, 0);
    });

    test('rejects subscription when browser push is unsupported', () async {
      final bridge = FakeWebPushBrowserBridge(supported: false);
      final client = WebPushSubscriptionClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        vapidPublicKey: 'public-vapid-key',
        browserBridge: bridge,
      );

      expect(client.isSupported, isFalse);
      await expectLater(client.subscribe(), throwsStateError);
    });
  });
}

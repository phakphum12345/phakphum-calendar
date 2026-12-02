import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'web_push_browser_bridge.dart'
    if (dart.library.js_interop) 'web_push_browser_bridge_web.dart';

class WebPushApiException implements Exception {
  const WebPushApiException(
    this.statusCode,
    this.message, {
    this.code = 'request_failed',
    this.details = const <String, Object?>{},
    this.requestId,
  });

  final int statusCode;
  final String message;
  final String code;
  final Map<String, Object?> details;
  final String? requestId;

  @override
  String toString() => 'WebPushApiException($statusCode, $code): $message';
}

/// Coordinates browser Push API subscriptions with the authenticated API.
///
/// The browser subscription is persisted server-side; the VAPID private key
/// must remain on the backend and is never included in this client.
class WebPushSubscriptionClient {
  WebPushSubscriptionClient({
    required String baseUrl,
    required this.idTokenProvider,
    String vapidPublicKey = const String.fromEnvironment(
      'WEB_PUSH_VAPID_PUBLIC_KEY',
    ),
    http.Client? httpClient,
    WebPushBrowserBridge? browserBridge,
  }) : _baseUri = _normalizeBaseUri(baseUrl),
       vapidPublicKey = vapidPublicKey.trim(),
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _browser = browserBridge ?? createWebPushBrowserBridge();

  final Uri? _baseUri;
  final Future<String?> Function() idTokenProvider;
  final String vapidPublicKey;
  final http.Client _http;
  final bool _ownsHttpClient;
  final WebPushBrowserBridge _browser;

  static Uri? _normalizeBaseUri(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    final localHttp = parsed != null &&
        parsed.scheme == 'http' &&
        {'localhost', '127.0.0.1', '::1'}.contains(parsed.host);
    if (parsed == null ||
        !parsed.hasScheme ||
        parsed.host.isEmpty ||
        (parsed.scheme != 'https' && !localHttp)) {
      throw ArgumentError.value(
        value,
        'baseUrl',
        'Must use HTTPS except for loopback local development.',
      );
    }
    return parsed.replace(
      path: parsed.path.endsWith('/') ? parsed.path : '${parsed.path}/',
    );
  }

  String _newRequestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  bool get isApiConfigured => _baseUri != null;

  bool get isConfigured =>
      isApiConfigured && vapidPublicKey.isNotEmpty && _browser.isSupported;

  bool get isSupported => _browser.isSupported;

  String get permission => _browser.permission;

  Future<bool> get isSubscribed async =>
      await _browser.currentSubscription() != null;

  Future<void> subscribe() async {
    final uri = _subscriptionUri;
    if (uri == null) throw StateError('Notification API URL is not configured.');
    if (!_browser.isSupported) {
      throw StateError('Web Push is not supported by this browser.');
    }
    if (vapidPublicKey.isEmpty) {
      throw StateError('Web Push public key is not configured.');
    }

    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw StateError('A signed-in Google account is required.');
    }

    final subscription = await _browser.subscribe(vapidPublicKey);
    if (subscription == null) {
      throw StateError('The browser did not return a push subscription.');
    }

    final response = await _http.post(
      uri,
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Request-ID': _newRequestId(),
      },
      body: jsonEncode(subscription),
    );
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw _exceptionFromResponse(response);
    }
  }

  Future<bool> unsubscribe() async {
    final uri = _subscriptionUri;
    if (uri == null) throw StateError('Notification API URL is not configured.');

    final subscription = await _browser.currentSubscription();
    if (subscription == null) return false;

    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw StateError('A signed-in Google account is required.');
    }

    final endpoint = subscription['endpoint'];
    if (endpoint is! String || endpoint.isEmpty) {
      throw const FormatException('The browser subscription has no endpoint.');
    }

    final response = await _http.delete(
      uri,
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Request-ID': _newRequestId(),
      },
      body: jsonEncode({'endpoint': endpoint}),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw _exceptionFromResponse(response);
    }
    await _browser.unsubscribe();
    return true;
  }

  Uri? get _subscriptionUri => _baseUri?.resolve('api/v1/push-subscriptions');

  WebPushApiException _exceptionFromResponse(http.Response response) {
    Map<String, dynamic>? decoded;
    try {
      final value = jsonDecode(response.body);
      if (value is Map) {
        decoded = value.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      // Keep a stable fallback instead of surfacing arbitrary response content.
    }

    final rawError = decoded?['error'];
    final error = rawError is Map ? rawError : null;
    final rawDetails = error?['details'];
    final details = rawDetails is Map
        ? Map<String, Object?>.unmodifiable(
            rawDetails.map(
              (key, value) => MapEntry(key.toString(), value),
            ),
          )
        : const <String, Object?>{};
    final requestId = response.headers['x-request-id'] ??
        decoded?['request_id']?.toString();

    return WebPushApiException(
      response.statusCode,
      error?['message']?.toString() ??
          decoded?['message']?.toString() ??
          'The notification subscription request failed.',
      code: error?['code']?.toString() ?? 'request_failed',
      details: details,
      requestId: requestId,
    );
  }

  void close() {
    if (_ownsHttpClient) _http.close();
  }
}

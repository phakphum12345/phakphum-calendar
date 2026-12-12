import 'dart:convert';
import 'package:http/http.dart' as http;

import '../features/api/application/api_request_context.dart';
import '../features/api/domain/api_contract.dart';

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

class WebPushNotificationPreference {
  const WebPushNotificationPreference({
    required this.category,
    required this.label,
    required this.description,
    required this.enabled,
    required this.defaultEnabled,
  });

  final String category;
  final String label;
  final String description;
  final bool enabled;
  final bool defaultEnabled;

  factory WebPushNotificationPreference.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    final label = json['label'];
    final description = json['description'];
    final enabled = json['enabled'];
    final defaultEnabled = json['default_enabled'];
    if (category is! String ||
        category.isEmpty ||
        label is! String ||
        description is! String ||
        enabled is! bool ||
        defaultEnabled is! bool) {
      throw const FormatException('Notification preference response is invalid.');
    }
    return WebPushNotificationPreference(
      category: category,
      label: label,
      description: description,
      enabled: enabled,
      defaultEnabled: defaultEnabled,
    );
  }
}

class WebPushDeliveryHistoryItem {
  const WebPushDeliveryHistoryItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.status,
    required this.attempts,
    required this.createdAt,
    required this.sentAt,
    required this.lastErrorCode,
    required this.deliverySummary,
  });

  final int id;
  final String type;
  final String title;
  final String? body;
  final String status;
  final int attempts;
  final DateTime createdAt;
  final DateTime? sentAt;
  final String? lastErrorCode;
  final Map<String, int> deliverySummary;

  factory WebPushDeliveryHistoryItem.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Notification history $key is missing.');
      }
      return value;
    }

    int requiredInt(String key) {
      final value = json[key];
      if (value is! num || value < 0 || value % 1 != 0) {
        throw FormatException('Notification history $key is invalid.');
      }
      return value.toInt();
    }

    final createdAt = DateTime.tryParse(requiredString('created_at'));
    if (createdAt == null) {
      throw const FormatException('Notification history created_at is invalid.');
    }
    final rawSentAt = json['sent_at'];
    final sentAt = rawSentAt is String ? DateTime.tryParse(rawSentAt) : null;
    if (rawSentAt != null && sentAt == null) {
      throw const FormatException('Notification history sent_at is invalid.');
    }
    final rawSummary = json['delivery_summary'];
    if (rawSummary is! Map) {
      throw const FormatException('Notification delivery summary is missing.');
    }
    final summary = <String, int>{};
    for (final key in [
      'total',
      'sent',
      'pending',
      'processing',
      'failed',
      'expired',
      'other',
    ]) {
      final value = rawSummary[key];
      if (value is! num || value < 0 || value % 1 != 0) {
        throw FormatException('Notification delivery summary $key is invalid.');
      }
      summary[key] = value.toInt();
    }

    final rawBody = json['body'];
    final rawError = json['last_error_code'];
    return WebPushDeliveryHistoryItem(
      id: requiredInt('id'),
      type: requiredString('type'),
      title: requiredString('title'),
      body: rawBody is String ? rawBody : null,
      status: requiredString('status'),
      attempts: requiredInt('attempts'),
      createdAt: createdAt,
      sentAt: sentAt,
      lastErrorCode: rawError is String ? rawError : null,
      deliverySummary: Map<String, int>.unmodifiable(summary),
    );
  }
}

class WebPushDeliveryHistoryPage {
  const WebPushDeliveryHistoryPage({
    required this.items,
    required this.currentPage,
    required this.hasMore,
    required this.perPage,
    required this.total,
  });

  final List<WebPushDeliveryHistoryItem> items;
  final int currentPage;
  final bool hasMore;
  final int perPage;
  final int total;

  factory WebPushDeliveryHistoryPage.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final rawMeta = json['meta'];
    if (rawData is! List || rawMeta is! Map) {
      throw const FormatException('Notification history response is invalid.');
    }
    final meta = Map<String, dynamic>.from(rawMeta);
    int metaInt(String key) {
      final value = meta[key];
      if (value is! num || value < 0 || value % 1 != 0) {
        throw FormatException('Notification history meta.$key is invalid.');
      }
      return value.toInt();
    }

    final hasMore = meta['has_more'];
    if (hasMore is! bool) {
      throw const FormatException('Notification history meta.has_more is invalid.');
    }
    return WebPushDeliveryHistoryPage(
      items: List<WebPushDeliveryHistoryItem>.unmodifiable(
        rawData.map((value) {
          if (value is! Map) {
            throw const FormatException('Notification history item is invalid.');
          }
          return WebPushDeliveryHistoryItem.fromJson(
            Map<String, dynamic>.from(value),
          );
        }),
      ),
      currentPage: metaInt('current_page'),
      hasMore: hasMore,
      perPage: metaInt('per_page'),
      total: metaInt('total'),
    );
  }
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

    final requestId = ApiRequestContext.newRequestId();
    final response = await _http.post(
      uri,
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Request-ID': requestId,
      },
      body: jsonEncode(subscription),
    );
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw _exceptionFromResponse(response, fallbackRequestId: requestId);
    }
  }

  Future<List<WebPushNotificationPreference>> fetchNotificationPreferences() async {
    return _requestNotificationPreferences(method: 'GET');
  }

  Future<List<WebPushNotificationPreference>> updateNotificationPreferences(
    Map<String, bool> preferences,
  ) async {
    if (preferences.isEmpty) {
      throw ArgumentError('At least one notification preference is required.');
    }
    return _requestNotificationPreferences(
      method: 'PUT',
      preferences: preferences,
    );
  }

  Future<List<WebPushNotificationPreference>> _requestNotificationPreferences({
    required String method,
    Map<String, bool>? preferences,
  }) async {
    final baseUri = _baseUri;
    if (baseUri == null) {
      throw StateError('Notification API URL is not configured.');
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw StateError('A signed-in Google account is required.');
    }
    final requestId = ApiRequestContext.newRequestId();
    final uri = baseUri.resolve('api/v1/notifications/preferences');
    final headers = <String, String>{
      'Authorization': 'Bearer ${token.trim()}',
      'Accept': 'application/json',
      'X-Request-ID': requestId,
    };
    final response = method == 'GET'
        ? await _http.get(uri, headers: headers)
        : await _http.put(
            uri,
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'preferences': preferences}),
          );
    if (response.statusCode != 200) {
      throw _exceptionFromResponse(
        response,
        fallbackRequestId: requestId,
        fallbackMessage: 'The notification preferences request failed.',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['data'] is! List) {
      throw const FormatException('Notification preferences response is invalid.');
    }
    return List<WebPushNotificationPreference>.unmodifiable(
      (decoded['data'] as List).map((value) {
        if (value is! Map) {
          throw const FormatException('Notification preference item is invalid.');
        }
        return WebPushNotificationPreference.fromJson(
          Map<String, dynamic>.from(value),
        );
      }),
    );
  }

  Future<WebPushDeliveryHistoryPage> fetchDeliveryHistory({
    int page = 1,
    int limit = 20,
  }) async {
    if (page < 1 || limit < 1 || limit > 50) {
      throw ArgumentError('Notification history page/limit is out of range.');
    }
    final baseUri = _baseUri;
    if (baseUri == null) {
      throw StateError('Notification API URL is not configured.');
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw StateError('A signed-in Google account is required.');
    }

    final uri = baseUri.resolve('api/v1/notifications/deliveries').replace(
      queryParameters: {
        'page': page.toString(),
        'limit': limit.toString(),
      },
    );
    final requestId = ApiRequestContext.newRequestId();
    final response = await _http.get(
      uri,
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Accept': 'application/json',
        'X-Request-ID': requestId,
      },
    );
    if (response.statusCode != 200) {
      throw _exceptionFromResponse(
        response,
        fallbackRequestId: requestId,
        fallbackMessage: 'The notification history request failed.',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw const FormatException('Notification history response is invalid.');
    }
    return WebPushDeliveryHistoryPage.fromJson(
      Map<String, dynamic>.from(decoded),
    );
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

    final requestId = ApiRequestContext.newRequestId();
    final response = await _http.delete(
      uri,
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Request-ID': requestId,
      },
      body: jsonEncode({'endpoint': endpoint}),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw _exceptionFromResponse(response, fallbackRequestId: requestId);
    }
    await _browser.unsubscribe();
    return true;
  }

  Uri? get _subscriptionUri => _baseUri?.resolve('api/v1/push-subscriptions');

  WebPushApiException _exceptionFromResponse(
    http.Response response, {
    required String fallbackRequestId,
    String fallbackMessage = 'The notification subscription request failed.',
  }) {
    Map<String, dynamic> decoded = const <String, dynamic>{};
    try {
      final value = jsonDecode(response.body);
      if (value is Map) {
        decoded = value.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      // Keep a stable fallback instead of surfacing arbitrary response content.
    }
    final error = ApiError.fromJson(
      decoded['error'],
      fallbackMessage: decoded['message']?.toString() ?? fallbackMessage,
    );

    return WebPushApiException(
      response.statusCode,
      error.message,
      code: error.code,
      details: error.details,
      requestId: ApiRequestContext.correlationId(
        responseHeaders: response.headers,
        responseBody: decoded,
        fallback: fallbackRequestId,
      ),
    );
  }

  void close() {
    if (_ownsHttpClient) _http.close();
  }
}

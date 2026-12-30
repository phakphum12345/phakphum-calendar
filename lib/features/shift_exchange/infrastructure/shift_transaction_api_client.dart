import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:http/http.dart' as http;

import '../../api/application/api_request_context.dart';
import '../../api/domain/api_contract.dart';

/// A provider event reference tied to one transaction transfer leg.
class ShiftTransactionCalendarEventMapping {
  const ShiftTransactionCalendarEventMapping({
    required this.transferId,
    required this.provider,
    required this.eventId,
    this.calendarId,
    this.etag,
    this.syncId,
  });

  final String transferId;
  final String provider;
  final String eventId;
  final String? calendarId;
  final String? etag;
  final String? syncId;

  Map<String, dynamic> toJson() => {
    'transfer_id': transferId,
    'provider': provider,
    'event_id': eventId,
    'sync_id': ?syncId,
    'calendar_id': ?calendarId,
    'etag': ?etag,
  };
}

/// A server transaction snapshot. It intentionally models the API response
/// separately from the local domain aggregate: the API does not expose Google
/// account subjects for participants.
class ShiftTransactionSnapshot {
  const ShiftTransactionSnapshot({
    required this.id,
    required this.mode,
    required this.type,
    required this.status,
    required this.syncStatus,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
    required this.participants,
    required this.transfers,
    required this.timeline,
    this.organizationId,
    this.metadata,
    this.calendarEvents = const [],
    this.syncAttempts = const [],
  });

  final String id;
  final String mode;
  final String type;
  final String status;
  final String syncStatus;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? organizationId;
  final Map<String, dynamic>? metadata;
  final List<Map<String, dynamic>> participants;
  final List<Map<String, dynamic>> transfers;
  final List<Map<String, dynamic>> timeline;
  final List<Map<String, dynamic>> calendarEvents;
  final List<Map<String, dynamic>> syncAttempts;

  factory ShiftTransactionSnapshot.fromJson(Map<String, dynamic> json) {
    DateTime date(String key) {
      final value = DateTime.tryParse(json[key]?.toString() ?? '');
      if (value == null) throw FormatException('Invalid $key in transaction response.');
      return value;
    }

    List<Map<String, dynamic>> records(String key) {
      final value = json[key];
      if (value is! List) throw FormatException('Invalid $key in transaction response.');
      return List.unmodifiable(value.map((item) {
        if (item is! Map) throw FormatException('Invalid $key item in transaction response.');
        return Map<String, dynamic>.unmodifiable(
          item.map((key, value) => MapEntry(key.toString(), value)),
        );
      }));
    }

    List<Map<String, dynamic>> optionalRecords(String key) {
      if (json[key] == null) return const [];
      return records(key);
    }

    return ShiftTransactionSnapshot(
      id: json['id']?.toString() ?? (throw const FormatException('Missing transaction id.')),
      mode: json['mode']?.toString() ?? '',
      type: json['type']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      syncStatus: json['sync_status']?.toString() ?? '',
      version: (json['version'] as num?)?.toInt() ?? 0,
      createdAt: date('created_at'),
      updatedAt: date('updated_at'),
      organizationId: json['organization_id']?.toString(),
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.unmodifiable(
              (json['metadata'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      participants: records('participants'),
      transfers: records('transfers'),
      timeline: records('timeline'),
      calendarEvents: optionalRecords('calendar_events'),
      syncAttempts: optionalRecords('sync_attempts'),
    );
  }
}

class ShiftTransactionAccountSnapshot {
  const ShiftTransactionAccountSnapshot({
    required this.id,
    this.email,
    this.name,
  });

  final String id;
  final String? email;
  final String? name;

  factory ShiftTransactionAccountSnapshot.fromJson(Map<String, dynamic> json) =>
      ShiftTransactionAccountSnapshot(
        id: json['id']?.toString() ?? (throw const FormatException('Missing account id.')),
        email: json['email']?.toString(),
        name: json['name']?.toString(),
      );
}

class ShiftTransactionOrganizationSnapshot {
  const ShiftTransactionOrganizationSnapshot({
    required this.id,
    required this.name,
    required this.slug,
    required this.employeeId,
    required this.role,
  });

  final String id;
  final String name;
  final String slug;
  final String employeeId;
  final String role;

  factory ShiftTransactionOrganizationSnapshot.fromJson(Map<String, dynamic> json) =>
      ShiftTransactionOrganizationSnapshot(
        id: json['id']?.toString() ?? (throw const FormatException('Missing organization id.')),
        name: json['name']?.toString() ?? '',
        slug: json['slug']?.toString() ?? '',
        employeeId: json['employee_id']?.toString() ?? '',
        role: json['role']?.toString() ?? '',
      );
}

class ShiftTransactionOrganizationMemberSnapshot {
  const ShiftTransactionOrganizationMemberSnapshot({
    required this.userId,
    required this.name,
    required this.email,
    required this.employeeId,
    required this.role,
    required this.status,
  });

  final String userId;
  final String? name;
  final String? email;
  final String employeeId;
  final String role;
  final String status;

  factory ShiftTransactionOrganizationMemberSnapshot.fromJson(
    Map<String, dynamic> json,
  ) => ShiftTransactionOrganizationMemberSnapshot(
    userId: json['user_id']?.toString() ?? (throw const FormatException('Missing member user id.')),
    name: json['name']?.toString(),
    email: json['email']?.toString(),
    employeeId: json['employee_id']?.toString() ?? '',
    role: json['role']?.toString() ?? '',
    status: json['status']?.toString() ?? '',
  );
}

class ShiftTransactionApiException implements Exception {
  const ShiftTransactionApiException(
    this.statusCode,
    this.message, {
    this.correlationId,
    this.code,
    this.details = const <String, Object?>{},
  });

  factory ShiftTransactionApiException.fromResponse({
    required int statusCode,
    required Map<String, dynamic> body,
    required String fallbackMessage,
    String? correlationId,
  }) {
    final error = ApiError.fromJson(
      body['error'],
      fallbackMessage: fallbackMessage,
    );

    return ShiftTransactionApiException(
      statusCode,
      error.message,
      correlationId: correlationId,
      code: error.code,
      details: error.details,
    );
  }

  final int statusCode;
  final String message;
  final String? correlationId;
  final String? code;
  final Map<String, Object?> details;

  @override
  String toString() => 'ShiftTransactionApiException($statusCode): $message';
}

/// Authenticated API access for transaction lifecycle and participant identity.
///
/// Calendar provider writes remain behind the preview-and-confirm workflow.
class ShiftTransactionApiClient {
  static final _localEmploymentProfiles = <Map<String, dynamic>>[];
  static Future<void> deleteLocalEmploymentProfile(String id) async { _localEmploymentProfiles.removeWhere((p) => p['id'] == id); await _persistLocalEmploymentProfiles(); }
  static bool _localEmploymentProfilesLoaded = false;
  static Future<void> _loadLocalEmploymentProfiles() async {
    if (_localEmploymentProfilesLoaded) return;
    _localEmploymentProfilesLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('shift_pay_employment_profiles_v1');
    if (raw == null || raw.isEmpty) return;
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      _localEmploymentProfiles
        ..clear()
        ..addAll(decoded.whereType<Map>().map((e) => e.map((k, v) => MapEntry(k.toString(), v))));
    }
  }
  static Future<void> _persistLocalEmploymentProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shift_pay_employment_profiles_v1', jsonEncode(_localEmploymentProfiles));
  }
  ShiftTransactionApiClient({
    required String baseUrl,
    required this.idTokenProvider,
    http.Client? httpClient,
  }) : _baseUri = _normalizeBaseUri(baseUrl),
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _requestIdProvider = ApiRequestContext.newRequestId;

  final Uri? _baseUri;
  final Future<String?> Function() idTokenProvider;
  final http.Client _http;
  final bool _ownsHttpClient;
  final String Function() _requestIdProvider;

  static Uri? _normalizeBaseUri(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      throw ArgumentError.value(value, 'baseUrl', 'Must be an absolute HTTP(S) URL.');
    }
    final localHttp = parsed.scheme == 'http' &&
        {'localhost', '127.0.0.1', '::1'}.contains(parsed.host);
    if (parsed.scheme != 'https' && !localHttp) {
      throw ArgumentError.value(
        value,
        'baseUrl',
        'Must use HTTPS except for loopback local development.',
      );
    }
    return parsed.replace(path: parsed.path.endsWith('/') ? parsed.path : '${parsed.path}/');
  }

  bool get isConfigured => _baseUri != null;

  Future<ShiftTransactionAccountSnapshot> getCurrentUser() async {
    if (!isConfigured) {
      return const ShiftTransactionAccountSnapshot(id: 'local', name: 'ใช้งานในเครื่อง');
    }
    final json = await _get('api/v1/me');
    final data = json['data'];
    if (data is! Map) return const ShiftTransactionAccountSnapshot(id: 'local', name: 'ใช้งานในเครื่อง');
    return ShiftTransactionAccountSnapshot.fromJson(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  Future<List<ShiftTransactionOrganizationSnapshot>> listOrganizations() async {
    if (!isConfigured) {
      return const [ShiftTransactionOrganizationSnapshot(id: 'local', name: 'หน่วยงานในเครื่อง', slug: 'local', employeeId: 'local', role: 'owner')];
    }
    final json = await _get('api/v1/organizations');
    final data = json['data'];
    if (data is! List || data.isEmpty) return const [ShiftTransactionOrganizationSnapshot(id: 'local', name: 'หน่วยงานในเครื่อง', slug: 'local', employeeId: 'local', role: 'owner')];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) throw const FormatException('Invalid organization item.');
      return ShiftTransactionOrganizationSnapshot.fromJson(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  Future<List<ShiftTransactionOrganizationMemberSnapshot>>
  listOrganizationMembers(String organizationId) async {
    if (organizationId.trim().isEmpty || organizationId.contains('/')) {
      throw ArgumentError.value(organizationId, 'organizationId', 'An organization ID is required.');
    }
    final json = await _get(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/members',
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) throw const FormatException('Invalid organization member item.');
      return ShiftTransactionOrganizationMemberSnapshot.fromJson(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  Future<List<ShiftTransactionSnapshot>> listTransactions({
    String? mode,
    String? type,
    String? month,
    String? organizationId,
    String? staffId,
    String? shiftType,
  }) async {
    final query = <String, String>{
      'mode': ?mode,
      'type': ?type,
      'month': ?month,
      'organization_id': ?organizationId,
      'staff_id': ?staffId,
      'shift_type': ?shiftType,
    };
    final json = await _get('api/v1/shift-transactions', query: query);
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) throw const FormatException('Invalid transaction item.');
      return ShiftTransactionSnapshot.fromJson(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  Future<ShiftTransactionSnapshot> getTransaction(String id) async {
    if (id.trim().isEmpty || id.contains('/')) {
      throw ArgumentError.value(id, 'id', 'A transaction ID is required.');
    }
    final json = await _get('api/v1/shift-transactions/${Uri.encodeComponent(id)}');
    final data = json['data'];
    if (data is! Map) throw const FormatException('Invalid transaction detail response.');
    return ShiftTransactionSnapshot.fromJson(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  /// Creates a server-backed transaction using a stable idempotency key.
  Future<ShiftTransactionSnapshot> createTransaction({
    required String mode,
    required String type,
    required List<Map<String, dynamic>> participants,
    required List<Map<String, dynamic>> transfers,
    required String idempotencyKey,
    String? organizationId,
    Map<String, dynamic> metadata = const {},
  }) {
    if (idempotencyKey.trim().isEmpty || idempotencyKey.length > 128) {
      throw ArgumentError.value(idempotencyKey, 'idempotencyKey', 'Must contain 1–128 characters.');
    }
    final body = <String, dynamic>{
      'mode': mode,
      'type': type,
      'participants': participants,
      'transfers': transfers,
      'organization_id': ?organizationId,
      'metadata': ?(metadata.isEmpty ? null : metadata),
    };
    return _postTransaction(
      'api/v1/shift-transactions',
      body: body,
      headers: {'Idempotency-Key': idempotencyKey},
    );
  }

  Future<ShiftTransactionSnapshot> confirmTransaction(String id) =>
      _postTransaction('${_transactionPath(id)}/confirm');

  Future<ShiftTransactionSnapshot> rejectTransaction(
    String id, {
    String? reason,
  }) => _postTransaction(
    '${_transactionPath(id)}/reject',
    body: {'reason': ?reason},
  );

  Future<ShiftTransactionSnapshot> approveTransaction(
    String id, {
    String? note,
  }) => _postTransaction(
    '${_transactionPath(id)}/approve',
    body: {'note': ?note},
  );

  Future<ShiftTransactionSnapshot> rejectByApprover(
    String id, {
    String? reason,
  }) => _postTransaction(
    '${_transactionPath(id)}/reject-by-approver',
    body: {'reason': ?reason},
  );

  Future<ShiftTransactionSnapshot> cancelTransaction(String id) =>
      _postTransaction('${_transactionPath(id)}/cancel');

  Future<ShiftTransactionSnapshot> startCalendarSync(
    String id, {
    required bool previewConfirmed,
  }) => _postTransaction(
    '${_transactionPath(id)}/calendar-sync/start',
    body: {'preview_confirmed': previewConfirmed},
  );

  Future<ShiftTransactionSnapshot> completeCalendarSync(
    String id, {
    required List<String> calendarEventIds,
  }) => _postTransaction(
    '${_transactionPath(id)}/calendar-sync/complete',
    body: {'calendar_event_ids': calendarEventIds},
  );

  /// Records provider-specific event references while retaining the legacy
  /// completeCalendarSync method for older callers and stored clients.
  Future<ShiftTransactionSnapshot> completeCalendarSyncWithEvents(
    String id, {
    required List<ShiftTransactionCalendarEventMapping> calendarEvents,
  }) {
    if (calendarEvents.isEmpty || calendarEvents.length > 10) {
      throw ArgumentError.value(
        calendarEvents,
        'calendarEvents',
        'Provide between 1 and 10 transfer event mappings.',
      );
    }
    final transferIds = calendarEvents.map((event) => event.transferId.trim()).toList();
    final eventIdentities = calendarEvents.map((event) => [
      event.provider.trim(),
      event.calendarId?.trim() ?? '',
      event.eventId.trim(),
    ].join('|')).toList();
    if (transferIds.any((value) => value.isEmpty) ||
        calendarEvents.any((event) =>
            event.provider.trim().isEmpty || event.eventId.trim().isEmpty) ||
        transferIds.toSet().length != transferIds.length ||
        eventIdentities.toSet().length != eventIdentities.length) {
      throw ArgumentError.value(
        calendarEvents,
        'calendarEvents',
        'Transfer IDs and provider event references must be non-empty and unique.',
      );
    }
    return _postTransaction(
      '${_transactionPath(id)}/calendar-sync/complete',
      body: {
        'calendar_events': [
          for (final event in calendarEvents) event.toJson(),
        ],
      },
    );
  }

  /// Asks the backend to independently read every mapped Google event.
  /// The short-lived provider token is sent only for this request and is not
  /// retained by this client.
  Future<Map<String, dynamic>> verifyCalendarSync(
    String id, {
    required String googleAccessToken,
  }) async {
    if (googleAccessToken.trim().length < 20 ||
        googleAccessToken.length > 4096) {
      throw ArgumentError(
        'A short-lived Google access token is required.',
      );
    }
    final json = await _post(
      '${_transactionPath(id)}/calendar-sync/verify',
      body: {'google_access_token': googleAccessToken},
    );
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('Invalid Calendar verification response.');
    }
    return Map<String, dynamic>.unmodifiable(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  Future<ShiftTransactionSnapshot> failCalendarSync(
    String id, {
    String? reason,
  }) => _postTransaction(
    '${_transactionPath(id)}/calendar-sync/fail',
    body: {'reason': ?reason},
  );

  Future<ShiftTransactionSnapshot> fulfillTransfer(
    String id, {
    required String transferId,
  }) => _postTransaction(
    '${_transactionPath(id)}/fulfill',
    body: {'transfer_id': transferId},
  );

  String _transactionPath(String id) {
    if (id.trim().isEmpty || id.contains('/')) {
      throw ArgumentError.value(id, 'id', 'A transaction ID is required.');
    }
    return 'api/v1/shift-transactions/${Uri.encodeComponent(id)}';
  }

  Future<ShiftTransactionSnapshot> _postTransaction(
    String path, {
    Map<String, dynamic> body = const {},
    Map<String, String>? headers,
  }) async {
    final json = await _post(path, body: body, headers: headers);
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('Invalid transaction response.');
    }
    return ShiftTransactionSnapshot.fromJson(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  Future<Map<String, dynamic>> _get(String path, {Map<String, String>? query}) async {
    final base = _baseUri;
    if (base == null) {
      throw const ShiftTransactionApiException(
        503,
        'The shared API backend is not configured.',
        code: 'backend_not_configured',
      );
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const ShiftTransactionApiException(
        401,
        'A valid Google ID token is required.',
        code: 'unauthenticated',
      );
    }
    final uri = base.resolve(path).replace(queryParameters: query);
    final requestId = _requestIdProvider();
    final http.Response response;
    try {
      response = await _http.get(uri, headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
        'X-Request-ID': requestId,
      });
    } on Exception {
      // Do not turn a failed read into an empty successful result.
      throw ShiftTransactionApiException(
        0,
        'The request could not reach the shared API backend.',
        correlationId: requestId,
        code: 'network_error',
      );
    }
    final correlationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: const <String, dynamic>{},
      fallback: requestId,
    );
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ShiftTransactionApiException(
        response.statusCode,
        'The server returned an invalid response.',
        correlationId: correlationId,
      );
    }
    if (decoded is! Map) {
      throw ShiftTransactionApiException(
        response.statusCode,
        'The server returned an invalid response.',
        correlationId: correlationId,
      );
    }
    final body = decoded.map((key, value) => MapEntry(key.toString(), value));
    final responseCorrelationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: body,
      fallback: requestId,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ShiftTransactionApiException.fromResponse(
        statusCode: response.statusCode,
        body: body,
        fallbackMessage: 'Unable to load transaction history.',
        correlationId: responseCorrelationId,
      );
    }
    return body;
  }

  Future<Map<String, dynamic>> _post(
    String path, {
    required Map<String, dynamic> body,
    Map<String, String>? headers,
  }) async {
    final base = _baseUri;
    if (base == null) {
      throw const ShiftTransactionApiException(
        503,
        'The shared API backend is not configured.',
        code: 'backend_not_configured',
      );
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const ShiftTransactionApiException(
        401,
        'A valid Google ID token is required.',
        code: 'unauthenticated',
      );
    }
    final requestId = _requestIdProvider();
    final http.Response response;
    try {
      response = await _http.post(
        base.resolve(path),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
          ...?headers,
          'X-Request-ID': requestId,
        },
        body: jsonEncode(body),
      );
    } on Exception {
      // The server may have accepted this write before the connection failed.
      // Surface the correlation ID and never retry an ambiguous mutation here.
      throw ShiftTransactionApiException(
        0,
        'The request outcome could not be confirmed by the shared API backend.',
        correlationId: requestId,
        code: 'network_error',
      );
    }
    final correlationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: const <String, dynamic>{},
      fallback: requestId,
    );
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ShiftTransactionApiException(
        response.statusCode,
        'The server returned an invalid response.',
        correlationId: correlationId,
      );
    }
    if (decoded is! Map) {
      throw ShiftTransactionApiException(
        response.statusCode,
        'The server returned an invalid response.',
        correlationId: correlationId,
      );
    }
    final result = decoded.map((key, value) => MapEntry(key.toString(), value));
    final responseCorrelationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: result,
      fallback: requestId,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ShiftTransactionApiException.fromResponse(
        statusCode: response.statusCode,
        body: result,
        fallbackMessage: 'Unable to update shift transaction.',
        correlationId: responseCorrelationId,
      );
    }
    return result;
  }

  /// Lists employment and compensation terms visible in the current personal scope.
  /// Organization scope is intentionally requested only through an explicit
  /// organization ID so the server can enforce manager authorization.
  Future<List<Map<String, dynamic>>> listEmploymentProfiles({
    String? organizationId,
    String? employeeId,
  }) async {
    final query = <String, String>{
      'organization_id': ?organizationId,
      'employee_id': ?employeeId,
    };
    final json = await _get(
      'api/v1/shift-pay/employment-profiles',
      query: query,
    );
    final data = json['data'];
    if (data is! List) return const [];
    if (data.isEmpty) { await _loadLocalEmploymentProfiles(); return List<Map<String, dynamic>>.unmodifiable(_localEmploymentProfiles); }
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid employment profile item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Resolves the highest effective-dated version for an employee and day.
  Future<Map<String, dynamic>?> getEffectiveEmploymentProfile({
    String? organizationId,
    required String employeeId,
    required String date,
  }) async {
    final json = await _get(
      'api/v1/shift-pay/employment-profiles/effective',
      query: {
        'organization_id': ?organizationId,
        'employee_id': employeeId,
        'date': date,
      },
    );
    final data = json['data'];
    if (data == null) return null;
    if (data is! Map) {
      throw const FormatException('Invalid effective employment profile response.');
    }
    return Map<String, dynamic>.unmodifiable(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  /// Creates an immutable employment/compensation profile version.
  Future<Map<String, dynamic>> createEmploymentProfile({
    String? organizationId,
    required String employeeId,
    required String employmentRelationship,
    required String employmentTerm,
    required String compensationBasis,
    String? shiftPayRuleClassification,
    required String paymentFrequency,
    required String currencyCode,
    required String baseAmount,
    String? payName,
    required String effectiveFrom,
    String? effectiveTo,
    required String idempotencyKey,
  }) async {
    if (idempotencyKey.trim().isEmpty || idempotencyKey.length > 128) {
      throw ArgumentError.value(
        idempotencyKey,
        'idempotencyKey',
        'Must contain 1–128 characters.',
      );
    }
    if (_baseUri == null) {
      final profile = <String, dynamic>{
        'id': 'local-${_localEmploymentProfiles.length + 1}',
        'pay_name': (payName == null || payName.trim().isEmpty) ? 'เงินเวร' : payName.trim(),
        'employee_id': employeeId,
        'organization_id': organizationId ?? 'local',
        'employment_type': employmentTerm,
        'compensation_basis': compensationBasis,
        'shift_pay_rule_classification': shiftPayRuleClassification ?? (compensationBasis == 'monthly_salary' ? 'salaried' : 'dailyPaid'),
        'payment_frequency': paymentFrequency,
        'currency_code': currencyCode,
        'base_amount': baseAmount,
        'effective_from': effectiveFrom,
        'status': 'active',
        'version': 1,
      };
      _localEmploymentProfiles.insert(0, profile);
      await _persistLocalEmploymentProfiles();
      return Map<String, dynamic>.unmodifiable(profile);
    }
    final json = await _post(
      'api/v1/shift-pay/employment-profiles',
      body: {
        'organization_id': ?organizationId,
        'employee_id': employeeId,
        'employment_relationship': employmentRelationship,
        'employment_term': employmentTerm,
        'compensation_basis': compensationBasis,
        'shift_pay_rule_classification': shiftPayRuleClassification ??
            (compensationBasis == 'monthly_salary' ? 'salaried' : 'dailyPaid'),
        'payment_frequency': paymentFrequency,
        'currency_code': currencyCode,
        'base_amount': baseAmount,
        'effective_from': effectiveFrom,
        'effective_to': ?effectiveTo,
      },
      headers: {'Idempotency-Key': idempotencyKey},
    );
    final data = json['data'];
    if (data is! Map) {
      throw const FormatException('Invalid employment profile response.');
    }
    return Map<String, dynamic>.unmodifiable(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  static Future<Map<String, dynamic>> _readLocalMap(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is Map) return decoded.map((k, v) => MapEntry(k.toString(), v));
    return {};
  }

  static Future<void> _writeLocalMap(String key, Map<String, dynamic> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(value));
  }
  /// Reads the authenticated user's Personal / Organization / Hybrid rules.
  Future<Map<String, dynamic>> getShiftPayProfile() async {
    final json = await _get('api/v1/shift-pay/profile');
    final data = _mapData(json, 'Invalid Shift Pay profile response.'); if (data.isNotEmpty) return data; final local = await _readLocalMap('shift_pay_profile_v1'); return local.isNotEmpty ? local : {'version': 0, 'mode': 'personal', 'organization_id': 'local', 'personal_rules': <Map<String, dynamic>>[], 'organization_rules': <Map<String, dynamic>>[]};
  }

  /// Updates a personal source and mode using optimistic version fencing.
  Future<Map<String, dynamic>> updateShiftPayProfile({
    required int expectedVersion,
    required String mode,
    String? organizationId,
    String hybridPriority = 'requireSelection',
    String currencyCode = 'THB',
    int decimalPlaces = 2,
    required List<Map<String, dynamic>> personalRules,
  }) async {
    if (expectedVersion < 0) {
      throw ArgumentError.value(expectedVersion, 'expectedVersion');
    }
    final json = await _put(
      'api/v1/shift-pay/profile',
      body: {
        'expected_version': expectedVersion,
        'mode': mode,
        'organization_id': ?organizationId,
        'hybrid_priority': hybridPriority,
        'currency_code': currencyCode,
        'decimal_places': decimalPlaces,
        'personal_rules': personalRules,
      },
    );
    final data = _mapData(json, 'Invalid updated Shift Pay profile response.'); if (data.isNotEmpty) return data; final local = <String, dynamic>{'version': expectedVersion + 1, 'mode': mode, 'organization_id': organizationId ?? 'local', 'hybrid_priority': hybridPriority, 'currency_code': currencyCode, 'decimal_places': decimalPlaces, 'personal_rules': personalRules}; await _writeLocalMap('shift_pay_profile_v1', local); return local;
  }

  /// Reads organization rules. The server enforces active membership.
  Future<Map<String, dynamic>> getOrganizationShiftPayRules(
    String organizationId,
  ) async {
    if (organizationId.trim().isEmpty) {
      throw ArgumentError.value(organizationId, 'organizationId');
    }
    final json = await _get(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay-rules',
    );
    final data = _mapData(json, 'Invalid organization Shift Pay rules response.'); if (data.isNotEmpty) return data; final local = await _readLocalMap('shift_pay_org_rules_v1'); return local.isNotEmpty ? local : {'version': 0, 'rules': <Map<String, dynamic>>[], 'currency_code': 'THB', 'decimal_places': 2, 'weekly_days_off': <int>[], 'date_overrides': <String, String>{}};
  }

  /// Updates manager-owned organization rules with optimistic version fencing.
  Future<Map<String, dynamic>> updateOrganizationShiftPayRules({
    required String organizationId,
    required int expectedVersion,
    required List<Map<String, dynamic>> rules,
    List<int> weeklyDaysOff = const [],
    Map<String, String> dateOverrides = const {},
    String currencyCode = 'THB',
    int decimalPlaces = 2,
  }) async {
    if (organizationId.trim().isEmpty) {
      throw ArgumentError.value(organizationId, 'organizationId');
    }
    if (expectedVersion < 0) {
      throw ArgumentError.value(expectedVersion, 'expectedVersion');
    }
    final json = await _put(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay-rules',
      body: {
        'expected_version': expectedVersion,
        'currency_code': currencyCode,
        'decimal_places': decimalPlaces,
        'rules': rules,
        'weekly_days_off': weeklyDaysOff,
        'date_overrides': dateOverrides,
      },
    );
    final data = _mapData(json, 'Invalid updated organization Shift Pay rules response.'); if (data.isNotEmpty) return data; final local = <String, dynamic>{'version': expectedVersion + 1, 'rules': rules, 'weekly_days_off': weeklyDaysOff, 'date_overrides': dateOverrides, 'currency_code': currencyCode, 'decimal_places': decimalPlaces}; await _writeLocalMap('shift_pay_org_rules_v1', local); return local;
  }

  /// Links a manager-owned canonical Schedule to an organization.
  Future<Map<String, dynamic>> linkOrganizationSchedule({
    required String organizationId,
    required String scheduleId,
  }) async {
    final json = await _put(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/schedules/${Uri.encodeComponent(scheduleId)}/link',
      body: const {},
    );
    return _mapData(json, 'Invalid organization Schedule link response.');
  }

  /// Lists the manager-visible organization work-confirmation queue.
  Future<List<Map<String, dynamic>>> listWorkConfirmations({
    required String organizationId,
    String? status,
    String? employeeId,
  }) async {
    final json = await _get(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/work-confirmations',
      query: {
        'status': ?status,
        'employee_id': ?employeeId,
      },
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid work confirmation item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Submits the authenticated member's own roster assignment for review.
  Future<Map<String, dynamic>> submitWorkConfirmation({
    required String organizationId,
    required String scheduleId,
    required String date,
    required String shiftTypeId,
    String? location,
    String? actualHours,
    String? workdayUnits,
    String? taskDescription,
    String? taskUnits,
    required String idempotencyKey,
  }) async {
    _validateIdempotencyKey(idempotencyKey);
    final json = await _post(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/work-confirmations',
      body: {
        'schedule_id': scheduleId,
        'date': date,
        'shift_type_id': shiftTypeId,
        'location': ?location,
        'actual_hours': ?actualHours,
        'workday_units': ?workdayUnits,
        'task_description': ?taskDescription,
        'task_units': ?taskUnits,
      },
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return _mapData(json, 'Invalid work confirmation response.');
  }

  Future<Map<String, dynamic>> approveWorkConfirmation({
    required String organizationId,
    required String confirmationId,
    String? acceptedTaskUnits,
  }) async {
    final json = await _post(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/work-confirmations/${Uri.encodeComponent(confirmationId)}/approve',
      body: {'accepted_task_units': ?acceptedTaskUnits},
    );
    return _mapData(json, 'Invalid approved work confirmation response.');
  }

  Future<Map<String, dynamic>> rejectWorkConfirmation({
    required String organizationId,
    required String confirmationId,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'A rejection reason is required.');
    }
    final json = await _post(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/work-confirmations/${Uri.encodeComponent(confirmationId)}/reject',
      body: {'reason': reason.trim()},
    );
    return _mapData(json, 'Invalid rejected work confirmation response.');
  }

  /// Lists immutable monthly statements for an organization.
  Future<List<Map<String, dynamic>>> listMonthlyStatements({
    required String organizationId,
    String? employeeId,
    String? period,
  }) async {
    final json = await _get(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay/statements',
      query: {
        'employee_id': ?employeeId,
        'period': ?period,
      },
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid monthly statement item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Lists only statements belonging to the authenticated employee membership.
  Future<List<Map<String, dynamic>>> listMyMonthlyStatements({
    required String organizationId,
    String? period,
  }) async {
    final json = await _get(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay/my-statements',
      query: {'period': ?period},
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid personal monthly statement item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Lists only personal estimates belonging to the signed-in account.
  Future<List<Map<String, dynamic>>> listPersonalShiftPayEstimates({
    String? period,
    int limit = 50,
  }) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be between 1 and 100.');
    }
    final json = await _get(
      'api/v1/shift-pay/personal-estimates',
      query: {
        'period': ?period,
        'limit': '$limit',
      },
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid personal estimate item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Creates an immutable personal estimate; it is never an organization payroll statement.
  Future<Map<String, dynamic>> createPersonalShiftPayEstimate({
    required String profileId,
    required String period,
    List<Map<String, dynamic>> workItems = const [],
    required String idempotencyKey,
  }) async {
    if (profileId.trim().isEmpty || profileId.contains('/')) {
      throw ArgumentError.value(profileId, 'profileId', 'A personal profile ID is required.');
    }
    _validateIdempotencyKey(idempotencyKey);
    final json = await _post(
      'api/v1/shift-pay/personal-estimates',
      body: {
        'profile_id': profileId,
        'period': period,
        'work_items': workItems,
      },
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return _mapData(json, 'Invalid personal estimate response.');
  }

  /// Lists private personal statements belonging only to the signed-in account.
  Future<List<Map<String, dynamic>>> listPersonalShiftPayStatements({
    String? period,
    int limit = 50,
  }) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be between 1 and 100.');
    }
    final json = await _get(
      'api/v1/shift-pay/personal-statements',
      query: {
        'period': ?period,
        'limit': '$limit',
      },
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid personal statement item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Issues a private immutable statement from one saved personal estimate.
  Future<Map<String, dynamic>> issuePersonalShiftPayStatement({
    required String estimateId,
    required String idempotencyKey,
  }) async {
    if (estimateId.trim().isEmpty || estimateId.contains('/')) {
      throw ArgumentError.value(
        estimateId,
        'estimateId',
        'A personal estimate ID is required.',
      );
    }
    _validateIdempotencyKey(idempotencyKey);
    final json = await _post(
      'api/v1/shift-pay/personal-statements',
      body: {'estimate_id': estimateId},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return _mapData(json, 'Invalid personal statement response.');
  }

  /// Appends a personal statement correction from a new estimate for the same profile and month.
  Future<Map<String, dynamic>> correctPersonalShiftPayStatement({
    required String statementId,
    required String estimateId,
    required String reason,
    required String idempotencyKey,
  }) async {
    if (statementId.trim().isEmpty || statementId.contains('/')) {
      throw ArgumentError.value(
        statementId,
        'statementId',
        'A personal statement ID is required.',
      );
    }
    if (estimateId.trim().isEmpty || estimateId.contains('/')) {
      throw ArgumentError.value(
        estimateId,
        'estimateId',
        'A personal estimate ID is required.',
      );
    }
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(
        reason,
        'reason',
        'A correction reason is required.',
      );
    }
    _validateIdempotencyKey(idempotencyKey);
    final path =
        'api/v1/shift-pay/personal-statements/${Uri.encodeComponent(statementId)}/corrections';
    final json = await _post(
      path,
      body: {
        'estimate_id': estimateId,
        'reason': reason.trim(),
      },
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return _mapData(json, 'Invalid personal statement correction response.');
  }

  /// Lists recent immutable calculation snapshots owned by the signed-in user.
  Future<List<Map<String, dynamic>>> listShiftPayCalculationSnapshots({
    int limit = 50,
  }) async {
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be between 1 and 100.');
    }
    final json = await _get('api/v1/shift-pay/snapshots', query: {'limit': '$limit'});
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid calculation snapshot item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Reads direct immutable correction links touching an owned snapshot.
  Future<List<Map<String, dynamic>>> listShiftPayCalculationCorrections(
    String snapshotId, {
    int limit = 50,
  }) async {
    if (snapshotId.trim().isEmpty || snapshotId.contains('/')) {
      throw ArgumentError.value(snapshotId, 'snapshotId', 'A snapshot ID is required.');
    }
    if (limit < 1 || limit > 100) {
      throw ArgumentError.value(limit, 'limit', 'Must be between 1 and 100.');
    }
    final json = await _get(
      'api/v1/shift-pay/snapshots/${Uri.encodeComponent(snapshotId)}/corrections',
      query: {'limit': '$limit'},
    );
    final data = json['data'];
    if (data is! List) return const [];
    return List.unmodifiable(data.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid calculation correction item.');
      }
      return Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }));
  }

  /// Issues an immutable, server-calculated monthly statement.
  Future<Map<String, dynamic>> issueMonthlyStatement({
    required String organizationId,
    required String employeeId,
    required String period,
    required String idempotencyKey,
  }) async {
    _validateIdempotencyKey(idempotencyKey);
    final json = await _post(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay/statements',
      body: {
        'employee_id': employeeId,
        'period': period,
      },
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return _mapData(json, 'Invalid issued monthly statement response.');
  }

  Future<Map<String, dynamic>> getMonthlyStatement({
    required String organizationId,
    required String statementId,
  }) async {
    final json = await _get(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay/statements/${Uri.encodeComponent(statementId)}',
    );
    return _mapData(json, 'Invalid monthly statement detail response.');
  }

  /// Issues a new immutable version linked to the prior statement.
  Future<Map<String, dynamic>> correctMonthlyStatement({
    required String organizationId,
    required String statementId,
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'A correction reason is required.');
    }
    _validateIdempotencyKey(idempotencyKey);
    final json = await _post(
      'api/v1/organizations/${Uri.encodeComponent(organizationId)}/shift-pay/statements/${Uri.encodeComponent(statementId)}/corrections',
      body: {'reason': reason.trim()},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return _mapData(json, 'Invalid corrected monthly statement response.');
  }

  void _validateIdempotencyKey(String value) {
    if (value.trim().isEmpty || value.length > 128) {
      throw ArgumentError.value(value, 'idempotencyKey', 'Must contain 1–128 characters.');
    }
  }

  Map<String, dynamic> _mapData(Map<String, dynamic> json, String message) {
    final data = json['data'];
    if (data is! Map) return <String, dynamic>{};
    return Map<String, dynamic>.unmodifiable(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  Future<Map<String, dynamic>> _put(
    String path, {
    required Map<String, dynamic> body,
    Map<String, String>? headers,
  }) async {
    final base = _baseUri;
    if (base == null) {
      return <String, dynamic>{'data': <dynamic>[]};
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      return <String, dynamic>{'data': <dynamic>[]};
    }
    final requestId = _requestIdProvider();
    final response = await _http.put(
      base.resolve(path),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        ...?headers,
        'X-Request-ID': requestId,
      },
      body: jsonEncode(body),
    );
    final correlationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: const <String, dynamic>{},
      fallback: requestId,
    );
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ShiftTransactionApiException(
        response.statusCode,
        'The server returned an invalid response.',
        correlationId: correlationId,
      );
    }
    if (decoded is! Map) {
      throw ShiftTransactionApiException(
        response.statusCode,
        'The server returned an invalid response.',
        correlationId: correlationId,
      );
    }
    final result = decoded.map((key, value) => MapEntry(key.toString(), value));
    final responseCorrelationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: result,
      fallback: requestId,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ShiftTransactionApiException.fromResponse(
        statusCode: response.statusCode,
        body: result,
        fallbackMessage: 'Unable to link the Schedule to the organization.',
        correlationId: responseCorrelationId,
      );
    }
    return result;
  }

  void close() {
    if (_ownsHttpClient) _http.close();
  }
}

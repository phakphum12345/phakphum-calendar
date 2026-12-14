import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../api/application/api_request_context.dart';
import '../../api/domain/api_contract.dart';

class ConfigurationApiException implements Exception {
  const ConfigurationApiException(this.statusCode, this.code, this.message, {this.requestId});
  final int statusCode;
  final String code;
  final String message;
  final String? requestId;
  @override
  String toString() => 'ConfigurationApiException($statusCode, $code): $message';
}

class ConfigurationDocument {
  ConfigurationDocument({
    required this.scopeType,
    required this.scopeId,
    required this.configKey,
    required this.schemaVersion,
    required this.version,
    required Map<String, Object?>? payload,
    this.id,
    this.effectiveFrom,
    this.effectiveTo,
  }) : payload = payload == null ? null : Map.unmodifiable(
         jsonDecode(jsonEncode(payload)) as Map<String, dynamic>,
       );

  final String? id;
  final String scopeType;
  final String scopeId;
  final String configKey;
  final int schemaVersion;
  final int version;
  final Map<String, Object?>? payload;
  final String? effectiveFrom;
  final String? effectiveTo;

  factory ConfigurationDocument.fromJson(Object? value) {
    final map = _map(value, 'configuration document');
    final raw = map['payload'];
    if (raw != null && raw is! Map) throw const FormatException('Invalid configuration payload.');
    return ConfigurationDocument(
      id: map['id']?.toString(),
      scopeType: _string(map, 'scope_type'),
      scopeId: _string(map, 'scope_id'),
      configKey: _string(map, 'config_key'),
      schemaVersion: _integer(map, 'schema_version'),
      version: _integer(map, 'version'),
      payload: raw == null ? null : _stringMap(raw),
      effectiveFrom: map['effective_from']?.toString(),
      effectiveTo: map['effective_to']?.toString(),
    );
  }
}

class ConfigurationDocumentRevision {
  ConfigurationDocumentRevision({
    required this.version,
    required this.schemaVersion,
    required Map<String, Object?> payload,
    required this.actorUserId,
    required this.createdAt,
    Map<String, Object?>? previousPayload,
    this.effectiveFrom,
    this.effectiveTo,
  }) : payload = Map.unmodifiable(jsonDecode(jsonEncode(payload)) as Map<String, dynamic>),
       previousPayload = previousPayload == null ? null : Map.unmodifiable(
         jsonDecode(jsonEncode(previousPayload)) as Map<String, dynamic>,
       );

  final int version;
  final int schemaVersion;
  final Map<String, Object?> payload;
  final Map<String, Object?>? previousPayload;
  final String actorUserId;
  final String createdAt;
  final String? effectiveFrom;
  final String? effectiveTo;

  factory ConfigurationDocumentRevision.fromJson(Object? value) {
    final map = _map(value, 'configuration revision');
    final raw = map['payload'];
    final previous = map['previous_payload'];
    if (raw is! Map || (previous != null && previous is! Map)) {
      throw const FormatException('Invalid configuration revision payload.');
    }
    return ConfigurationDocumentRevision(
      version: _integer(map, 'version'),
      schemaVersion: _integer(map, 'schema_version'),
      payload: _stringMap(raw),
      previousPayload: previous == null ? null : _stringMap(previous),
      actorUserId: _string(map, 'actor_user_id'),
      createdAt: _string(map, 'created_at'),
      effectiveFrom: map['effective_from']?.toString(),
      effectiveTo: map['effective_to']?.toString(),
    );
  }
}

/// Authenticated client for versioned personal and organization configuration.
/// Writes use server-side compare-and-swap; ambiguous transport failures are never retried.
class ConfigurationDocumentApiClient {
  ConfigurationDocumentApiClient({
    required String baseUrl,
    required this.idTokenProvider,
    http.Client? httpClient,
  }) : _baseUri = _normalize(baseUrl),
       _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final Uri? _baseUri;
  final Future<String?> Function() idTokenProvider;
  final http.Client _http;
  final bool _ownsClient;
  bool get isConfigured => _baseUri != null;

  static Uri? _normalize(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(value, 'baseUrl', 'Must be an absolute HTTP(S) URL.');
    }
    final local = uri.scheme == 'http' && {'localhost', '127.0.0.1', '::1'}.contains(uri.host);
    if (uri.scheme != 'https' && !local) {
      throw ArgumentError.value(value, 'baseUrl', 'Must use HTTPS except loopback development.');
    }
    return uri.replace(path: uri.path.endsWith('/') ? uri.path : '${uri.path}/');
  }

  Future<ConfigurationDocument> personal(String key) async =>
      _document(await _request('GET', ['configuration', _key(key)]));

  Future<ConfigurationDocument> savePersonal({
    required String configKey,
    required int expectedVersion,
    required Map<String, Object?> payload,
    int schemaVersion = 1,
    String? effectiveFrom,
    String? effectiveTo,
  }) async => _document(await _request('PUT', ['configuration', _key(configKey)],
    body: _body(expectedVersion, payload, schemaVersion, effectiveFrom, effectiveTo)));

  Future<ConfigurationDocument> organization({
    required String organizationId,
    required String configKey,
  }) async => _document(await _request('GET', [
    'organizations', _segment(organizationId), 'configuration', _key(configKey),
  ]));

  Future<ConfigurationDocument> saveOrganization({
    required String organizationId,
    required String configKey,
    required int expectedVersion,
    required Map<String, Object?> payload,
    int schemaVersion = 1,
    String? effectiveFrom,
    String? effectiveTo,
  }) async => _document(await _request('PUT', [
    'organizations', _segment(organizationId), 'configuration', _key(configKey),
  ], body: _body(expectedVersion, payload, schemaVersion, effectiveFrom, effectiveTo)));

  Future<List<ConfigurationDocumentRevision>> personalRevisions(String key) async =>
      _revisionList(await _request('GET', ['configuration', _key(key), 'revisions']));

  Future<List<ConfigurationDocumentRevision>> organizationRevisions({
    required String organizationId,
    required String configKey,
  }) async => _revisionList(await _request('GET', [
    'organizations', _segment(organizationId), 'configuration', _key(configKey), 'revisions',
  ]));

  Map<String, dynamic> _body(int version, Map<String, Object?> payload, int schema,
      String? from, String? to) {
    if (version < 0) throw ArgumentError.value(version, 'expectedVersion');
    if (schema < 1 || schema > 65535) throw ArgumentError.value(schema, 'schemaVersion');
    jsonEncode(payload); // Reject non-JSON values before any network request.
    return {
      'expected_version': version,
      'schema_version': schema,
      'payload': payload,
      if (from case final effectiveFrom?) 'effective_from': effectiveFrom,
      if (to case final effectiveTo?) 'effective_to': effectiveTo,
    };
  }

  Future<Map<String, dynamic>> _request(String method, List<String> path,
      {Map<String, dynamic>? body}) async {
    final base = _baseUri;
    if (base == null) {
      throw const ConfigurationApiException(0, 'api_not_configured',
        'ยังไม่ได้ตั้งค่า ORGANIZATION_API_BASE_URL');
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const ConfigurationApiException(401, 'google_auth_required',
        'กรุณาเข้าสู่ระบบ Google อีกครั้ง');
    }
    final uri = base.replace(path: '${base.path}api/v1/${path.join('/')}');
    final requestId = ApiRequestContext.newRequestId();
    final request = http.Request(method, uri)..headers.addAll({
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'X-Request-ID': requestId,
    });
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      final streamed = await _http.send(request).timeout(const Duration(seconds: 30));
      response = await http.Response.fromStream(streamed).timeout(const Duration(seconds: 30));
    } on Exception {
      throw ConfigurationApiException(0, 'network_error',
        'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้', requestId: requestId);
    }
    Map<String, dynamic> decoded;
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is! Map) throw const FormatException();
      decoded = value.map((key, value) => MapEntry(key.toString(), value));
    } on FormatException {
      throw ConfigurationApiException(response.statusCode, 'invalid_server_response',
        'เซิร์ฟเวอร์ตอบกลับข้อมูลที่อ่านไม่ได้', requestId: requestId);
    }
    final correlation = ApiRequestContext.correlationId(
      responseHeaders: response.headers, responseBody: decoded, fallback: requestId);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = ApiError.fromJson(decoded['error'],
        fallbackMessage: decoded['message']?.toString() ?? 'ไม่สามารถดำเนินการได้');
      throw ConfigurationApiException(response.statusCode, error.code, error.message,
        requestId: correlation);
    }
    return decoded;
  }

  ConfigurationDocument _document(Map<String, dynamic> response) =>
      ConfigurationDocument.fromJson(response['data']);

  List<ConfigurationDocumentRevision> _revisionList(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid configuration revision list.');
    return List.unmodifiable(data.map(ConfigurationDocumentRevision.fromJson));
  }

  String _key(String value) {
    final key = value.trim();
    if (key.isEmpty || key.length > 160 ||
        !RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(key)) {
      throw ArgumentError.value(value, 'configKey', 'Invalid configuration key.');
    }
    return _segment(key);
  }

  String _segment(String value) {
    if (value.trim().isEmpty) throw ArgumentError.value(value, 'pathSegment');
    return Uri.encodeComponent(value.trim());
  }

  void close() {
    if (_ownsClient) _http.close();
  }
}

Map<String, Object?> _map(Object? value, String label) {
  if (value is! Map) throw FormatException('Invalid $label response.');
  return value.map((key, item) => MapEntry(key.toString(), item));
}
Map<String, Object?> _stringMap(Object value) =>
    (value as Map).map((key, item) => MapEntry(key.toString(), item));
String _string(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value == null || value.toString().trim().isEmpty) {
    throw FormatException('Missing configuration field: $key.');
  }
  return value.toString();
}
int _integer(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is int) return value;
  if (value is num && value == value.toInt()) return value.toInt();
  throw FormatException('Invalid configuration field: $key.');
}

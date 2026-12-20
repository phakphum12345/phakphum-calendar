import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../api/application/api_request_context.dart';
import '../../api/domain/api_contract.dart';

class DocumentationApiException implements Exception {
  const DocumentationApiException(
    this.statusCode,
    this.code,
    this.message, {
    this.details = const <String, Object?>{},
    this.requestId,
  });

  final int statusCode;
  final String code;
  final String message;
  final Map<String, Object?> details;
  final String? requestId;

  @override
  String toString() => 'DocumentationApiException($statusCode, $code): $message';
}

/// Authenticated API client for the scoped Markdown documentation library.
class DocumentationApiClient {
  DocumentationApiClient({
    required String baseUrl,
    required this.idTokenProvider,
    http.Client? httpClient,
  }) : _baseUri = _normalizeBaseUri(baseUrl),
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  final Uri? _baseUri;
  final Future<String?> Function() idTokenProvider;
  final http.Client _http;
  final bool _ownsHttpClient;

  bool get isConfigured => _baseUri != null;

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
    return parsed.replace(
      path: parsed.path.endsWith('/') ? parsed.path : '${parsed.path}/',
    );
  }

  String _newKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(18, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final base = _baseUri;
    if (base == null) {
      throw const DocumentationApiException(
        0,
        'api_not_configured',
        'ยังไม่ได้ตั้งค่า ORGANIZATION_API_BASE_URL',
      );
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const DocumentationApiException(
        401,
        'google_auth_required',
        'กรุณาเข้าสู่ระบบ Google อีกครั้ง',
      );
    }
    final uri = base.replace(
      path: '${base.path}api/v1/$path',
      queryParameters: query,
    );
    final requestId = ApiRequestContext.newRequestId();
    final request = http.Request(method, uri)
      ..headers.addAll({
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
      final streamed = await _http.send(request).timeout(
        const Duration(seconds: 30),
      );
      response = await http.Response.fromStream(streamed).timeout(
        const Duration(seconds: 30),
      );
    } on Exception {
      // A transport failure can happen after the server has accepted a write.
      // Preserve the request ID for diagnostics; never retry this request here.
      throw DocumentationApiException(
        0,
        'network_error',
        'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้',
        requestId: requestId,
      );
    }
    Map<String, dynamic> decoded;
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is! Map) throw const FormatException('Expected a JSON object.');
      decoded = value.map((key, value) => MapEntry(key.toString(), value));
    } on FormatException {
      throw DocumentationApiException(
        response.statusCode,
        'invalid_server_response',
        'เซิร์ฟเวอร์ตอบกลับข้อมูลที่อ่านไม่ได้',
        requestId: ApiRequestContext.correlationId(
          responseHeaders: response.headers,
          responseBody: const <String, dynamic>{},
          fallback: requestId,
        ),
      );
    }
    final correlationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: decoded,
      fallback: requestId,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = ApiError.fromJson(
        decoded['error'],
        fallbackMessage: decoded['message']?.toString() ??
            'ไม่สามารถดำเนินการได้',
      );
      final detailValues = <String, Object?>{...error.details};
      if (decoded.containsKey('current_revision')) {
        detailValues['current_revision'] = decoded['current_revision'];
      }
      throw DocumentationApiException(
        response.statusCode,
        error.code,
        error.message,
        details: Map<String, Object?>.unmodifiable(detailValues),
        requestId: correlationId,
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> organizations() async {
    final response = await _request('GET', 'organizations');
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid organization list.');
    return List.unmodifiable(data.whereType<Map>().map(
      (item) => Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      ),
    ));
  }

  Future<List<Map<String, dynamic>>> documents({
    String scope = 'personal',
    String? organizationId,
    String? folderPath,
    String? query,
  }) async {
    final parameters = <String, String>{'scope': scope};
    if (scope == 'organization' && organizationId != null) {
      parameters['organization_id'] = organizationId;
    }
    if (folderPath != null && folderPath.isNotEmpty) {
      parameters['folder_path'] = folderPath;
    }
    if (query != null && query.trim().isNotEmpty) {
      parameters['q'] = query.trim();
    }
    final response = await _request('GET', 'documentation', query: parameters);
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid documentation list.');
    return List.unmodifiable(data.whereType<Map>().map(
      (item) => Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      ),
    ));
  }

  Future<List<Map<String, dynamic>>> folders({
    String scope = 'personal',
    String? organizationId,
  }) async {
    final parameters = <String, String>{'scope': scope, 'per_page': '500'};
    if (scope == 'organization' && organizationId != null) {
      parameters['organization_id'] = organizationId;
    }
    final response = await _request('GET', 'documentation/folders', query: parameters);
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid documentation folder list.');
    return List.unmodifiable(data.whereType<Map>().map(
      (item) => Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      ),
    ));
  }

  Future<Map<String, dynamic>> folderTree({
    String scope = 'personal',
    String? organizationId,
    String? parentId,
    String? query,
  }) async {
    final parameters = <String, String>{'scope': scope, 'per_page': '100'};
    if (scope == 'organization' && organizationId != null) {
      parameters['organization_id'] = organizationId;
    }
    if (parentId != null) parameters['parent_id'] = parentId;
    if (query != null && query.trim().isNotEmpty) parameters['q'] = query.trim();
    final response = await _request('GET', 'documentation/tree', query: parameters);
    return _mapData(response);
  }

  Future<Map<String, dynamic>> createFolder({
    required String name,
    String? parentId,
    String scope = 'personal',
    String? organizationId,
  }) async {
    final response = await _request('POST', 'documentation/folders', body: {
      'scope': scope,
      'organization_id': ?organizationId,
      'parent_id': ?parentId,
      'name': name,
      'idempotency_key': _newKey(),
    });
    return _mapData(response);
  }

  Future<Map<String, dynamic>> updateFolder({
    required String id,
    required int expectedVersion,
    required String name,
    required String? parentId,
  }) async {
    final response = await _request('PATCH', 'documentation/folders/$id', body: {
      'expected_version': expectedVersion,
      'name': name,
      'parent_id': parentId,
      'idempotency_key': _newKey(),
    });
    return _mapData(response);
  }

  Future<void> deleteFolder({
    required String id,
    required int expectedVersion,
  }) async {
    await _request('DELETE', 'documentation/folders/$id', body: {
      'expected_version': expectedVersion,
      'idempotency_key': _newKey(),
    });
  }

  Future<List<Map<String, dynamic>>> folderActivity(String id) async {
    final response = await _request('GET', 'documentation/folders/$id/activity');
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid documentation folder activity list.');
    return List.unmodifiable(data.whereType<Map>().map(
      (item) => Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      ),
    ));
  }

  Future<Map<String, dynamic>> exportBackup({
    String scope = 'personal',
    String? organizationId,
  }) async {
    final parameters = <String, String>{'scope': scope};
    if (scope == 'organization' && organizationId != null) {
      parameters['organization_id'] = organizationId;
    }
    final response = await _request(
      'GET',
      'documentation/backup/export',
      query: parameters,
    );
    return _mapData(response);
  }

  Future<Map<String, dynamic>> previewBackup({
    required Map<String, dynamic> backup,
  }) async {
    final manifest = backup['manifest'];
    final payload = backup['payload'];
    if (manifest is! Map || payload is! Map) {
      throw const FormatException('Invalid documentation backup file.');
    }
    final response = await _request(
      'POST',
      'documentation/backup/preview',
      body: {
        'manifest': manifest,
        'payload': payload,
        'idempotency_key': _newKey(),
      },
    );
    return _mapData(response);
  }

  Future<Map<String, dynamic>> restoreBackup({
    required Map<String, dynamic> backup,
  }) async {
    final manifest = backup['manifest'];
    final payload = backup['payload'];
    if (manifest is! Map || payload is! Map) {
      throw const FormatException('Invalid documentation backup file.');
    }
    final response = await _request('POST', 'documentation/backup/restore', body: {
      'manifest': manifest,
      'payload': payload,
      'idempotency_key': _newKey(),
    });
    return _mapData(response);
  }

  Future<Map<String, dynamic>> document(String id) async {
    final response = await _request('GET', 'documentation/$id');
    return _mapData(response);
  }

  Future<Map<String, dynamic>> create({
    required String title,
    required String filename,
    required String content,
    String folderPath = '',
    String scope = 'personal',
    String? organizationId,
  }) async {
    final response = await _request('POST', 'documentation', body: {
      'scope': scope,
      'organization_id': ?organizationId,
      'folder_path': folderPath,
      'title': title,
      'filename': filename,
      'content': content,
      'idempotency_key': _newKey(),
    });
    return _mapData(response);
  }

  Future<Map<String, dynamic>> update({
    required String id,
    required String expectedRevision,
    required String content,
    String? title,
  }) async {
    final response = await _request('PUT', 'documentation/$id', body: {
      'expected_revision': expectedRevision,
      'content': content,
      'idempotency_key': _newKey(),
      'change_note': 'Edited in app',
      'title': ?title,
    });
    return _mapData(response);
  }

  Future<List<Map<String, dynamic>>> revisions(String id) async {
    final response = await _request('GET', 'documentation/$id/revisions');
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid revision list.');
    return List.unmodifiable(data.whereType<Map>().map(
      (item) => Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      ),
    ));
  }

  Future<List<Map<String, dynamic>>> activity(String id) async {
    final response = await _request('GET', 'documentation/$id/activity');
    final data = response['data'];
    if (data is! List) throw const FormatException('Invalid documentation activity list.');
    return List.unmodifiable(data.whereType<Map>().map(
      (item) => Map<String, dynamic>.unmodifiable(
        item.map((key, value) => MapEntry(key.toString(), value)),
      ),
    ));
  }

  Future<Map<String, dynamic>> restore({
    required String id,
    required String expectedRevision,
    required String targetRevisionId,
  }) async {
    final response = await _request('POST', 'documentation/$id/restore', body: {
      'expected_revision': expectedRevision,
      'target_revision_id': targetRevisionId,
      'idempotency_key': _newKey(),
    });
    return _mapData(response);
  }

  Future<void> delete({
    required String id,
    required String expectedRevision,
  }) async {
    await _request('DELETE', 'documentation/$id', body: {
      'expected_revision': expectedRevision,
    });
  }

  Map<String, dynamic> _mapData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! Map) throw const FormatException('Invalid documentation response.');
    return Map<String, dynamic>.unmodifiable(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  void close() {
    if (_ownsHttpClient) _http.close();
  }
}

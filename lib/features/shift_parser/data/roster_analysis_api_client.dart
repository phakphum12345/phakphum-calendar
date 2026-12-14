import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../api/application/api_request_context.dart';

class RosterAnalysisApiException implements Exception {
  const RosterAnalysisApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.requestId,
  });

  final int statusCode;
  final String code;
  final String message;
  final String? requestId;

  @override
  String toString() => 'RosterAnalysisApiException($statusCode, $code): $message';
}

/// Source-evidence response from the private Python analyzer, delivered only
/// through the authenticated Laravel API. The raw map is retained so new
/// evidence fields are not discarded by an older Flutter client.
class RosterSourceAnalysis {
  const RosterSourceAnalysis({
    required this.schemaVersion,
    required this.source,
    required this.evidence,
    required this.processing,
    required this.requestId,
  });

  final String schemaVersion;
  final Map<String, dynamic> source;
  final Map<String, dynamic> evidence;
  final Map<String, dynamic> processing;
  final String? requestId;

  factory RosterSourceAnalysis.fromJson(Map<String, dynamic> json) {
    final source = json['source'];
    final processing = json['processing'];
    if (json['schema_version'] is! String ||
        source is! Map ||
        processing is! Map) {
      throw const FormatException('Invalid roster analysis response envelope.');
    }
    final evidenceKey = json.containsKey('workbook') ? 'workbook' : 'ocr';
    final evidence = json[evidenceKey];
    if (evidence is! Map) {
      throw const FormatException('Roster analysis response has no evidence payload.');
    }
    return RosterSourceAnalysis(
      schemaVersion: json['schema_version'] as String,
      source: _stringMap(source),
      evidence: _stringMap(evidence),
      processing: _stringMap(processing),
      requestId: json['request_id']?.toString(),
    );
  }

  static Map<String, dynamic> _stringMap(Map value) => value.map(
    (key, value) => MapEntry(key.toString(), value),
  );

  bool get isWorkbook => evidence.containsKey('sheets');
  bool get isImage => evidence.containsKey('tokens') || evidence.containsKey('lines');
}

class RosterAnalysisApiClient {
  RosterAnalysisApiClient({
    required String baseUrl,
    required this.idTokenProvider,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 50),
    this.maxUploadBytes = 20 * 1024 * 1024,
  }) : _baseUri = _normalizeBaseUri(baseUrl),
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  final Uri? _baseUri;
  final Future<String?> Function() idTokenProvider;
  final http.Client _http;
  final bool _ownsHttpClient;
  final Duration timeout;
  final int maxUploadBytes;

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

  Future<RosterSourceAnalysis> inspectWorkbook({
    required List<int> bytes,
    required String filename,
  }) => _inspect(
    bytes: bytes,
    filename: filename,
    endpoint: 'workbooks',
    allowedExtensions: const {'.xlsx', '.xlsm'},
  );

  Future<RosterSourceAnalysis> inspectImage({
    required List<int> bytes,
    required String filename,
  }) => _inspect(
    bytes: bytes,
    filename: filename,
    endpoint: 'images',
    allowedExtensions: const {'.jpg', '.jpeg', '.png', '.webp', '.tif', '.tiff'},
  );

  Future<RosterSourceAnalysis> _inspect({
    required List<int> bytes,
    required String filename,
    required String endpoint,
    required Set<String> allowedExtensions,
  }) async {
    if (bytes.isEmpty) {
      throw const RosterAnalysisApiException(
        statusCode: 400,
        code: 'empty_upload',
        message: 'ไฟล์ไม่มีข้อมูล',
      );
    }
    if (bytes.length > maxUploadBytes) {
      throw const RosterAnalysisApiException(
        statusCode: 413,
        code: 'upload_too_large',
        message: 'ไฟล์มีขนาดเกินกำหนด',
      );
    }
    final normalizedName = filename.replaceAll('\\\\', '/').split('/').last;
    final dot = normalizedName.lastIndexOf('.');
    final extension = dot < 0 ? '' : normalizedName.substring(dot).toLowerCase();
    if (!allowedExtensions.contains(extension)) {
      throw const RosterAnalysisApiException(
        statusCode: 415,
        code: 'unsupported_file_type',
        message: 'ชนิดไฟล์นี้ยังไม่รองรับ',
      );
    }

    final base = _baseUri;
    if (base == null) {
      throw const RosterAnalysisApiException(
        statusCode: 0,
        code: 'api_not_configured',
        message: 'ยังไม่ได้ตั้งค่า ORGANIZATION_API_BASE_URL',
      );
    }
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const RosterAnalysisApiException(
        statusCode: 401,
        code: 'google_auth_required',
        message: 'กรุณาเข้าสู่ระบบ Google อีกครั้ง',
      );
    }

    final requestId = ApiRequestContext.newRequestId();
    final uri = base.replace(
      path: '${base.path}api/v1/roster-analysis/$endpoint',
    );
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll({
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
        'X-Request-ID': requestId,
      })
      ..files.add(http.MultipartFile.fromBytes(
        'upload',
        bytes,
        filename: normalizedName,
      ));

    final http.Response response;
    try {
      final streamed = await _http.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on Exception {
      throw RosterAnalysisApiException(
        statusCode: 0,
        code: 'network_error',
        message: 'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์วิเคราะห์ตารางเวรได้',
        requestId: requestId,
      );
    }

    Map<String, dynamic> decoded;
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      if (value is! Map) throw const FormatException('Expected JSON object.');
      decoded = value.map((key, value) => MapEntry(key.toString(), value));
    } on FormatException {
      throw RosterAnalysisApiException(
        statusCode: response.statusCode,
        code: 'invalid_server_response',
        message: 'เซิร์ฟเวอร์ตอบกลับข้อมูลที่อ่านไม่ได้',
        requestId: requestId,
      );
    }

    final correlationId = ApiRequestContext.correlationId(
      responseHeaders: response.headers,
      responseBody: decoded,
      fallback: requestId,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded['error'];
      final errorMap = error is Map
          ? error.map((key, value) => MapEntry(key.toString(), value))
          : const <String, dynamic>{};
      throw RosterAnalysisApiException(
        statusCode: response.statusCode,
        code: errorMap['code']?.toString() ?? 'roster_analysis_failed',
        message: errorMap['message']?.toString() ?? 'ไม่สามารถวิเคราะห์ไฟล์ได้',
        requestId: correlationId,
      );
    }

    try {
      return RosterSourceAnalysis.fromJson(decoded);
    } on FormatException {
      throw RosterAnalysisApiException(
        statusCode: 502,
        code: 'invalid_roster_analysis_response',
        message: 'ผลวิเคราะห์จากเซิร์ฟเวอร์ไม่ครบถ้วน',
        requestId: correlationId,
      );
    }
  }

  void close() {
    if (_ownsHttpClient) _http.close();
  }
}

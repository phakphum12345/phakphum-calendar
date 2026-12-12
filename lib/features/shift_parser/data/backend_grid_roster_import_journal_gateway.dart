import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:http/http.dart' as http;

import '../../api/application/api_request_context.dart';
import '../../api/domain/api_contract.dart';
import '../../../domain/entities/schedule.dart';
import '../../schedule/data/schedule_json_codec.dart';
import '../domain/grid_roster_import_provenance.dart';
import 'grid_roster_bundle_journal.dart';
import 'grid_roster_import_provenance_json_codec.dart';

/// Remote append-only journal contract used alongside the local two-slot
/// journal. Implementations must fail closed when the backend is configured.
abstract interface class GridRosterImportJournalGateway {
  /// Lists all Schedule IDs with journals owned by the authenticated account.
  Future<List<String>> discoverScheduleIds();

  Future<void> appendPrepared({
    required String scheduleId,
    required GridRosterImportProvenance provenance,
  });

  Future<void> appendCommitted({
    required Schedule schedule,
    required GridRosterImportProvenance provenance,
  });

  Future<GridRosterBundleJournalSnapshot?> recover(String scheduleId);
}

abstract interface class GridRosterImportJournalCandidateGateway {
  /// Returns every validated committed candidate, oldest first.
  Future<List<GridRosterBundleJournalSnapshot>> recoverCandidates(
    String scheduleId,
  );
}

/// Authenticated Laravel gateway for cross-device Grid import recovery.
class BackendGridRosterImportJournalGateway
    implements
        GridRosterImportJournalGateway,
        GridRosterImportJournalCandidateGateway {
  BackendGridRosterImportJournalGateway({
    required String baseUrl,
    required this.idTokenProvider,
    http.Client? httpClient,
    String Function()? requestIdProvider,
    this.scheduleCodec = const ScheduleJsonCodec(),
    this.provenanceCodec = const GridRosterImportProvenanceJsonCodec(),
  }) : _baseUri = _normalizeBaseUri(baseUrl),
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       requestIdProvider = requestIdProvider ?? ApiRequestContext.newRequestId;

  final Uri _baseUri;
  final Future<String?> Function() idTokenProvider;
  final http.Client _http;
  final bool _ownsHttpClient;
  final String Function() requestIdProvider;
  final ScheduleJsonCodec scheduleCodec;
  final GridRosterImportProvenanceJsonCodec provenanceCodec;

  static Uri _normalizeBaseUri(String value) {
    final parsed = Uri.tryParse(value.trim());
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      throw ArgumentError.value(value, 'baseUrl', 'An absolute HTTP(S) URL is required.');
    }
    final localHttp = parsed.scheme == 'http' &&
        {'localhost', '127.0.0.1', '::1'}.contains(parsed.host);
    if (parsed.scheme != 'https' && !localHttp) {
      throw ArgumentError.value(value, 'baseUrl', 'HTTPS is required outside loopback.');
    }
    return parsed.replace(
      path: parsed.path.endsWith('/') ? parsed.path : '${parsed.path}/',
    );
  }

  @override
  Future<List<String>> discoverScheduleIds() async {
    final response = await _request('GET', 'api/v1/schedules/import-journals');
    final data = response['data'];
    if (data is! List) {
      throw const FormatException(
        'The backend journal discovery response is missing its data list.',
      );
    }
    final ids = <String>{};
    for (final value in data) {
      if (value is! String || value.trim().isEmpty || value.length > 128 || value.contains('/')) {
        throw const FormatException(
          'The backend returned an invalid Schedule ID in journal discovery.',
        );
      }
      ids.add(value);
    }
    return ids.toList()..sort();
  }

  @override
  Future<void> appendPrepared({
    required String scheduleId,
    required GridRosterImportProvenance provenance,
  }) async {
    if (provenance.targetScheduleId != scheduleId ||
        provenance.lifecycle != GridRosterImportLifecycle.prepared) {
      throw const FormatException('PREPARED provenance does not match the target Schedule.');
    }
    await _request(
      'POST',
      _journalPath(scheduleId),
      body: _stagePayload(provenance),
    );
  }

  @override
  Future<void> appendCommitted({
    required Schedule schedule,
    required GridRosterImportProvenance provenance,
  }) async {
    if (provenance.targetScheduleId != schedule.id ||
        provenance.lifecycle != GridRosterImportLifecycle.committed ||
        provenance.acceptedScheduleFingerprint == null) {
      throw const FormatException('COMMITTED provenance does not match the Schedule.');
    }
    final scheduleEnvelope = jsonDecode(scheduleCodec.encode(schedule));
    await _request(
      'POST',
      _journalPath(schedule.id),
      body: {
        ..._stagePayload(provenance),
        'accepted_schedule_fingerprint':
            _rawFingerprint(provenance.acceptedScheduleFingerprint!),
        'schedule': scheduleEnvelope,
      },
    );
  }

  @override
  Future<GridRosterBundleJournalSnapshot?> recover(String scheduleId) async {
    final candidates = await recoverCandidates(scheduleId);
    return candidates.isEmpty ? null : candidates.last;
  }

  @override
  Future<List<GridRosterBundleJournalSnapshot>> recoverCandidates(
    String scheduleId,
  ) async {
    final response = await _request('GET', _journalPath(scheduleId));
    final records = response['data'];
    if (records is! List) {
      throw const FormatException('The backend journal response is missing its data list.');
    }

    final committedRecords = <Map<String, dynamic>>[];
    for (final entry in records) {
      if (entry is! Map) {
        throw const FormatException('The backend returned an invalid journal record.');
      }
      final record = Map<String, dynamic>.from(entry);
      if (record['schedule_id'] == scheduleId &&
          record['lifecycle'] == 'committed') {
        if (DateTime.tryParse(record['created_at']?.toString() ?? '') == null) {
          throw const FormatException('The backend journal record is missing a valid created_at timestamp.');
        }
        committedRecords.add(record);
      }
    }
    committedRecords.sort((left, right) {
      final leftTime = DateTime.parse(left['created_at'].toString());
      final rightTime = DateTime.parse(right['created_at'].toString());
      final timeOrder = leftTime.compareTo(rightTime);
      if (timeOrder != 0) return timeOrder;
      final leftId = int.tryParse(left['id']?.toString() ?? '') ?? -1;
      final rightId = int.tryParse(right['id']?.toString() ?? '') ?? -1;
      final idOrder = leftId.compareTo(rightId);
      if (idOrder != 0) return idOrder;
      return (left['import_run_id']?.toString() ?? '').compareTo(
        right['import_run_id']?.toString() ?? '',
      );
    });

    final candidates = <GridRosterBundleJournalSnapshot>[];
    for (final record in committedRecords) {
      if (record['schedule'] is! Map || record['provenance'] is! Map) {
        throw const FormatException('A committed backend journal record is incomplete.');
      }
      final provenancePayload = <String, Object?>{
        'format': GridRosterImportProvenance.format,
        'version': GridRosterImportProvenance.schemaVersion,
        'provenance': Map<String, Object?>.from(record['provenance'] as Map),
      };
      final provenance = provenanceCodec.decode(jsonEncode(provenancePayload));
      final schedule = scheduleCodec.decode(jsonEncode(record['schedule']));
      if (schedule.id != scheduleId ||
          provenance.targetScheduleId != scheduleId ||
          provenance.lifecycle != GridRosterImportLifecycle.committed ||
          provenance.importRunId != record['import_run_id'] ||
          provenance.targetScheduleRevision != record['base_revision'] ||
          provenance.sourceFingerprint !=
              'sha256:${record['source_fingerprint']}' ||
          provenance.acceptedScheduleFingerprint == null ||
          _rawFingerprint(provenance.acceptedScheduleFingerprint!) !=
              record['accepted_schedule_fingerprint']) {
        throw const FormatException('The backend returned inconsistent committed journal data.');
      }
      final actualScheduleFingerprint =
          'sha256:${sha256.convert(utf8.encode(scheduleCodec.encode(schedule)))}';
      if (actualScheduleFingerprint != provenance.acceptedScheduleFingerprint) {
        throw const FormatException('The committed journal Schedule fingerprint is invalid.');
      }
      final journaledAtUtc = DateTime.parse(
        record['created_at'].toString(),
      ).toUtc();
      candidates.add(
        GridRosterBundleJournalSnapshot(
          schedule: schedule,
          provenance: provenance,
          generation:
              int.tryParse(record['id']?.toString() ?? '') ?? candidates.length + 1,
          journaledAtUtc: journaledAtUtc,
        ),
      );
    }

    candidates.sort((left, right) {
      final timeOrder = left.journaledAtUtc!.compareTo(
        right.journaledAtUtc!,
      );
      if (timeOrder != 0) return timeOrder;
      return left.generation.compareTo(right.generation);
    });
    return List.unmodifiable(candidates);
  }

  Map<String, Object?> _stagePayload(GridRosterImportProvenance provenance) {
    final envelope = jsonDecode(provenanceCodec.encode(provenance)) as Map;
    final payload = Map<String, Object?>.from(envelope['provenance'] as Map);
    return {
      'import_run_id': provenance.importRunId,
      'lifecycle': provenance.lifecycle.name,
      'base_revision': provenance.targetScheduleRevision,
      'source_fingerprint': _rawFingerprint(provenance.sourceFingerprint),
      'provenance': payload,
    };
  }

  String _rawFingerprint(String value) {
    final raw = value.startsWith('sha256:') ? value.substring(7) : value;
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(raw)) {
      throw FormatException('Expected a SHA-256 fingerprint, got "$value".');
    }
    return raw;
  }

  String _journalPath(String scheduleId) {
    if (scheduleId.trim().isEmpty || scheduleId.length > 128 || scheduleId.contains('/')) {
      throw ArgumentError.value(scheduleId, 'scheduleId', 'A valid Schedule ID is required.');
    }
    return 'api/v1/schedules/${Uri.encodeComponent(scheduleId)}/import-journals';
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final token = await idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const BackendGridRosterJournalException(
        401,
        'Please sign in with Google again.',
        code: 'unauthenticated',
      );
    }
    final uri = _baseUri.resolve(path);
    final requestId = requestIdProvider();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'X-Request-ID': requestId,
      if (body != null) 'Content-Type': 'application/json',
    };
    final encodedBody = body == null ? null : jsonEncode(body);
    final http.Response response;
    try {
      response = switch (method) {
        'GET' => await _http.get(uri, headers: headers),
        'POST' => await _http.post(uri, headers: headers, body: encodedBody),
        _ => throw StateError('Unsupported HTTP method.'),
      };
    } on Exception {
      // The backend may have accepted an append before the connection failed.
      throw BackendGridRosterJournalException(
        0,
        'Unable to connect to the server.',
        code: 'network_error',
        correlationId: requestId,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw BackendGridRosterJournalException(
        response.statusCode,
        'The backend returned an invalid journal response.',
        code: 'invalid_response',
        correlationId: ApiRequestContext.correlationId(
          responseHeaders: response.headers,
          responseBody: const <String, dynamic>{},
          fallback: requestId,
        ),
      );
    }
    if (decoded is! Map) {
      throw BackendGridRosterJournalException(
        response.statusCode,
        'The backend returned an invalid journal response.',
        code: 'invalid_response',
        correlationId: ApiRequestContext.correlationId(
          responseHeaders: response.headers,
          responseBody: const <String, dynamic>{},
          fallback: requestId,
        ),
      );
    }
    final result = decoded.map((key, value) => MapEntry(key.toString(), value));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = ApiError.fromJson(
        result['error'],
        fallbackMessage: 'The Grid import journal request failed.',
      );
      throw BackendGridRosterJournalException(
        response.statusCode,
        error.message,
        code: error.code,
        details: error.details,
        correlationId: ApiRequestContext.correlationId(
          responseHeaders: response.headers,
          responseBody: result,
          fallback: requestId,
        ),
      );
    }
    return result;
  }

  void close() {
    if (_ownsHttpClient) _http.close();
  }
}

class BackendGridRosterJournalException implements Exception {
  const BackendGridRosterJournalException(
    this.statusCode,
    this.message, {
    this.code = 'request_failed',
    this.details = const <String, Object?>{},
    this.correlationId,
  });

  final int statusCode;
  final String message;
  final String code;
  final Map<String, Object?> details;
  final String? correlationId;

  @override
  String toString() => 'BackendGridRosterJournalException($statusCode): $message';
}

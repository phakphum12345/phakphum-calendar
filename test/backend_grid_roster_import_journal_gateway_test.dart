import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/schedule/data/schedule_json_codec.dart';
import 'package:phakphum_calendar/features/shift_parser/data/backend_grid_roster_import_journal_gateway.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_import_provenance_json_codec.dart';

const _sourceHash = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

void main() {
  const scheduleCodec = ScheduleJsonCodec();
  const provenanceCodec = GridRosterImportProvenanceJsonCodec();
  final schedule = Schedule(id: 'schedule-1', name: 'November roster');
  final acceptedFingerprint =
      'sha256:${sha256.convert(utf8.encode(scheduleCodec.encode(schedule)))}';
  final prepared = _provenance(
    lifecycle: GridRosterImportLifecycle.prepared,
  );
  final committed = _provenance(
    lifecycle: GridRosterImportLifecycle.committed,
    acceptedScheduleFingerprint: acceptedFingerprint,
  );

  test('discovers unique Schedule IDs from the authenticated owner index', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(jsonEncode({'data': ['schedule-2', 'schedule-1', 'schedule-2']}), 200);
    });
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test/',
      idTokenProvider: () async => 'google-id-token',
      httpClient: client,
    );

    final ids = await gateway.discoverScheduleIds();

    expect(captured.method, 'GET');
    expect(captured.url.path, '/api/v1/schedules/import-journals');
    expect(captured.headers['authorization'], 'Bearer google-id-token');
    expect(ids, ['schedule-1', 'schedule-2']);
  });

  test('rejects malformed owner journal discovery payloads', () async {
    final client = MockClient((_) async => http.Response(
      jsonEncode({'data': ['schedule-1', '', '../other']}),
      200,
    ));
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test/',
      idTokenProvider: () async => 'google-id-token',
      httpClient: client,
    );

    await expectLater(
      gateway.discoverScheduleIds(),
      throwsFormatException,
    );
  });

  test('posts PREPARED and COMMITTED stages using backend fingerprint format', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'data': <String, Object?>{}}), 201);
    });
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test/',
      idTokenProvider: () async => 'google-id-token',
      httpClient: client,
    );

    await gateway.appendPrepared(scheduleId: schedule.id, provenance: prepared);
    await gateway.appendCommitted(schedule: schedule, provenance: committed);

    expect(requests, hasLength(2));
    expect(requests.every((request) => request.method == 'POST'), isTrue);
    expect(requests.every((request) => request.url.path ==
        '/api/v1/schedules/schedule-1/import-journals'), isTrue);
    expect(requests.every((request) =>
        request.headers['authorization'] == 'Bearer google-id-token'), isTrue);

    final preparedBody = jsonDecode(requests.first.body) as Map<String, dynamic>;
    expect(preparedBody['import_run_id'], 'grid-1795520000000000');
    expect(preparedBody['lifecycle'], 'prepared');
    expect(preparedBody['source_fingerprint'], _sourceHash);
    expect(preparedBody['provenance']['sourceFingerprint'], 'sha256:$_sourceHash');
    expect(preparedBody.containsKey('schedule'), isFalse);

    final committedBody = jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(committedBody['lifecycle'], 'committed');
    expect(committedBody['accepted_schedule_fingerprint'],
        acceptedFingerprint.substring('sha256:'.length));
    expect(committedBody['schedule']['format'], ScheduleJsonCodec.format);
    expect(committedBody['schedule']['schedule']['id'], schedule.id);
  });

  test('recovers the newest committed canonical bundle from backend journal', () async {
    final scheduleEnvelope = jsonDecode(scheduleCodec.encode(schedule));
    final provenanceEnvelope = jsonDecode(provenanceCodec.encode(committed)) as Map;
    final provenancePayload = provenanceEnvelope['provenance'];
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      return http.Response(
        jsonEncode({
          'data': [
            {
              'schedule_id': schedule.id,
              'import_run_id': committed.importRunId,
              'lifecycle': 'committed',
              'base_revision': committed.targetScheduleRevision,
              'source_fingerprint': _sourceHash,
              'accepted_schedule_fingerprint':
                  acceptedFingerprint.substring('sha256:'.length),
              'schedule': scheduleEnvelope,
              'provenance': provenancePayload,
              'created_at': '2026-11-25T10:00:00Z',
            },
          ],
        }),
        200,
      );
    });
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: client,
    );

    final recovered = await gateway.recover(schedule.id);

    expect(recovered, isNotNull);
    expect(recovered!.schedule.id, schedule.id);
    expect(recovered.provenance.importRunId, committed.importRunId);
    expect(recovered.provenance.lifecycle, GridRosterImportLifecycle.committed);
    expect(recovered.provenance.acceptedScheduleFingerprint,
        acceptedFingerprint);
  });
  test('breaks equal journal timestamps by monotonically increasing backend record id', () async {
    final newerSchedule = Schedule(id: schedule.id, name: 'December roster');
    final newerFingerprint =
        'sha256:${sha256.convert(utf8.encode(scheduleCodec.encode(newerSchedule)))}';
    final newerProvenance = _provenance(
      lifecycle: GridRosterImportLifecycle.committed,
      acceptedScheduleFingerprint: newerFingerprint,
      runId: 'grid-1795520000000001',
    );
    final scheduleEnvelope = jsonDecode(scheduleCodec.encode(schedule));
    final newerScheduleEnvelope = jsonDecode(
      scheduleCodec.encode(newerSchedule),
    );
    final olderProvenance = jsonDecode(
      provenanceCodec.encode(committed),
    ) as Map;
    final newerProvenanceEnvelope = jsonDecode(
      provenanceCodec.encode(newerProvenance),
    ) as Map;
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'data': [
              {
                'id': 10,
                'schedule_id': schedule.id,
                'import_run_id': committed.importRunId,
                'lifecycle': 'committed',
                'base_revision': committed.targetScheduleRevision,
                'source_fingerprint': _sourceHash,
                'accepted_schedule_fingerprint':
                    acceptedFingerprint.substring('sha256:'.length),
                'schedule': scheduleEnvelope,
                'provenance': olderProvenance['provenance'],
                'created_at': '2026-11-25T10:00:00Z',
              },
              {
                'id': 11,
                'schedule_id': newerSchedule.id,
                'import_run_id': newerProvenance.importRunId,
                'lifecycle': 'committed',
                'base_revision': newerProvenance.targetScheduleRevision,
                'source_fingerprint': _sourceHash,
                'accepted_schedule_fingerprint':
                    newerFingerprint.substring('sha256:'.length),
                'schedule': newerScheduleEnvelope,
                'provenance': newerProvenanceEnvelope['provenance'],
                'created_at': '2026-11-25T10:00:00Z',
              },
            ],
          }),
          200,
        ));
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: client,
    );

    final candidates = await gateway.recoverCandidates(schedule.id);
    expect(candidates, hasLength(2));
    expect(
      candidates.map((candidate) => candidate.provenance.importRunId),
      [committed.importRunId, newerProvenance.importRunId],
    );
    final recovered = await gateway.recover(schedule.id);

    expect(recovered, isNotNull);
    expect(recovered!.schedule.name, 'December roster');
    expect(recovered.provenance.importRunId, newerProvenance.importRunId);
  });

  test('sends a request ID and preserves structured journal API errors', () async {
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test/',
      idTokenProvider: () async => 'google-id-token',
      requestIdProvider: () => 'journal-request-123',
      httpClient: MockClient((request) async {
        expect(request.headers['x-request-id'], 'journal-request-123');
        return http.Response(
          jsonEncode({
            'request_id': 'server-journal-request-123',
            'error': {
              'code': 'schedule_import_journal_forbidden',
              'message': 'The journal is not available to this account.',
              'details': {'resource': 'schedule-1'},
            },
          }),
          403,
        );
      }),
    );

    await expectLater(
      gateway.discoverScheduleIds(),
      throwsA(
        isA<BackendGridRosterJournalException>()
            .having((error) => error.statusCode, 'statusCode', 403)
            .having(
              (error) => error.code,
              'code',
              'schedule_import_journal_forbidden',
            )
            .having(
              (error) => error.details,
              'details',
              {'resource': 'schedule-1'},
            )
            .having(
              (error) => error.correlationId,
              'correlationId',
              'server-journal-request-123',
            ),
      ),
    );
  });

  test('preserves request ID on journal transport failure without retry', () async {
    var requestCount = 0;
    final gateway = BackendGridRosterImportJournalGateway(
      baseUrl: 'https://api.example.test/',
      idTokenProvider: () async => 'google-id-token',
      requestIdProvider: () => 'journal-transport-123',
      httpClient: MockClient((request) async {
        requestCount++;
        expect(request.headers['x-request-id'], 'journal-transport-123');
        throw http.ClientException('connection closed');
      }),
    );

    await expectLater(
      gateway.appendPrepared(
        scheduleId: 'schedule-1',
        provenance: _provenance(lifecycle: GridRosterImportLifecycle.prepared),
      ),
      throwsA(
        isA<BackendGridRosterJournalException>()
            .having((error) => error.statusCode, 'statusCode', 0)
            .having((error) => error.code, 'code', 'network_error')
            .having((error) => error.correlationId, 'correlationId', 'journal-transport-123'),
      ),
    );
    expect(requestCount, 1);
    gateway.close();
  });

}

GridRosterImportProvenance _provenance({
  required GridRosterImportLifecycle lifecycle,
  String? acceptedScheduleFingerprint,
  String runId = 'grid-1795520000000000',
}) {
  return GridRosterImportProvenance(
    importRunId: runId,
    sourceFingerprint: 'sha256:$_sourceHash',
    parserVersion: 'grid-roster/1',
    createdAtUtc: DateTime.utc(2026, 11, 25, 10),
    targetScheduleId: 'schedule-1',
    targetScheduleRevision: 'absent:schedule-1',
    lifecycle: lifecycle,
    acceptedScheduleFingerprint: acceptedScheduleFingerprint,
    sections: const [],
    assignments: const [],
    diagnostics: const [],
  );
}

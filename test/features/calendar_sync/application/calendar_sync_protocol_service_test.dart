import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/calendar_sync/application/calendar_sync_protocol_service.dart';
import 'package:phakphum_calendar/features/calendar_sync/application/calendar_sync_service.dart';
import 'package:phakphum_calendar/features/calendar_sync/domain/calendar_event_record.dart';
import 'package:phakphum_calendar/features/calendar_sync/domain/calendar_event_repository.dart';
import 'package:phakphum_calendar/features/calendar_sync/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_sync/domain/calendar_sync_protocol.dart';
import 'package:phakphum_calendar/features/diff_engine/domain/calendar_event_candidate.dart';

void main() {
  CalendarEventCandidate candidate(String syncId) {
    return CalendarEventCandidate(
      syncId: syncId,
      title: 'เวรเช้า',
      start: DateTime(2026, 12, 12, 8),
      end: DateTime(2026, 12, 12, 16),
      shouldExist: true,
      description: 'Roster',
    );
  }

  group('CalendarSyncProtocolService command boundary', () {
    test('does not delete unrelated managed events for a partial create plan',
        () async {
      final existing = candidate('existing-shift');
      final repository = _FakeCalendarEventRepository(
        records: <CalendarEventRecord>[
          CalendarEventRecord(
            providerEventId: 'provider-existing',
            candidate: existing,
          ),
        ],
      );
      final service = CalendarSyncProtocolService(
        service: CalendarSyncService(repository: repository),
      );

      final result = await service.synchronize(
        CalendarSyncProtocolRequest(
          syncId: 'sync-create-one',
          timeMin: DateTime(2026, 12, 1),
          timeMax: DateTime(2027, 1, 1),
          commands: <CalendarSyncCommand>[
            CalendarSyncCommand.create(
              candidate: candidate('new-shift'),
            ),
          ],
        ),
      );

      expect(repository.createdCandidates.map((event) => event.syncId),
          <String>['new-shift']);
      expect(repository.deletedProviderEventIds, isEmpty);
      expect(repository.listCallCount, 0);
      expect(result.status, CalendarSyncProtocolStatus.completed);
      expect(result.commandsPlanned, 1);
      expect(result.commandsExecuted, 1);
      expect(result.commandsSkipped, 0);
    });

    test('deletes only the provider event named by the explicit command',
        () async {
      final repository = _FakeCalendarEventRepository(
        records: <CalendarEventRecord>[
          CalendarEventRecord(
            providerEventId: 'provider-target',
            candidate: candidate('target-shift'),
          ),
          CalendarEventRecord(
            providerEventId: 'provider-unrelated',
            candidate: candidate('unrelated-shift'),
          ),
        ],
      );
      final service = CalendarSyncProtocolService(
        service: CalendarSyncService(repository: repository),
      );

      final result = await service.synchronize(
        CalendarSyncProtocolRequest(
          syncId: 'sync-delete-one',
          timeMin: DateTime(2026, 12, 1),
          timeMax: DateTime(2027, 1, 1),
          commands: <CalendarSyncCommand>[
            CalendarSyncCommand.delete(
              providerEventId: 'provider-target',
              candidate: candidate('target-shift'),
            ),
          ],
        ),
      );

      expect(repository.deletedProviderEventIds, <String>['provider-target']);
      expect(result.commandsExecuted, 1);
      expect(result.commandsSkipped, 0);
      expect(result.status, CalendarSyncProtocolStatus.completed);
    });

    test('an empty command list is a no-op, not a delete-all request',
        () async {
      final repository = _FakeCalendarEventRepository(
        records: <CalendarEventRecord>[
          CalendarEventRecord(
            providerEventId: 'provider-existing',
            candidate: candidate('existing-shift'),
          ),
        ],
      );
      final service = CalendarSyncProtocolService(
        service: CalendarSyncService(repository: repository),
      );

      final result = await service.synchronize(
        CalendarSyncProtocolRequest(
          syncId: 'sync-empty',
          timeMin: DateTime(2026, 12, 1),
          timeMax: DateTime(2027, 1, 1),
        ),
      );

      expect(repository.listCallCount, 0);
      expect(repository.createdCandidates, isEmpty);
      expect(repository.updatedProviderEventIds, isEmpty);
      expect(repository.deletedProviderEventIds, isEmpty);
      expect(result.status, CalendarSyncProtocolStatus.completed);
      expect(result.commandsPlanned, 0);
      expect(result.commandsExecuted, 0);
      expect(result.commandsSkipped, 0);
    });

    test('dry run preserves the exact command plan without provider writes',
        () async {
      final repository = _FakeCalendarEventRepository();
      final service = CalendarSyncProtocolService(
        service: CalendarSyncService(repository: repository),
      );

      final result = await service.synchronize(
        CalendarSyncProtocolRequest(
          syncId: 'sync-dry-run',
          timeMin: DateTime(2026, 12, 1),
          timeMax: DateTime(2027, 1, 1),
          dryRun: true,
          commands: <CalendarSyncCommand>[
            CalendarSyncCommand.create(
              candidate: candidate('planned-shift'),
            ),
          ],
        ),
      );

      expect(repository.createdCandidates, isEmpty);
      expect(repository.updatedProviderEventIds, isEmpty);
      expect(repository.deletedProviderEventIds, isEmpty);
      expect(result.status, CalendarSyncProtocolStatus.dryRun);
      expect(result.commandsExecuted, 0);
      expect(result.commandsSkipped, 1);
    });
  });
}

class _FakeCalendarEventRepository implements CalendarEventRepository {
  _FakeCalendarEventRepository({
    this.records = const <CalendarEventRecord>[],
  });

  final List<CalendarEventRecord> records;
  int listCallCount = 0;
  final List<CalendarEventCandidate> createdCandidates =
      <CalendarEventCandidate>[];
  final List<String> updatedProviderEventIds = <String>[];
  final List<String> deletedProviderEventIds = <String>[];

  @override
  Future<List<CalendarEventRecord>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
  }) async {
    listCallCount++;
    return records;
  }

  @override
  Future<String> createEvent(CalendarEventCandidate candidate) async {
    createdCandidates.add(candidate);
    return 'provider-created-${candidate.syncId}';
  }

  @override
  Future<void> updateEvent({
    required String providerEventId,
    required CalendarEventCandidate candidate,
  }) async {
    updatedProviderEventIds.add(providerEventId);
  }

  @override
  Future<void> deleteEvent({required String providerEventId}) async {
    deletedProviderEventIds.add(providerEventId);
  }
}

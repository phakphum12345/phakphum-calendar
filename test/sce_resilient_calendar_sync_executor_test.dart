import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/calendar_engine/application/calendar_sync_plan.dart';
import 'package:phakphum_calendar/features/calendar_engine/application/calendar_sync_plan_readback_validator.dart';
import 'package:phakphum_calendar/features/calendar_engine/application/resilient_calendar_sync_executor.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_operation_result.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_entry.dart';
import 'package:phakphum_calendar/features/history/infrastructure/in_memory_sync_history_repository.dart';

class FlakyCalendarGateway implements CalendarSyncGateway {
  int insertAttempts = 0;
  final events = <ManagedCalendarEvent>[];

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) async {}

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) async {
    insertAttempts++;
    if (insertAttempts == 1) {
      throw StateError('temporary failure');
    }
    final event = ManagedCalendarEvent(
      eventId: 'event-1',
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
    );
    events.add(event);
    return event;
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async => events
      .where(
        (event) =>
            event.start.isBefore(timeMax) && event.end.isAfter(timeMin),
      )
      .toList(growable: false);

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) async {
    return ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
    );
  }
}

class AmbiguousInsertCalendarGateway implements CalendarSyncGateway {
  final events = <ManagedCalendarEvent>[];
  int insertAttempts = 0;
  bool failLookup = false;

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) async {}

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) async {
    insertAttempts++;
    final event = ManagedCalendarEvent(
      eventId: 'event-$insertAttempts',
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
    );
    events.add(event);
    if (insertAttempts == 1) {
      throw StateError('connection lost after provider accepted insert');
    }
    return event;
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async {
    if (failLookup) throw StateError('Calendar lookup unavailable');
    return events
        .where(
          (event) =>
              event.start.isBefore(timeMax) && event.end.isAfter(timeMin),
        )
        .toList(growable: false);
  }

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) async {
    return ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
    );
  }
}

class ReadBackCalendarGateway implements CalendarSyncGateway {
  final events = <ManagedCalendarEvent>[];
  bool mismatchReadBack = false;

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) async {
    events.removeWhere((event) => event.eventId == eventId);
  }

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) async {
    final event = ManagedCalendarEvent(
      eventId: 'google-${command.syncId}',
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
    );
    events.add(event);
    return event;
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async {
    return events
        .where(
          (event) =>
              event.start.isBefore(timeMax) && event.end.isAfter(timeMin),
        )
        .map(
          (event) => mismatchReadBack
              ? ManagedCalendarEvent(
                  eventId: event.eventId,
                  syncId: event.syncId,
                  title: 'Provider title differs',
                  start: event.start,
                  end: event.end,
                  description: event.description,
                  colorId: event.colorId,
                )
              : event,
        )
        .toList(growable: false);
  }

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) async {
    events.removeWhere((event) => event.eventId == eventId);
    return insert(command);
  }
}

void main() {
  test('blocks insert plans that target a different Calendar than read-back', () async {
    final gateway = ReadBackCalendarGateway();
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    final command = CalendarSyncCommand(
      syncId: 'sync-secondary-calendar',
      title: 'ER เช้า',
      start: start,
      end: end,
      calendarId: 'secondary',
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [],
        calendarId: 'primary',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
        expectedCommandsBySyncId: {command.syncId: command},
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(result.operations.single.type, CalendarSyncOperationType.verify);
    expect(result.operations.single.message, contains('different Calendar ID'));
    expect(gateway.events, isEmpty);
  });

  test('blocks delete plans that target a different Calendar than read-back', () async {
    final gateway = ReadBackCalendarGateway();
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    gateway.events.add(
      ManagedCalendarEvent(
        eventId: 'secondary-event',
        syncId: 'sync-secondary-delete',
        title: 'ER เช้า',
        start: start,
        end: end,
      ),
    );
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: const [],
        updates: const [],
        deletes: [
          CalendarDeleteOperation(
            eventId: 'secondary-event',
            calendarId: 'secondary',
            expectedStart: start,
            expectedEnd: end,
          ),
        ],
        calendarId: 'primary',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(result.operations.single.type, CalendarSyncOperationType.verify);
    expect(result.operations.single.message, contains('different Calendar ID'));
    expect(gateway.events.single.eventId, 'secondary-event');
  });

  test('blocks inserts when a bounded plan omits expected event content',
      () async {
    final gateway = ReadBackCalendarGateway();
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    final command = CalendarSyncCommand(
      syncId: 'sync-missing-expected-command',
      title: 'ER เช้า',
      start: start,
      end: end,
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [],
        scheduleId: 'schedule-missing-expected-command',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(result.operations.single.message, contains('Expected event content'));
    expect(gateway.events, isEmpty);
    expect(result.historyEntry.status, SyncHistoryStatus.failure);
  });

  test('blocks deletes when the prior event range is unavailable for read-back',
      () async {
    final gateway = ReadBackCalendarGateway();
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    gateway.events.add(
      ManagedCalendarEvent(
        eventId: 'event-without-range',
        syncId: 'sync-delete-without-range',
        title: 'ER เช้า',
        start: start,
        end: end,
        etag: 'etag-v1',
        providerSyncId: 'sync-delete-without-range',
      ),
    );
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: const [],
        updates: const [],
        deletes: const [
          CalendarDeleteOperation(
            eventId: 'event-without-range',
            calendarId: 'primary',
            expectedEtag: 'etag-v1',
            expectedSyncId: 'sync-delete-without-range',
          ),
        ],
        scheduleId: 'schedule-delete-without-range',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(result.operations.single.message, contains('previous event range'));
    expect(gateway.events.single.eventId, 'event-without-range');
    expect(result.historyEntry.status, SyncHistoryStatus.failure);
  });

  test('blocks inserts before provider calls when read-back evidence is incomplete',
      () async {
    final gateway = ReadBackCalendarGateway();
    final history = InMemorySyncHistoryRepository();
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: history,
    );
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    final command = CalendarSyncCommand(
      syncId: 'sync-missing-readback',
      title: 'ER เช้า',
      start: start,
      end: end,
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [],
        scheduleId: 'schedule-missing-readback',
        // Deliberately omit both the time window and expected command map.
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(result.operations.single.type, CalendarSyncOperationType.verify);
    expect(result.operations.single.message, contains('blocked before provider writes'));
    expect(gateway.events, isEmpty);
    expect(result.historyEntry.status, SyncHistoryStatus.failure);
    expect(result.historyEntry.failed, 1);
  });

  test('blocks updates when the provider cannot enforce ETag preconditions', () async {
    final gateway = ReadBackCalendarGateway();
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    gateway.events.add(
      ManagedCalendarEvent(
        eventId: 'event-1',
        syncId: 'sync-1',
        title: 'Original title',
        start: start,
        end: end,
        etag: 'etag-v1',
        providerSyncId: 'sync-1',
      ),
    );
    final command = CalendarSyncCommand(
      syncId: 'sync-1',
      title: 'Changed title',
      start: start,
      end: end,
    );
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: const [],
        updates: [
          CalendarUpdateOperation(
            eventId: 'event-1',
            command: command,
            expectedEtag: 'etag-v1',
            expectedSyncId: 'sync-1',
          ),
        ],
        deletes: const [],
        timeMin: start.subtract(const Duration(days: 1)),
        timeMax: end.add(const Duration(days: 1)),
        expectedCommandsBySyncId: {'sync-1': command},
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(gateway.events.single.title, 'Original title');
    expect(result.operations.any((item) => item.success), isFalse);
  });

  test('blocks deletes when the provider cannot enforce ETag preconditions', () async {
    final gateway = ReadBackCalendarGateway();
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    gateway.events.add(
      ManagedCalendarEvent(
        eventId: 'event-1',
        syncId: 'sync-1',
        title: 'Original title',
        start: start,
        end: end,
        etag: 'etag-v1',
        providerSyncId: 'sync-1',
      ),
    );
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: const [],
        updates: const [],
        deletes: [
          CalendarDeleteOperation(
            eventId: 'event-1',
            calendarId: 'primary',
            expectedEtag: 'etag-v1',
            expectedSyncId: 'sync-1',
            expectedStart: start,
            expectedEnd: end,
          ),
        ],
        timeMin: start.subtract(const Duration(days: 1)),
        timeMax: end.add(const Duration(days: 1)),
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(gateway.events.single.eventId, 'event-1');
    expect(result.operations.any((item) => item.success), isFalse);
  });

  test('reads back every inserted event and persists its provider Event ID', () async {
    final gateway = ReadBackCalendarGateway();
    final historyRepository = InMemorySyncHistoryRepository();
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: historyRepository,
    );
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    final command = CalendarSyncCommand(
      syncId: 'sync-readback-1',
      title: 'ER เช้า',
      start: start,
      end: end,
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [],
        scheduleId: 'schedule-readback',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
        expectedCommandsBySyncId: {command.syncId: command},
      ),
    );

    expect(result.hasFailures, isFalse);
    expect(result.operations.single.readBackVerified, isTrue);
    expect(result.operations.single.readBackEventId, 'google-sync-readback-1');
    expect(result.historyEntry.operations.single.readBackVerified, isTrue);
    expect(
      result.historyEntry.operations.single.readBackEventId,
      'google-sync-readback-1',
    );
  });

  test('does not report sync success when provider read-back differs from preview', () async {
    final gateway = ReadBackCalendarGateway()..mismatchReadBack = true;
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    final command = CalendarSyncCommand(
      syncId: 'sync-readback-mismatch',
      title: 'ER เช้า',
      start: start,
      end: end,
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [],
        scheduleId: 'schedule-readback',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
        expectedCommandsBySyncId: {command.syncId: command},
      ),
    );

    expect(result.hasFailures, isTrue);
    expect(result.historyEntry.status, SyncHistoryStatus.failure);
    expect(result.operations.single.readBackVerified, isFalse);
    expect(
      result.operations.single.message,
      contains('does not match the confirmed event content'),
    );
  });

  test('verifies unchanged events even when the plan has no write operations', () async {
    final gateway = ReadBackCalendarGateway();
    final start = DateTime(2026, 12, 9, 8);
    final end = DateTime(2026, 12, 9, 16);
    final command = CalendarSyncCommand(
      syncId: 'sync-unchanged',
      title: 'ER เช้า',
      start: DateTime(2026, 12, 9, 8),
      end: DateTime(2026, 12, 9, 16),
    );
    gateway.events.add(
      ManagedCalendarEvent(
        eventId: 'google-unchanged',
        syncId: command.syncId,
        title: command.title,
        start: command.start,
        end: command.end,
      ),
    );
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: const [],
        updates: const [],
        deletes: const [],
        scheduleId: 'schedule-readback',
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
        expectedCommandsBySyncId: {command.syncId: command},
      ),
    );

    expect(result.hasFailures, isFalse);
    expect(result.operations.single.type, CalendarSyncOperationType.verify);
    expect(result.operations.single.readBackVerified, isTrue);
    expect(result.operations.single.readBackEventId, 'google-unchanged');
  });


  test('verifies unchanged overnight shifts overlapping the read-back boundary', () async {
    final gateway = ReadBackCalendarGateway();
    final start = DateTime(2026, 11, 30, 22);
    final end = DateTime(2026, 12, 1, 6);
    final timeMin = DateTime(2026, 12, 1);
    final timeMax = DateTime(2026, 12, 3);
    final command = CalendarSyncCommand(
      syncId: 'sync-overnight-boundary',
      title: 'เวรดึก',
      start: start,
      end: end,
    );
    gateway.events.add(
      ManagedCalendarEvent(
        eventId: 'google-overnight-boundary',
        syncId: command.syncId,
        title: command.title,
        start: command.start,
        end: command.end,
      ),
    );
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: InMemorySyncHistoryRepository(),
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: const [],
        updates: const [],
        deletes: const [],
        scheduleId: 'schedule-overnight-boundary',
        calendarId: 'primary',
        timeMin: timeMin,
        timeMax: timeMax,
        expectedCommandsBySyncId: {command.syncId: command},
      ),
    );

    expect(result.hasFailures, isFalse);
    expect(result.operations.single.readBackVerified, isTrue);
    expect(
      result.operations.single.readBackEventId,
      'google-overnight-boundary',
    );
  });

  test('accepts a delete whose previous event overlaps a read-back boundary', () {
    final start = DateTime(2026, 11, 30, 22);
    final end = DateTime(2026, 12, 1, 6);
    final reason = CalendarSyncPlanReadBackValidator.validate(
      CalendarSyncPlan(
        inserts: const [],
        updates: const [],
        deletes: [
          CalendarDeleteOperation(
            eventId: 'overnight-delete',
            calendarId: 'primary',
            expectedStart: start,
            expectedEnd: end,
          ),
        ],
        calendarId: 'primary',
        timeMin: DateTime(2026, 12, 1),
        timeMax: DateTime(2026, 12, 3),
      ),
    );

    expect(reason, isNull);
  });

  test('retries a temporary failure and records successful history', () async {
    final gateway = FlakyCalendarGateway();
    final historyRepository = InMemorySyncHistoryRepository();
    final executor = ResilientCalendarSyncExecutor(
      gateway: gateway,
      historyRepository: historyRepository,
      maxAttempts: 2,
    );

    final start = DateTime(2026, 8, 4, 8);
    final end = DateTime(2026, 8, 4, 16);

    final command = CalendarSyncCommand(
      syncId: 'sync-1',
      title: 'ER เช้า',
      start: start,
      end: end,
    );
    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [],
        timeMin: start.subtract(const Duration(hours: 1)),
        timeMax: end.add(const Duration(hours: 1)),
        expectedCommandsBySyncId: {command.syncId: command},
      ),
    );

    expect(gateway.insertAttempts, 2);
    expect(result.hasFailures, isFalse);
    expect(result.historyEntry.status, SyncHistoryStatus.success);
    expect(result.historyEntry.inserted, 1);
    expect(result.operations.single.providerEventId, 'event-1');
  });
  test(
    'reconciles an insert accepted by the provider before its response is lost',
    () async {
      final gateway = AmbiguousInsertCalendarGateway();
      final historyRepository = InMemorySyncHistoryRepository();
      final executor = ResilientCalendarSyncExecutor(
        gateway: gateway,
        historyRepository: historyRepository,
        maxAttempts: 2,
      );
      final start = DateTime(2026, 11, 20, 8);
      final end = DateTime(2026, 11, 20, 16);

      final command = CalendarSyncCommand(
        syncId: 'sync-ambiguous-1',
        title: 'ER เช้า',
        start: start,
        end: end,
      );
      final result = await executor.execute(
        CalendarSyncPlan(
          inserts: [command],
          updates: const [],
          deletes: const [],
          timeMin: start.subtract(const Duration(hours: 1)),
          timeMax: end.add(const Duration(hours: 1)),
          expectedCommandsBySyncId: {command.syncId: command},
        ),
      );

      expect(gateway.insertAttempts, 1);
      expect(gateway.events, hasLength(1));
      expect(result.hasFailures, isFalse);
      expect(result.historyEntry.status, SyncHistoryStatus.success);
      expect(result.historyEntry.inserted, 1);
      expect(result.operations.single.providerEventId, 'event-1');
    },
  );
  test(
    'does not retry an insert when its provider outcome cannot be verified',
    () async {
      final gateway = AmbiguousInsertCalendarGateway()..failLookup = true;
      final historyRepository = InMemorySyncHistoryRepository();
      final executor = ResilientCalendarSyncExecutor(
        gateway: gateway,
        historyRepository: historyRepository,
        maxAttempts: 2,
      );
      final start = DateTime(2026, 11, 20, 8);
      final end = DateTime(2026, 11, 20, 16);

      final command = CalendarSyncCommand(
        syncId: 'sync-ambiguous-unknown',
        title: 'ER เช้า',
        start: start,
        end: end,
      );
      final result = await executor.execute(
        CalendarSyncPlan(
          inserts: [command],
          updates: const [],
          deletes: const [],
          timeMin: start.subtract(const Duration(hours: 1)),
          timeMax: end.add(const Duration(hours: 1)),
          expectedCommandsBySyncId: {command.syncId: command},
        ),
      );

      expect(gateway.insertAttempts, 1);
      expect(gateway.events, hasLength(1));
      expect(result.hasFailures, isTrue);
      expect(result.historyEntry.status, SyncHistoryStatus.failure);
      expect(result.historyEntry.failed, 1);
      expect(
        result.operations.single.message,
        contains('provider outcome could not be verified'),
      );
    },
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/calendar_engine/application/resume_sync_service.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_operation_result.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_operation.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_repository.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_entry.dart';
import 'package:phakphum_calendar/features/history/infrastructure/in_memory_sync_history_repository.dart';

class _MemoryFailedSyncRepository implements FailedSyncRepository {
  final Map<String, List<FailedSyncOperation>> records = {};

  @override
  Future<void> clearHistory(String historyId) async {
    records.remove(historyId);
  }

  @override
  Future<List<FailedSyncOperation>> listForHistory(String historyId) async {
    return List.unmodifiable(records[historyId] ?? const []);
  }

  @override
  Future<void> replaceForHistory(
    String historyId,
    List<FailedSyncOperation> operations,
  ) async {
    if (operations.isEmpty) {
      records.remove(historyId);
    } else {
      records[historyId] = List.unmodifiable(operations);
    }
  }
}

class _MemoryCalendarGateway implements CalendarSyncGateway {
  final events = <ManagedCalendarEvent>[];
  int insertAttempts = 0;
  int updateAttempts = 0;
  int deleteAttempts = 0;
  bool failAfterInsert = false;

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) async {
    deleteAttempts++;
    events.removeWhere((event) => event.eventId == eventId);
  }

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
    if (failAfterInsert) {
      throw StateError('provider accepted insert but response was lost');
    }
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
        .toList(growable: false);
  }

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) async {
    updateAttempts++;
    return ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
    );
  }
}

class _ConditionalMemoryCalendarGateway extends _MemoryCalendarGateway
    implements ConditionalCalendarSyncGateway, CalendarEventReadBackGateway {
  int conditionalUpdateAttempts = 0;
  int conditionalDeleteAttempts = 0;

  @override
  Future<ManagedCalendarEvent> updateConditionally({
    required String eventId,
    required String expectedEtag,
    required String? expectedSyncId,
    required CalendarSyncCommand command,
  }) async {
    conditionalUpdateAttempts++;
    final index = events.indexWhere((event) => event.eventId == eventId);
    if (index < 0) throw StateError('Event missing.');
    final existing = events[index];
    if (existing.etag != expectedEtag ||
        existing.syncId != expectedSyncId) {
      throw StateError('Stale provider identity.');
    }
    final updated = ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
      etag: 'etag-updated',
      providerSyncId: command.syncId,
    );
    events[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteConditionally({
    required String eventId,
    required String calendarId,
    required String expectedEtag,
    required String? expectedSyncId,
  }) async {
    conditionalDeleteAttempts++;
    final index = events.indexWhere((event) => event.eventId == eventId);
    if (index < 0) return;
    final existing = events[index];
    if (existing.etag != expectedEtag ||
        existing.syncId != expectedSyncId) {
      throw StateError('Stale provider identity.');
    }
    events.removeAt(index);
  }

  @override
  Future<ManagedCalendarEvent?> getEventById({
    required String eventId,
    required String calendarId,
  }) async {
    for (final event in events) {
      if (event.eventId == eventId) return event;
    }
    return null;
  }
}

ManagedCalendarEvent _managedEvent(
  CalendarSyncCommand command, {
  String eventId = 'provider-event-1',
  String etag = 'etag-original',
}) {
  return ManagedCalendarEvent(
    eventId: eventId,
    syncId: command.syncId,
    title: command.title,
    start: command.start,
    end: command.end,
    description: command.description,
    colorId: command.colorId,
    etag: etag,
    providerSyncId: command.syncId,
  );
}

void main() {
  late InMemorySyncHistoryRepository historyRepository;
  late _MemoryFailedSyncRepository failedRepository;
  late CalendarSyncCommand command;

  setUp(() async {
    historyRepository = InMemorySyncHistoryRepository();
    failedRepository = _MemoryFailedSyncRepository();
    command = CalendarSyncCommand(
      syncId: 'sync-resume-1',
      title: 'ER เช้า',
      start: DateTime(2026, 11, 20, 8),
      end: DateTime(2026, 11, 20, 16),
    );
    await historyRepository.save(
      SyncHistoryEntry(
        id: 'history-1',
        startedAt: DateTime(2026, 11, 20),
        status: SyncHistoryStatus.partialSuccess,
        inserted: 0,
        updated: 0,
        deleted: 0,
        failed: 1,
      ),
    );
    await failedRepository.replaceForHistory('history-1', [
      FailedSyncOperation(
        historyId: 'history-1',
        type: CalendarSyncOperationType.insert,
        referenceId: command.syncId,
        attempts: 2,
        command: command,
      ),
    ]);
  });

  test('resume adopts the event already created by an earlier attempt', () async {
    final gateway = _MemoryCalendarGateway()
      ..events.add(
        ManagedCalendarEvent(
          eventId: 'provider-event-1',
          syncId: command.syncId,
          title: command.title,
          start: command.start,
          end: command.end,
        ),
      );
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.insertAttempts, 0);
    expect(gateway.events, hasLength(1));
    expect(result.completed, isTrue);
    expect(result.operations.single.providerEventId, 'provider-event-1');
    expect(result.operations.single.readBackVerified, isTrue);
    expect(result.operations.single.readBackEventId, 'provider-event-1');
    expect(result.historyEntry.operations.single.readBackVerified, isTrue);
    expect(result.historyEntry.operations.single.readBackEventId, 'provider-event-1');
    expect(result.historyEntry.operations.single.readBackVerified, isTrue);
    expect(result.historyEntry.operations.single.readBackEventId, 'provider-event-1');
    expect(result.historyEntry.status, SyncHistoryStatus.success);
    expect(result.historyEntry.inserted, 1);
    expect(result.historyEntry.failed, 0);
    expect(await failedRepository.listForHistory('history-1'), isEmpty);
  });

  test('resume reconciles an insert after an ambiguous provider response', () async {
    final gateway = _MemoryCalendarGateway()..failAfterInsert = true;
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.insertAttempts, 1);
    expect(gateway.events, hasLength(1));
    expect(result.completed, isTrue);
    expect(result.operations.single.providerEventId, 'event-1');
    expect(result.operations.single.readBackVerified, isTrue);
    expect(result.operations.single.readBackEventId, 'event-1');
    expect(result.historyEntry.operations.single.readBackVerified, isTrue);
    expect(result.historyEntry.operations.single.readBackEventId, 'event-1');
    expect(result.historyEntry.status, SyncHistoryStatus.success);
    expect(result.historyEntry.inserted, 1);
    expect(result.historyEntry.failed, 0);
  });

  test(
    'resume blocks update when provider lacks conditional ETag support',
    () async {
      await failedRepository.replaceForHistory('history-1', [
        FailedSyncOperation(
          historyId: 'history-1',
          type: CalendarSyncOperationType.update,
          referenceId: command.syncId,
          attempts: 1,
          command: command,
          eventId: 'provider-event-1',
          expectedEtag: 'etag-original',
          expectedSyncId: command.syncId,
        ),
      ]);
      final gateway = _MemoryCalendarGateway();
      final service = ResumeSyncService(
        gateway: gateway,
        historyRepository: historyRepository,
        failedRepository: failedRepository,
      );
  
      final result = await service.resume('history-1');
  
      expect(gateway.updateAttempts, 0);
      expect(result.completed, isFalse);
      expect(result.operations.single.success, isFalse);
      expect(result.operations.single.readBackVerified, isFalse);
    },
  );

  test(
    'resume blocks delete when provider lacks conditional ETag support',
    () async {
      await failedRepository.replaceForHistory('history-1', [
        FailedSyncOperation(
          historyId: 'history-1',
          type: CalendarSyncOperationType.delete,
          referenceId: 'provider-event-1',
          attempts: 1,
          eventId: 'provider-event-1',
          expectedEtag: 'etag-original',
          expectedSyncId: command.syncId,
        ),
      ]);
      final gateway = _MemoryCalendarGateway()
        ..events.add(_managedEvent(command));
      final service = ResumeSyncService(
        gateway: gateway,
        historyRepository: historyRepository,
        failedRepository: failedRepository,
      );
  
      final result = await service.resume('history-1');
  
      expect(gateway.deleteAttempts, 0);
      expect(gateway.events, hasLength(1));
      expect(result.completed, isFalse);
      expect(result.operations.single.success, isFalse);
    },
  );

  test('resume blocks update when its original ETag is missing', () async {
    await failedRepository.replaceForHistory('history-1', [
      FailedSyncOperation(
        historyId: 'history-1',
        type: CalendarSyncOperationType.update,
        referenceId: command.syncId,
        attempts: 1,
        command: command,
        eventId: 'provider-event-1',
        expectedSyncId: command.syncId,
      ),
    ]);
    final gateway = _ConditionalMemoryCalendarGateway()
      ..events.add(_managedEvent(command));
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.conditionalUpdateAttempts, 0);
    expect(result.completed, isFalse);
    expect(result.operations.single.success, isFalse);
  });

  test('resume blocks delete when its original ETag is missing', () async {
    await failedRepository.replaceForHistory('history-1', [
      FailedSyncOperation(
        historyId: 'history-1',
        type: CalendarSyncOperationType.delete,
        referenceId: 'provider-event-1',
        attempts: 1,
        eventId: 'provider-event-1',
        expectedSyncId: command.syncId,
      ),
    ]);
    final gateway = _ConditionalMemoryCalendarGateway()
      ..events.add(_managedEvent(command));
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.conditionalDeleteAttempts, 0);
    expect(gateway.events, hasLength(1));
    expect(result.completed, isFalse);
  });

  test('resume verifies conditional update with provider read-back', () async {
    await failedRepository.replaceForHistory('history-1', [
      FailedSyncOperation(
        historyId: 'history-1',
        type: CalendarSyncOperationType.update,
        referenceId: command.syncId,
        attempts: 1,
        command: command,
        eventId: 'provider-event-1',
        expectedEtag: 'etag-original',
        expectedSyncId: command.syncId,
      ),
    ]);
    final gateway = _ConditionalMemoryCalendarGateway()
      ..events.add(_managedEvent(command));
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.conditionalUpdateAttempts, 1);
    expect(result.completed, isTrue);
    expect(result.operations.single.readBackVerified, isTrue);
    expect(result.operations.single.readBackEventId, 'provider-event-1');
  });

  test('resume verifies conditional delete with provider read-back', () async {
    await failedRepository.replaceForHistory('history-1', [
      FailedSyncOperation(
        historyId: 'history-1',
        type: CalendarSyncOperationType.delete,
        referenceId: 'provider-event-1',
        attempts: 1,
        eventId: 'provider-event-1',
        expectedEtag: 'etag-original',
        expectedSyncId: command.syncId,
      ),
    ]);
    final gateway = _ConditionalMemoryCalendarGateway()
      ..events.add(_managedEvent(command));
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.conditionalDeleteAttempts, 1);
    expect(gateway.events, isEmpty);
    expect(result.completed, isTrue);
    expect(result.operations.single.readBackVerified, isTrue);
    expect(result.operations.single.readBackEventId, isNull);
    expect(result.historyEntry.operations.single.readBackVerified, isTrue);
    expect(result.historyEntry.operations.single.readBackEventId, isNull);
  });

  test('resume blocks when more than one event has the same sync ID', () async {
    final gateway = _MemoryCalendarGateway()
      ..events.addAll([
        ManagedCalendarEvent(
          eventId: 'duplicate-1',
          syncId: command.syncId,
          title: command.title,
          start: command.start,
          end: command.end,
        ),
        ManagedCalendarEvent(
          eventId: 'duplicate-2',
          syncId: command.syncId,
          title: command.title,
          start: command.start,
          end: command.end,
        ),
      ]);
    final service = ResumeSyncService(
      gateway: gateway,
      historyRepository: historyRepository,
      failedRepository: failedRepository,
    );

    final result = await service.resume('history-1');

    expect(gateway.insertAttempts, 0);
    expect(gateway.events, hasLength(2));
    expect(result.completed, isFalse);
    expect(result.historyEntry.status, SyncHistoryStatus.partialSuccess);
    expect(result.historyEntry.failed, 1);
    expect(await failedRepository.listForHistory('history-1'), hasLength(1));
  });
}

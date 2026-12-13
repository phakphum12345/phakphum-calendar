import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/calendar_engine/application/calendar_sync_executor.dart';
import 'package:phakphum_calendar/features/calendar_engine/application/calendar_sync_plan.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';

class FakeCalendarSyncGateway implements CalendarSyncGateway {
  int inserted = 0;
  int updated = 0;
  int deleted = 0;
  final List<String> calls = [];

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) {
    throw UnsupportedError('Unconditional Calendar deletes are disabled.');
  }

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) async {
    inserted++;
    calls.add('insert:${command.syncId}');
    return ManagedCalendarEvent(
      eventId: 'new',
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      etag: 'etag-${command.syncId}',
      providerSyncId: command.syncId,
    );
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async {
    return const [];
  }

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) {
    throw UnsupportedError('Unconditional Calendar updates are disabled.');
  }
}

class ConditionalFakeCalendarSyncGateway extends FakeCalendarSyncGateway
    implements ConditionalCalendarSyncGateway {
  @override
  Future<void> deleteConditionally({
    required String eventId,
    required String calendarId,
    required String expectedEtag,
    required String? expectedSyncId,
  }) async {
    if (expectedEtag.isEmpty) {
      throw StateError('A provider ETag is required.');
    }
    deleted++;
    calls.add('delete:$eventId');
  }

  @override
  Future<ManagedCalendarEvent> updateConditionally({
    required String eventId,
    required String expectedEtag,
    required String? expectedSyncId,
    required CalendarSyncCommand command,
  }) async {
    if (expectedEtag.isEmpty) {
      throw StateError('A provider ETag is required.');
    }
    updated++;
    calls.add('update:${command.syncId}');
    return ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      etag: 'etag-${command.syncId}',
      providerSyncId: command.syncId,
    );
  }
}

void main() {
  test('executes inserts, updates, and deletes', () async {
    final gateway = ConditionalFakeCalendarSyncGateway();
    final executor = CalendarSyncExecutor(gateway);
    final start = DateTime(2026, 8, 4, 8);
    final end = DateTime(2026, 8, 4, 16);

    final command = CalendarSyncCommand(
      syncId: 'sync',
      title: 'ER เช้า',
      start: start,
      end: end,
    );

    final result = await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: [
          CalendarUpdateOperation(
            eventId: 'event-1',
            command: command,
            expectedEtag: 'etag-event-1',
            expectedSyncId: 'sync',
          ),
        ],
        deletes: const [
          CalendarDeleteOperation(
            eventId: 'event-2',
            calendarId: 'primary',
            expectedEtag: 'etag-event-2',
            expectedSyncId: 'sync-delete',
          ),
        ],
      ),
    );

    expect(result.inserted, 1);
    expect(result.updated, 1);
    expect(result.deleted, 1);
    expect(gateway.inserted, 1);
    expect(gateway.updated, 1);
    expect(gateway.deleted, 1);
  });

  test('blocks update and delete when conditional ETag support is absent', () async {
    final gateway = FakeCalendarSyncGateway();
    final executor = CalendarSyncExecutor(gateway);
    final command = CalendarSyncCommand(
      syncId: 'sync',
      title: 'ER เช้า',
      start: DateTime(2026, 8, 4, 8),
      end: DateTime(2026, 8, 4, 16),
    );

    await expectLater(
      executor.execute(
        CalendarSyncPlan(
          inserts: const [],
          updates: [
            CalendarUpdateOperation(
              eventId: 'event-1',
              command: command,
              expectedEtag: 'etag-event-1',
              expectedSyncId: 'sync',
            ),
          ],
          deletes: const [],
        ),
      ),
      throwsStateError,
    );
    await expectLater(
      executor.execute(
        CalendarSyncPlan(
          inserts: const [],
          updates: const [],
          deletes: const [
            CalendarDeleteOperation(
              eventId: 'event-2',
              calendarId: 'primary',
              expectedEtag: 'etag-event-2',
              expectedSyncId: 'sync',
            ),
          ],
        ),
      ),
      throwsStateError,
    );

    expect(gateway.updated, 0);
    expect(gateway.deleted, 0);
  });

  test('executes duplicate cleanup before inserts', () async {
    final gateway = ConditionalFakeCalendarSyncGateway();
    final executor = CalendarSyncExecutor(gateway);
    final command = CalendarSyncCommand(
      syncId: 'sync-new',
      title: 'ER บ่าย',
      start: DateTime(2026, 9, 1, 16),
      end: DateTime(2026, 9, 1, 20),
    );

    await executor.execute(
      CalendarSyncPlan(
        inserts: [command],
        updates: const [],
        deletes: const [
          CalendarDeleteOperation(
            eventId: 'legacy-event',
            calendarId: 'primary',
            beforeWrites: true,
            expectedEtag: 'legacy-etag',
            expectedSyncId: null,
          ),
        ],
      ),
    );

    expect(gateway.calls, ['delete:legacy-event', 'insert:sync-new']);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_state.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';
import 'package:phakphum_calendar/features/calendar_engine/infrastructure/calendar_sync_state_json_codec.dart';

void main() {
  const codec = CalendarSyncStateJsonCodec();

  CalendarSyncState sample() => CalendarSyncState(
    accountId: 'google-account-1',
    calendarId: 'team-calendar@example.com',
    syncToken: 'opaque-next-sync-token',
    events: [
      ManagedCalendarEvent(
        eventId: 'provider-event-1',
        syncId: 'managed-shift-1',
        title: 'เวรเช้า',
        start: DateTime(2026, 12, 14, 8),
        end: DateTime(2026, 12, 14, 16),
        description: 'ต้นฉบับ',
        colorId: '9',
        etag: 'etag-1',
        providerSyncId: 'managed-shift-1',
      ),
    ],
  );

  test('round trips cursor and complete managed event snapshot together', () {
    final original = sample();
    final decoded = codec.decode(codec.encode(original));

    expect(decoded.accountId, original.accountId);
    expect(decoded.calendarId, original.calendarId);
    expect(decoded.syncToken, original.syncToken);
    expect(decoded.events, hasLength(1));
    expect(decoded.events.single.eventId, 'provider-event-1');
    expect(decoded.events.single.syncId, 'managed-shift-1');
    expect(decoded.events.single.start, DateTime(2026, 12, 14, 8));
    expect(decoded.events.single.end, DateTime(2026, 12, 14, 16));
    expect(decoded.events.single.description, 'ต้นฉบับ');
    expect(decoded.events.single.colorId, '9');
    expect(decoded.events.single.etag, 'etag-1');
    expect(decoded.events.single.providerSyncId, 'managed-shift-1');
  });

  test('rejects an unknown schema version instead of reusing its cursor', () {
    expect(
      () => codec.decode('{"schemaVersion":99}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects malformed snapshots and duplicate provider identities', () {
    expect(
      () => CalendarSyncState(
        accountId: 'account',
        calendarId: 'primary',
        syncToken: 'token',
        events: [
          ManagedCalendarEvent(
            eventId: 'same-event',
            syncId: 'sync-1',
            title: 'A',
            start: DateTime(2026),
            end: DateTime(2026, 1, 2),
          ),
          ManagedCalendarEvent(
            eventId: 'same-event',
            syncId: 'sync-2',
            title: 'B',
            start: DateTime(2026),
            end: DateTime(2026, 1, 2),
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('does not allow an empty cursor or account/calendar identity', () {
    expect(
      () => CalendarSyncState(
        accountId: 'account',
        calendarId: 'primary',
        syncToken: ' ',
        events: const [],
      ),
      throwsArgumentError,
    );
  });
}

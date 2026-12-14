import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_state.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_state_repository.dart';
import 'package:phakphum_calendar/features/calendar_engine/infrastructure/google_calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/infrastructure/incremental_google_calendar_sync_gateway.dart';

void main() {
  group('IncrementalGoogleCalendarSyncGateway', () {
    test('bootstraps all pages then applies incremental add, update and tombstone', () async {
      final repository = _MemoryCalendarSyncStateRepository();
      final requests = <http.Request>[];
      var incremental = false;
      final client = MockClient((request) async {
        requests.add(request);
        final query = request.url.queryParameters;
        if (!incremental) {
          if (query['pageToken'] == null) {
            return _json({
              'items': [_event('event-a', 'sync-a', 'Old title')],
              'nextPageToken': 'page-2',
            });
          }
          expect(query['pageToken'], 'page-2');
          incremental = true;
          return _json({
            'items': [_event('event-b', 'sync-b', 'Second event')],
            'nextSyncToken': 'cursor-1',
          });
        }
        expect(query['syncToken'], 'cursor-1');
        expect(query['showDeleted'], 'true');
        expect(query.containsKey('timeMin'), isFalse);
        expect(query.containsKey('timeMax'), isFalse);
        return _json({
          'items': [
            _event('event-a', 'sync-a', 'Updated title'),
            _event('event-c', 'sync-c', 'New event'),
            {'id': 'event-b', 'status': 'cancelled'},
          ],
          'nextSyncToken': 'cursor-2',
        });
      });
      final gateway = _gateway(client, repository);

      final first = await gateway.listManagedEvents(
        timeMin: DateTime(2026, 12),
        timeMax: DateTime(2027, 1),
        calendarId: 'team-calendar',
      );
      expect(first.map((event) => event.title), ['Old title', 'Second event']);
      expect(repository.readCount, 1);
      expect(repository.states['account-1\u0000team-calendar']?.syncToken, 'cursor-1');

      final second = await gateway.listManagedEvents(
        timeMin: DateTime(2026, 12),
        timeMax: DateTime(2027, 1),
        calendarId: 'team-calendar',
      );
      expect(second.map((event) => event.eventId), ['event-a', 'event-c']);
      expect(second.first.title, 'Updated title');
      expect(repository.states['account-1\u0000team-calendar']?.syncToken, 'cursor-2');
      expect(requests, hasLength(3));
    });

    test('HTTP 410 clears only the selected account/calendar and performs one full sync', () async {
      final repository = _MemoryCalendarSyncStateRepository();
      final requests = <http.Request>[];
      var fullSyncs = 0;
      final client = MockClient((request) async {
        requests.add(request);
        final query = request.url.queryParameters;
        if (query.containsKey('syncToken')) return http.Response('expired', 410);
        fullSyncs++;
        return _json({
          'items': [_event('fresh-event', 'fresh-sync', 'Fresh')],
          'nextSyncToken': 'fresh-cursor',
        });
      });
      final gateway = _gateway(client, repository);
      repository.states['account-1\u0000calendar-a'] = CalendarSyncState(
        accountId: 'account-1',
        calendarId: 'calendar-a',
        syncToken: 'expired-cursor',
        events: const [],
      );
      repository.states['account-2\u0000calendar-a'] = CalendarSyncState(
        accountId: 'account-2',
        calendarId: 'calendar-a',
        syncToken: 'other-cursor',
        events: const [],
      );

      final result = await gateway.listManagedEvents(
        timeMin: DateTime(2026, 12),
        timeMax: DateTime(2027, 1),
        calendarId: 'calendar-a',
      );

      expect(result.single.eventId, 'fresh-event');
      expect(fullSyncs, 1);
      expect(requests, hasLength(2));
      expect(repository.states['account-1\u0000calendar-a']?.syncToken, 'fresh-cursor');
      expect(repository.states['account-2\u0000calendar-a']?.syncToken, 'other-cursor');
    });

    test('a failed incremental page never advances the durable cursor', () async {
      final repository = _MemoryCalendarSyncStateRepository();
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) {
          return _json({
            'items': [_event('event-a', 'sync-a', 'Original')],
            'nextSyncToken': 'cursor-original',
          });
        }
        if (calls == 2) {
          expect(request.url.queryParameters['syncToken'], 'cursor-original');
          return _json({
            'items': [_event('event-a', 'sync-a', 'Uncommitted update')],
            'nextPageToken': 'incremental-page-2',
          });
        }
        return http.Response('provider failure', 503);
      });
      final gateway = _gateway(client, repository);

      await gateway.listManagedEvents(
        timeMin: DateTime(2026, 12),
        timeMax: DateTime(2027, 1),
      );
      await expectLater(
        gateway.listManagedEvents(
          timeMin: DateTime(2026, 12),
          timeMax: DateTime(2027, 1),
        ),
        throwsA(isA<StateError>()),
      );

      final saved = repository.states['account-1\u0000primary']!;
      expect(saved.syncToken, 'cursor-original');
      expect(saved.events.single.title, 'Original');
    });
  });
}

IncrementalGoogleCalendarSyncGateway _gateway(
  http.Client client,
  CalendarSyncStateRepository repository,
) {
  return IncrementalGoogleCalendarSyncGateway(
    accountId: 'account-1',
    stateRepository: repository,
    delegate: GoogleCalendarSyncGateway(client),
  );
}

http.Response _json(Map<String, Object?> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> _event(String id, String syncId, String title) => {
  'id': id,
  'summary': title,
  'start': {'dateTime': '2026-12-01T01:00:00Z'},
  'end': {'dateTime': '2026-12-01T09:00:00Z'},
  'extendedProperties': {
    'private': {'sceSyncId': syncId},
  },
};

class _MemoryCalendarSyncStateRepository implements CalendarSyncStateRepository {
  final Map<String, CalendarSyncState> states = {};
  int readCount = 0;

  String _key(String accountId, String calendarId) => '$accountId\u0000$calendarId';

  @override
  Future<CalendarSyncState?> read({
    required String accountId,
    required String calendarId,
  }) async {
    readCount++;
    return states[_key(accountId, calendarId)];
  }

  @override
  Future<void> write(CalendarSyncState state) async {
    states[_key(state.accountId, state.calendarId)] = state;
  }

  @override
  Future<void> clear({
    required String accountId,
    required String calendarId,
  }) async {
    states.remove(_key(accountId, calendarId));
  }
}

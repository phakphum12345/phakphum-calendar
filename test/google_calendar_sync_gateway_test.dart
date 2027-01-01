import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_engine/infrastructure/google_calendar_sync_gateway.dart';

void main() {
  test(
    'filters managed, source-marked legacy and personal events locally',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'managed-event',
                'summary': 'GEN เช้า',
                'start': {'dateTime': '2026-08-01T07:30:00+07:00'},
                'end': {'dateTime': '2026-08-01T12:00:00+07:00'},
                'extendedProperties': {
                  'private': {'sceSyncId': 'sce-managed'},
                },
              },
              {
                'id': 'legacy-managed-event',
                'summary': 'IPD บ่าย',
                'start': {'dateTime': '2026-08-18T16:00:00+07:00'},
                'end': {'dateTime': '2026-08-19T08:00:00+07:00'},
                'extendedProperties': {
                  'private': {
                    'syncId': 'sce-legacy-managed',
                    'managedBy': 'phakphum-calendar',
                  },
                },
              },
              {
                'id': 'legacy-event',
                'summary': 'ER ดึก',
                'start': {'dateTime': '2026-08-16T00:00:00+07:00'},
                'end': {'dateTime': '2026-08-16T08:00:00+07:00'},
                'extendedProperties': {
                  'private': {
                    'sourceApp': 'phakphum_shift_calendar',
                    'sourceKey': 'legacy-shift-2026-08-16',
                  },
                },
              },
              {
                'id': 'personal-event',
                'summary': 'ER ดึก',
                'start': {'dateTime': '2026-08-16T00:00:00+07:00'},
                'end': {'dateTime': '2026-08-16T08:00:00+07:00'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final gateway = GoogleCalendarSyncGateway(client);

      final managed = await gateway.listManagedEvents(
        timeMin: DateTime(2026, 8),
        timeMax: DateTime(2026, 9),
      );
      final legacy = await gateway.listComparableLegacyEvents(
        timeMin: DateTime(2026, 8),
        timeMax: DateTime(2026, 9),
      );

      expect(managed.map((event) => event.eventId), [
        'managed-event',
        'legacy-managed-event',
      ]);
      expect(managed.map((event) => event.syncId), [
        'sce-managed',
        'sce-legacy-managed',
      ]);
      expect(legacy.map((event) => event.eventId), ['legacy-event']);
      expect(managed.first.start, DateTime(2026, 8, 1, 7, 30));
      expect(managed.first.end, DateTime(2026, 8, 1, 12));
      expect(legacy.single.start, DateTime(2026, 8, 16));
      expect(legacy.single.end, DateTime(2026, 8, 16, 8));
      expect(
        requests.every(
          (request) => !request.url.queryParameters.containsKey(
            'privateExtendedProperty',
          ),
        ),
        isTrue,
      );
    },
  );

  test('loads every Calendar events page before building the managed snapshot', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      final pageToken = request.url.queryParameters['pageToken'];
      Map<String, Object?> event(String id, String syncId) => {
        'id': id,
        'summary': 'GEN เช้า',
        'start': {'dateTime': '2026-12-01T01:00:00Z'},
        'end': {'dateTime': '2026-12-01T09:00:00Z'},
        'extendedProperties': {
          'private': {'sceSyncId': syncId},
        },
      };
      if (pageToken == null) {
        return http.Response(
          jsonEncode({
            'items': [event('page-one-event', 'page-one-sync')],
            'nextPageToken': 'calendar-page-two',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(pageToken, 'calendar-page-two');
      return http.Response(
        jsonEncode({
          'items': [event('page-two-event', 'page-two-sync')],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final gateway = GoogleCalendarSyncGateway(client);

    final events = await gateway.listManagedEvents(
      timeMin: DateTime.utc(2026, 12, 1),
      timeMax: DateTime.utc(2026, 12, 3),
      calendarId: 'team-calendar@example.com',
    );

    expect(requests, hasLength(2));
    expect(requests.first.url.queryParameters, isNot(contains('pageToken')));
    expect(
      requests.last.url.queryParameters['pageToken'],
      'calendar-page-two',
    );
    expect(events.map((event) => event.eventId), [
      'page-one-event',
      'page-two-event',
    ]);
    expect(events.map((event) => event.syncId), [
      'page-one-sync',
      'page-two-sync',
    ]);
  });

  test(
    'uses a deterministic event ID and adopts the existing event after conflict',
    () async {
      const syncId = 'sce-test-sync-id';
      final eventId = 'sce${sha256.convert(utf8.encode(syncId))}';
      final requests = <http.Request>[];
      var insertRequests = 0;
      final event = {
        'id': eventId,
        'summary': 'ER เช้า',
        'start': {'dateTime': '2026-11-20T01:00:00Z'},
        'end': {'dateTime': '2026-11-20T09:00:00Z'},
        'extendedProperties': {
          'private': {'sceSyncId': syncId},
        },
      };
      final client = MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' &&
            request.url.path.endsWith('/events')) {
          insertRequests++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['id'], eventId);
          if (insertRequests == 1) {
            return http.Response(
              jsonEncode(event),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'error': {'code': 409, 'message': 'Already exists'},
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/events/$eventId')) {
          return http.Response(
            jsonEncode(event),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('', 404);
      });
      final gateway = GoogleCalendarSyncGateway(client);
      final command = CalendarSyncCommand(
        syncId: syncId,
        title: 'ER เช้า',
        start: DateTime(2026, 11, 20, 8),
        end: DateTime(2026, 11, 20, 16),
      );

      final first = await gateway.insert(command);
      final second = await gateway.insert(command);

      expect(insertRequests, 2);
      expect(first.eventId, eventId);
      expect(second.eventId, eventId);
      expect(second.syncId, syncId);
      expect(
        requests.where(
          (request) =>
              request.method == 'GET' &&
              request.url.path.endsWith('/events/$eventId'),
        ),
        hasLength(1),
      );
    },
  );

  test('normalizes UTC Calendar instants to Bangkok wall-clock time', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'items': [
            {
              'id': 'existing-event',
              'summary': 'ER เช้า',
              'start': {'dateTime': '2026-08-20T01:00:00Z'},
              'end': {'dateTime': '2026-08-20T09:00:00Z'},
              'extendedProperties': {
                'private': {
                  'sourceApp': 'phakphum_shift_calendar',
                  'sourceKey': 'legacy-shift-2026-08-20',
                },
              },
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    final gateway = GoogleCalendarSyncGateway(client);

    final events = await gateway.listComparableLegacyEvents(
      timeMin: DateTime(2026, 8),
      timeMax: DateTime(2026, 9),
    );

    expect(events.single.start, DateTime(2026, 8, 20, 8));
    expect(events.single.end, DateTime(2026, 8, 20, 16));
  });

  test('conditional update sends If-Match and adopts the resulting provider ETag', () async {
    final requests = <http.Request>[];
    final event = <String, dynamic>{
      'id': 'managed-1',
      'etag': 'etag-v1',
      'summary': 'Old title',
      'description': 'Old roster details\n\n--- Timeline ---\nApproved by manager',
      'location': 'Ward 7',
      'attendees': [{'email': 'colleague@example.com'}],
      'reminders': {'useDefault': true},
      'start': {'dateTime': '2026-11-26T01:00:00Z'},
      'end': {'dateTime': '2026-11-26T09:00:00Z'},
      'extendedProperties': {
        'private': {'sceSyncId': 'sync-1', 'customTag': 'keep'},
        'shared': {'team': 'roster'},
      },
    };
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(jsonEncode(event), 200,
            headers: {'content-type': 'application/json'});
      }
      if (request.method == 'PUT') {
        expect(request.headers['If-Match'], 'etag-v1');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['id'], 'managed-1');
        expect(body['description'], 'New roster details\n\n--- Timeline ---\nApproved by manager');
        expect(body['location'], 'Ward 7');
        expect(body['attendees'], [{'email': 'colleague@example.com'}]);
        expect(body['reminders'], {'useDefault': true});
        expect(body['extendedProperties']['private']['customTag'], 'keep');
        expect(body['extendedProperties']['shared']['team'], 'roster');
        final updatedEvent = {
          ...event,
          'etag': 'etag-v2',
          'summary': 'New title',
          'description': body['description'],
        };
        event
          ..clear()
          ..addAll(updatedEvent);
        return http.Response(
          jsonEncode(updatedEvent),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('', 500);
    });
    final gateway = GoogleCalendarSyncGateway(client);
    final updated = await gateway.updateConditionally(
      eventId: 'managed-1',
      expectedEtag: 'etag-v1',
      expectedSyncId: 'sync-1',
      command: CalendarSyncCommand(
        syncId: 'sync-1',
        title: 'New title',
        description: 'New roster details',
        start: DateTime(2026, 11, 26, 8),
        end: DateTime(2026, 11, 26, 16),
      ),
    );

    expect(updated.etag, 'etag-v2');
    expect(updated.title, 'New title');
    expect(updated.description, 'New roster details');

    // Simulate a retry after the provider accepted the PUT but its response was lost.
    // The timeline is provider-owned metadata and must not make the retry look stale.
    final reconciled = await gateway.updateConditionally(
      eventId: 'managed-1',
      expectedEtag: 'etag-v1',
      expectedSyncId: 'sync-1',
      command: CalendarSyncCommand(
        syncId: 'sync-1',
        title: 'New title',
        description: 'New roster details',
        start: DateTime(2026, 11, 26, 8),
        end: DateTime(2026, 11, 26, 16),
      ),
    );
    expect(reconciled.etag, 'etag-v2');
    expect(requests.map((request) => request.method), ['GET', 'PUT', 'GET']);
  });

  test('conditional delete refuses a stale ETag and never sends DELETE', () async {
    var deleteRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(jsonEncode({
          'id': 'managed-1',
          'etag': 'etag-v2',
          'extendedProperties': {
            'private': {'sceSyncId': 'sync-1'},
          },
        }), 200, headers: {'content-type': 'application/json'});
      }
      if (request.method == 'DELETE') deleteRequests++;
      return http.Response('', 204);
    });
    final gateway = GoogleCalendarSyncGateway(client);

    await expectLater(
      gateway.deleteConditionally(
        eventId: 'managed-1',
        calendarId: 'primary',
        expectedEtag: 'etag-v1',
        expectedSyncId: 'sync-1',
      ),
      throwsA(isA<StateError>()),
    );
    expect(deleteRequests, 0);
  });

  test('conditional delete sends If-Match and treats an already missing event as success', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(jsonEncode({
          'id': 'managed-1',
          'etag': 'etag-v1',
          'extendedProperties': {
            'private': {'sceSyncId': 'sync-1'},
          },
        }), 200, headers: {'content-type': 'application/json'});
      }
      if (request.method == 'DELETE') {
        expect(request.headers['If-Match'], 'etag-v1');
        return http.Response('', 204);
      }
      return http.Response('', 500);
    });
    final gateway = GoogleCalendarSyncGateway(client);
    await gateway.deleteConditionally(
      eventId: 'managed-1',
      calendarId: 'primary',
      expectedEtag: 'etag-v1',
      expectedSyncId: 'sync-1',
    );
    expect(requests.map((request) => request.method), ['GET', 'DELETE']);
  });


  test('conditional mutation can reconcile a reviewed untagged legacy event by ETag', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(jsonEncode({
          'id': 'legacy-event',
          'etag': 'legacy-etag-1',
          'summary': 'Old title',
          'start': {'dateTime': '2026-11-26T01:00:00Z'},
          'end': {'dateTime': '2026-11-26T09:00:00Z'},
        }), 200, headers: {'content-type': 'application/json'});
      }
      if (request.method == 'PUT') {
        expect(request.headers['If-Match'], 'legacy-etag-1');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['extendedProperties']['private']['sceSyncId'], 'sync-legacy');
        return http.Response(jsonEncode({
          'id': 'legacy-event',
          'etag': 'legacy-etag-2',
          'summary': 'New title',
          'start': {'dateTime': '2026-11-26T01:00:00Z'},
          'end': {'dateTime': '2026-11-26T09:00:00Z'},
          'extendedProperties': {
            'private': {'sceSyncId': 'sync-legacy'},
          },
        }), 200, headers: {'content-type': 'application/json'});
      }
      return http.Response('', 500);
    });
    final gateway = GoogleCalendarSyncGateway(client);
    final result = await gateway.updateConditionally(
      eventId: 'legacy-event',
      expectedEtag: 'legacy-etag-1',
      expectedSyncId: null,
      command: CalendarSyncCommand(
        syncId: 'sync-legacy',
        title: 'New title',
        start: DateTime(2026, 11, 26, 8),
        end: DateTime(2026, 11, 26, 16),
      ),
    );
    expect(result.providerSyncId, 'sync-legacy');
    expect(requests.map((request) => request.method), ['GET', 'PUT']);
  });

  test('conditional delete treats provider 410 as already deleted', () async {
    var deleteRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET') return http.Response('', 410);
      if (request.method == 'DELETE') deleteRequests++;
      return http.Response('', 500);
    });
    final gateway = GoogleCalendarSyncGateway(client);
    await gateway.deleteConditionally(
      eventId: 'already-deleted',
      calendarId: 'primary',
      expectedEtag: 'old-etag',
      expectedSyncId: 'sync-1',
    );
    expect(deleteRequests, 0);
  });

  test('conditional update surfaces a provider 412 race without retrying stale content', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(jsonEncode({
          'id': 'managed-412',
          'etag': 'etag-v1',
          'summary': 'Old title',
          'start': {'dateTime': '2026-11-26T01:00:00Z'},
          'end': {'dateTime': '2026-11-26T09:00:00Z'},
          'extendedProperties': {
            'private': {'sceSyncId': 'sync-412'},
          },
        }), 200, headers: {'content-type': 'application/json'});
      }
      return http.Response('precondition failed', 412);
    });
    final gateway = GoogleCalendarSyncGateway(client);

    await expectLater(
      gateway.updateConditionally(
        eventId: 'managed-412',
        expectedEtag: 'etag-v1',
        expectedSyncId: 'sync-412',
        command: CalendarSyncCommand(
          syncId: 'sync-412',
          title: 'New title',
          start: DateTime(2026, 11, 26, 8),
          end: DateTime(2026, 11, 26, 16),
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(requests.map((request) => request.method), ['GET', 'PUT']);
  });

  test(
    'fails closed when pages contain duplicate managed sync IDs',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        final pageToken = request.url.queryParameters['pageToken'];
        final event = {
          'id': pageToken == null ? 'managed-event-one' : 'managed-event-two',
          'summary': 'GEN เช้า',
          'start': {'dateTime': '2026-12-01T01:00:00Z'},
          'end': {'dateTime': '2026-12-01T09:00:00Z'},
          'extendedProperties': {
            'private': {'sceSyncId': 'duplicate-sync-id'},
          },
        };
        return http.Response(
          jsonEncode(
            pageToken == null
                ? {
                    'items': [event],
                    'nextPageToken': 'second-page',
                  }
                : {
                    'items': [event],
                  },
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final gateway = GoogleCalendarSyncGateway(client);

      await expectLater(
        gateway.listManagedEvents(
          timeMin: DateTime(2026, 12),
          timeMax: DateTime(2027, 1),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('multiple events for managed sync ID'),
          ),
        ),
      );

      expect(requests, hasLength(2));
      expect(
        requests.last.url.queryParameters['pageToken'],
        'second-page',
      );
    },
  );

  test(
    'fails closed when Calendar repeats an events page token',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'items': [],
            'nextPageToken': 'repeated-page-token',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final gateway = GoogleCalendarSyncGateway(client);

      await expectLater(
        gateway.listManagedEvents(
          timeMin: DateTime(2026, 12),
          timeMax: DateTime(2027, 1),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('repeated events page token'),
          ),
        ),
      );

      expect(requests, hasLength(2));
      expect(requests.first.url.queryParameters, isNot(contains('pageToken')));
      expect(
        requests.last.url.queryParameters['pageToken'],
        'repeated-page-token',
      );
    },
  );

  test(
    'conditional update refuses a provider event whose sync identity changed after preview',
    () async {
      var putRequests = 0;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'id': 'managed-identity-drift',
              'etag': 'etag-v1',
              'summary': 'Old title',
              'start': {'dateTime': '2026-11-26T01:00:00Z'},
              'end': {'dateTime': '2026-11-26T09:00:00Z'},
              'extendedProperties': {
                'private': {'sceSyncId': 'different-sync-id'},
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'PUT') putRequests++;
        return http.Response('', 500);
      });
      final gateway = GoogleCalendarSyncGateway(client);

      await expectLater(
        gateway.updateConditionally(
          eventId: 'managed-identity-drift',
          expectedEtag: 'etag-v1',
          expectedSyncId: 'sync-from-preview',
          command: CalendarSyncCommand(
            syncId: 'sync-from-preview',
            title: 'New title',
            start: DateTime(2026, 11, 26, 8),
            end: DateTime(2026, 11, 26, 16),
          ),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('no longer the provider event shown in the preview'),
          ),
        ),
      );
      expect(putRequests, 0);
    },
  );

  test(
    'conditional delete refuses a provider event whose sync identity changed after preview',
    () async {
      var deleteRequests = 0;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'id': 'managed-delete-identity-drift',
              'etag': 'etag-v1',
              'extendedProperties': {
                'private': {'sceSyncId': 'different-sync-id'},
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'DELETE') deleteRequests++;
        return http.Response('', 500);
      });
      final gateway = GoogleCalendarSyncGateway(client);

      await expectLater(
        gateway.deleteConditionally(
          eventId: 'managed-delete-identity-drift',
          calendarId: 'primary',
          expectedEtag: 'etag-v1',
          expectedSyncId: 'sync-from-preview',
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('provider identity changed after preview'),
          ),
        ),
      );
      expect(deleteRequests, 0);
    },
  );

}

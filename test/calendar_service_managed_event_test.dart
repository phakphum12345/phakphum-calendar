import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/models/shift.dart';
import 'package:phakphum_calendar/services/calendar_service.dart';

void main() {
  test(
    'canonical app events are current entries instead of conflicts',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, contains('/calendars/primary/events'));
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'canonical-event',
                'summary': 'ER ดึก',
                'start': {'dateTime': '2026-08-16T00:00:00+07:00'},
                'end': {'dateTime': '2026-08-16T08:00:00+07:00'},
                'extendedProperties': {
                  'private': {'sceSyncId': 'sce-existing'},
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.close);
      final shift = Shift(
        code: 'NER',
        rowLabel: 'ER ดึก',
        assignedName: 'ผู้ใช้งานทดสอบ',
        start: DateTime(2026, 8, 16),
        end: DateTime(2026, 8, 16, 8),
        sheetTitle: 'สิงหาคม 2569',
        cell: 'B2',
        category: ShiftCategory.own,
      );

      final result = await const CalendarService().readCalendar(
        client,
        year: 2026,
        month: 8,
      );

      expect(result.busyPeriods, isEmpty);
      expect(
        result.sourceKeys,
        contains(CalendarService.managedTimeKeyFor(shift)),
      );
      expect(CalendarService.matchesExisting(shift, result.sourceKeys), isTrue);
    },
  );

  test('calendar instants become Bangkok wall-clock values', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'items': [
            {
              'id': 'personal-event',
              'etag': 'personal-etag-v1',
              'summary': 'กิจกรรมส่วนตัว',
              'start': {'dateTime': '2026-08-16T01:00:00Z'},
              'end': {'dateTime': '2026-08-16T02:00:00Z'},
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final result = await const CalendarService().readCalendar(
      client,
      year: 2026,
      month: 8,
    );

    expect(result.busyPeriods.single.start, DateTime(2026, 8, 16, 8));
    expect(result.busyPeriods.single.end, DateTime(2026, 8, 16, 9));
    expect(result.busyPeriods.single.start.isUtc, isFalse);
    expect(result.busyPeriods.single.etag, 'personal-etag-v1');
  });

  test('conditional delete sends If-Match after verifying managed identity', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && requests.length == 1) {
        return http.Response(
          jsonEncode({
            'id': 'managed-duplicate',
            'etag': 'etag-v1',
            'extendedProperties': {
              'private': {
                'sourceApp': CalendarService.sourceApp,
                'sourceKey': 'source-1',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'DELETE') {
        expect(request.headers['If-Match'], 'etag-v1');
        return http.Response('', 204);
      }
      expect(request.method, 'GET');
      return http.Response('', 404);
    });
    addTearDown(client.close);

    await const CalendarService().deleteEventConditionally(
      client,
      eventId: 'managed-duplicate',
      expectedEtag: 'etag-v1',
      expectedManagedKey: 'source:source-1',
    );

    expect(requests.map((request) => request.method), ['GET', 'DELETE', 'GET']);
  });

  test('conditional delete refuses stale ETag and changed managed identity', () async {
    var deleteCalls = 0;
    final staleClient = MockClient((request) async {
      if (request.method == 'DELETE') deleteCalls++;
      return http.Response(
        jsonEncode({
          'id': 'managed-duplicate',
          'etag': 'etag-v2',
          'extendedProperties': {
            'private': {
              'sourceApp': CalendarService.sourceApp,
              'sourceKey': 'source-1',
            },
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(staleClient.close);
    await expectLater(
      const CalendarService().deleteEventConditionally(
        staleClient,
        eventId: 'managed-duplicate',
        expectedEtag: 'etag-v1',
        expectedManagedKey: 'source:source-1',
      ),
      throwsStateError,
    );
    expect(deleteCalls, 0);

    final identityClient = MockClient((request) async {
      if (request.method == 'DELETE') deleteCalls++;
      return http.Response(
        jsonEncode({
          'id': 'managed-duplicate',
          'etag': 'etag-v1',
          'extendedProperties': {
            'private': {
              'sourceApp': CalendarService.sourceApp,
              'sourceKey': 'different-source',
            },
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(identityClient.close);
    await expectLater(
      const CalendarService().deleteEventConditionally(
        identityClient,
        eventId: 'managed-duplicate',
        expectedEtag: 'etag-v1',
        expectedManagedKey: 'source:source-1',
      ),
      throwsStateError,
    );
    expect(deleteCalls, 0);
  });

  test('timeline update uses If-Match and preserves the original event', () async {
    final requests = <http.Request>[];
    var updateDescription = '';
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && requests.length == 1) {
        return http.Response(
          jsonEncode({
            'id': 'source-event',
            'etag': 'etag-v1',
            'summary': 'ER ดึก',
            'description': 'Original description',
            'start': {'dateTime': '2026-08-16T00:00:00+07:00'},
            'end': {'dateTime': '2026-08-16T08:00:00+07:00'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'PUT') {
        expect(request.headers['If-Match'], 'etag-v1');
        final body = jsonDecode(request.body) as Map<String, Object?>;
        updateDescription = body['description']?.toString() ?? '';
        expect(updateDescription, contains('--- Timeline ---'));
        expect(updateDescription, contains('updated by test'));
        return http.Response(
          jsonEncode({'id': 'source-event', 'etag': 'etag-v2'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.method, 'GET');
      return http.Response(
        jsonEncode({
          'id': 'source-event',
          'etag': 'etag-v2',
          'summary': 'ER ดึก',
          'description': updateDescription,
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await const CalendarService().appendTimelineRecordConditionally(
      client,
      eventId: 'source-event',
      expectedEtag: 'etag-v1',
      expectedSummary: 'ER ดึก',
      expectedStart: DateTime.parse('2026-08-16T00:00:00+07:00'),
      record: 'updated by test',
    );

    expect(requests.map((request) => request.method), ['GET', 'PUT', 'GET']);
  });

  test('finds only duplicate events managed by Shift Tools', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'items': [
            {
              'id': 'managed-a',
              'etag': 'managed-a-v1',
              'summary': 'รายการ A',
              'start': {'date': '2026-08-10'},
              'end': {'date': '2026-08-11'},
              'extendedProperties': {
                'private': {'sceSyncId': 'sync-1'},
              },
            },
            {
              'id': 'managed-b',
              'etag': 'managed-b-v1',
              'summary': 'รายการ A',
              'start': {'dateTime': '2026-08-10T08:00:00+07:00'},
              'end': {'dateTime': '2026-08-10T16:00:00+07:00'},
              'extendedProperties': {
                'private': {'sceSyncId': 'sync-1'},
              },
            },
            {
              'id': 'legacy-a',
              'etag': 'legacy-a-v1',
              'extendedProperties': {
                'private': {
                  'sourceApp': CalendarService.sourceApp,
                  'sourceKey': 'source-1',
                },
              },
            },
            {
              'id': 'legacy-b',
              'etag': 'legacy-b-v1',
              'extendedProperties': {
                'private': {
                  'sourceApp': CalendarService.sourceApp,
                  'sourceKey': 'source-1',
                },
              },
            },
            {
              'id': 'personal-copy',
              'summary': 'ชื่อและเวลาเหมือนเวร แต่ไม่มี metadata',
            },
            {
              'id': 'managed-single',
              'extendedProperties': {
                'private': {'sceSyncId': 'sync-2'},
              },
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final duplicates = await const CalendarService()
        .findManagedDuplicateEventIds(
          client,
          year: 2026,
          month: 8,
          desiredShifts: [
            Shift(
              code: 'A',
              rowLabel: 'รายการ A',
              assignedName: '',
              start: DateTime(2026, 8, 10, 8),
              end: DateTime(2026, 8, 10, 16),
              sheetTitle: 'นำเข้า',
              cell: 'A1',
              category: ShiftCategory.own,
            ),
          ],
        );

    expect(duplicates, ['legacy-b', 'managed-a']);
    expect(duplicates, isNot(contains('personal-copy')));
    expect(duplicates, isNot(contains('managed-single')));

    final snapshots = await const CalendarService()
        .findManagedDuplicateEventSnapshots(
          client,
          year: 2026,
          month: 8,
          desiredShifts: [
            Shift(
              code: 'A',
              rowLabel: 'รายการ A',
              assignedName: '',
              start: DateTime(2026, 8, 10, 8),
              end: DateTime(2026, 8, 10, 16),
              sheetTitle: 'นำเข้า',
              cell: 'A1',
              category: ShiftCategory.own,
            ),
          ],
        );
    expect(snapshots.map((item) => item.eventId), ['legacy-b', 'managed-a']);
    expect(
      snapshots.singleWhere((item) => item.eventId == 'managed-a').managedKey,
      'sync:sync-1',
    );
    expect(
      snapshots.singleWhere((item) => item.eventId == 'managed-a').etag,
      'managed-a-v1',
    );
    expect(
      snapshots.singleWhere((item) => item.eventId == 'legacy-b').managedKey,
      'source:source-1',
    );
    expect(
      snapshots.singleWhere((item) => item.eventId == 'legacy-b').etag,
      'legacy-b-v1',
    );
  });
}

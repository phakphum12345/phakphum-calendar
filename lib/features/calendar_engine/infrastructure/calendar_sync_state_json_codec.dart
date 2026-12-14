import 'dart:convert';

import '../domain/calendar_sync_state.dart';
import '../domain/managed_calendar_event.dart';

class CalendarSyncStateJsonCodec {
  const CalendarSyncStateJsonCodec();

  static const int schemaVersion = 1;

  String encode(CalendarSyncState state) {
    return jsonEncode(<String, Object?>{
      'schemaVersion': schemaVersion,
      'accountId': state.accountId,
      'calendarId': state.calendarId,
      'syncToken': state.syncToken,
      'events': state.events
          .map(
            (event) => <String, Object?>{
              'eventId': event.eventId,
              'syncId': event.syncId,
              'title': event.title,
              'start': event.start.toIso8601String(),
              'end': event.end.toIso8601String(),
              'description': event.description,
              'colorId': event.colorId,
              'etag': event.etag,
              'providerSyncId': event.providerSyncId,
            },
          )
          .toList(growable: false),
    });
  }

  CalendarSyncState decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('Calendar sync state must be a JSON object.');
    }
    final json = Map<String, Object?>.from(decoded);
    if (json['schemaVersion'] != schemaVersion) {
      throw const FormatException('Unsupported Calendar sync state version.');
    }
    final accountId = json['accountId'];
    final calendarId = json['calendarId'];
    final syncToken = json['syncToken'];
    final rawEvents = json['events'];
    if (accountId is! String ||
        calendarId is! String ||
        syncToken is! String ||
        rawEvents is! List) {
      throw const FormatException('Calendar sync state is missing required fields.');
    }

    final events = rawEvents.map((value) {
      if (value is! Map) {
        throw const FormatException('Calendar sync event must be an object.');
      }
      final event = Map<String, Object?>.from(value);
      final eventId = event['eventId'];
      final syncId = event['syncId'];
      final title = event['title'];
      final start = event['start'];
      final end = event['end'];
      if (eventId is! String ||
          syncId is! String ||
          title is! String ||
          start is! String ||
          end is! String) {
        throw const FormatException('Calendar sync event is missing required fields.');
      }
      return ManagedCalendarEvent(
        eventId: eventId,
        syncId: syncId,
        title: title,
        start: DateTime.parse(start),
        end: DateTime.parse(end),
        description: event['description'] as String?,
        colorId: event['colorId'] as String?,
        etag: event['etag'] as String?,
        providerSyncId: event['providerSyncId'] as String?,
      );
    }).toList(growable: false);

    return CalendarSyncState(
      accountId: accountId,
      calendarId: calendarId,
      syncToken: syncToken,
      events: events,
    );
  }
}

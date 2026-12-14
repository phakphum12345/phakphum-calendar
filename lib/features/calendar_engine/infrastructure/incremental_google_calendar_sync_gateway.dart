import 'dart:async';
import 'dart:convert';

import 'package:googleapis/calendar/v3.dart' as calendar;
import 'package:http/http.dart' as http;

import '../domain/calendar_sync_command.dart';
import '../domain/calendar_sync_gateway.dart';
import '../domain/calendar_sync_state.dart';
import '../domain/calendar_sync_state_repository.dart';
import '../domain/managed_calendar_event.dart';
import 'google_calendar_sync_gateway.dart';

/// Adds account-scoped incremental reads to the existing guarded Calendar
/// gateway. Provider writes remain delegated to [GoogleCalendarSyncGateway].
///
/// The cached snapshot and sync token are persisted as one value only after
/// every page has been read successfully.
class IncrementalGoogleCalendarSyncGateway
    implements
        CalendarSyncGateway,
        ComparableCalendarEventGateway,
        ConditionalCalendarSyncGateway,
        CalendarEventReadBackGateway {
  IncrementalGoogleCalendarSyncGateway({
    required this.accountId,
    required this.stateRepository,
    required GoogleCalendarSyncGateway delegate,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _delegate = delegate,
       _client = delegate.clientForIncrementalReads;

  final String accountId;
  final CalendarSyncStateRepository stateRepository;
  final GoogleCalendarSyncGateway _delegate;
  final http.Client _client;
  final Duration requestTimeout;

  static final Map<String, Future<void>> _locks = <String, Future<void>>{};

  static const String _syncIdKey = GoogleCalendarSyncGateway.syncIdKey;
  static const String _legacyManagedByKey =
      GoogleCalendarSyncGateway.legacyManagedByKey;
  static const String _legacyManagedByValue =
      GoogleCalendarSyncGateway.legacyManagedByValue;
  static const Duration _bangkokOffset = Duration(hours: 7);

  Future<T> _serialized<T>(String key, Future<T> Function() action) async {
    final previous = _locks[key] ?? Future<void>.value();
    final release = Completer<void>();
    final queued = previous.then((_) => release.future);
    _locks[key] = queued;
    await previous;
    try {
      return await action();
    } finally {
      release.complete();
      if (identical(_locks[key], queued)) _locks.remove(key);
    }
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async {
    if (accountId.trim().isEmpty || calendarId.trim().isEmpty) {
      throw ArgumentError('Incremental Calendar sync requires account and calendar IDs.');
    }
    final lockKey = '$accountId\u0000$calendarId';
    return _serialized(lockKey, () async {
      var state = await stateRepository.read(
        accountId: accountId,
        calendarId: calendarId,
      );
      if (state == null) {
        state = await _fullSync(calendarId);
      } else {
        try {
          state = await _incrementalSync(calendarId, state);
        } on _SyncTokenExpired {
          // Discard partial deltas and rebuild only this account/calendar pair.
          await stateRepository.clear(
            accountId: accountId,
            calendarId: calendarId,
          );
          state = await _fullSync(calendarId);
        }
      }
      return state.events.where((event) {
        return event.start.isBefore(timeMax) && event.end.isAfter(timeMin);
      }).toList(growable: false);
    });
  }

  Future<CalendarSyncState> _fullSync(String calendarId) async {
    final result = await _readPages(calendarId: calendarId);
    final token = result.nextSyncToken;
    if (token == null || token.trim().isEmpty) {
      throw StateError('Google Calendar did not return nextSyncToken after the full sync.');
    }
    final state = CalendarSyncState(
      accountId: accountId,
      calendarId: calendarId,
      syncToken: token,
      events: result.events,
    );
    await stateRepository.write(state);
    return state;
  }

  Future<CalendarSyncState> _incrementalSync(
    String calendarId,
    CalendarSyncState previous,
  ) async {
    final result = await _readPages(
      calendarId: calendarId,
      syncToken: previous.syncToken,
    );
    final byEventId = <String, ManagedCalendarEvent>{
      for (final event in previous.events) event.eventId: event,
    };
    for (final event in result.rawEvents) {
      final id = event.id;
      if (id == null || id.isEmpty) continue;
      // Deleted events often arrive without private extended properties.
      if (event.status == 'cancelled') {
        byEventId.remove(id);
        continue;
      }
      byEventId.remove(id);
      final managed = _toManaged(event);
      if (managed != null) byEventId[id] = managed;
    }
    final token = result.nextSyncToken;
    if (token == null || token.trim().isEmpty) {
      throw StateError('Google Calendar did not return nextSyncToken after incremental sync.');
    }
    final state = CalendarSyncState(
      accountId: accountId,
      calendarId: calendarId,
      syncToken: token,
      events: byEventId.values.toList(growable: false),
    );
    await stateRepository.write(state);
    return state;
  }

  Future<_CalendarPageResult> _readPages({
    required String calendarId,
    String? syncToken,
  }) async {
    final rawEvents = <calendar.Event>[];
    final seenPageTokens = <String>{};
    String? pageToken;
    String? nextSyncToken;
    do {
      final query = <String, String>{
        'singleEvents': 'true',
        'showDeleted': 'true',
        'maxResults': '2500',
      };
      if (pageToken != null) query['pageToken'] = pageToken;
      if (syncToken != null) query['syncToken'] = syncToken;
      final uri = Uri.parse(
        'https://www.googleapis.com/calendar/v3/calendars/${Uri.encodeComponent(calendarId)}/events',
      ).replace(queryParameters: query);
      final response = await Future<http.Response>(() async {
        final streamed = await _client.send(http.Request('GET', uri));
        return http.Response.fromStream(streamed);
      }).timeout(requestTimeout);
      if (response.statusCode == 410 && syncToken != null) {
        throw const _SyncTokenExpired();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Google Calendar events.list failed with HTTP ${response.statusCode}.');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const FormatException('Google Calendar events.list response is invalid.');
      }
      final body = Map<String, dynamic>.from(decoded);
      final items = body['items'];
      if (items is List) {
        for (final item in items) {
          if (item is Map) {
            rawEvents.add(calendar.Event.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      final nextPage = body['nextPageToken'];
      if (nextPage is String && nextPage.isNotEmpty) {
        if (!seenPageTokens.add(nextPage)) {
          throw StateError('Google Calendar returned a repeated events page token.');
        }
        pageToken = nextPage;
      } else {
        pageToken = null;
        final finalToken = body['nextSyncToken'];
        nextSyncToken = finalToken is String ? finalToken : null;
      }
    } while (pageToken != null);

    final events = <ManagedCalendarEvent>[];
    final ids = <String>{};
    final syncIds = <String>{};
    for (final event in rawEvents) {
      if (event.status == 'cancelled') continue;
      final managed = _toManaged(event);
      if (managed == null) continue;
      if (!ids.add(managed.eventId) || !syncIds.add(managed.syncId)) {
        throw StateError('Google Calendar returned duplicate managed event identities.');
      }
      events.add(managed);
    }
    return _CalendarPageResult(
      events: events,
      rawEvents: rawEvents,
      nextSyncToken: nextSyncToken,
    );
  }

  ManagedCalendarEvent? _toManaged(calendar.Event event) {
    final eventId = event.id;
    final start = event.start?.dateTime;
    final end = event.end?.dateTime;
    if (eventId == null || eventId.isEmpty || start == null || end == null) {
      return null;
    }
    final properties = event.extendedProperties?.private;
    final currentId = properties?[_syncIdKey]?.trim() ?? '';
    final legacyId = properties?['syncId']?.trim() ?? '';
    final managedBy = properties?[_legacyManagedByKey]?.trim();
    final syncId = currentId.isNotEmpty
        ? currentId
        : managedBy == _legacyManagedByValue && legacyId.isNotEmpty
        ? legacyId
        : null;
    if (syncId == null) return null;
    final description = event.description?.trim();
    final markerIndex = description?.indexOf('--- Timeline ---') ?? -1;
    final rosterDescription = description == null
        ? null
        : markerIndex < 0
        ? description
        : description.substring(0, markerIndex).trimRight();
    return ManagedCalendarEvent(
      eventId: eventId,
      syncId: syncId,
      title: event.summary ?? '',
      start: _bangkokWallTime(start),
      end: _bangkokWallTime(end),
      description: rosterDescription == null || rosterDescription.isEmpty
          ? null
          : rosterDescription,
      colorId: event.colorId,
      etag: event.etag,
      providerSyncId: syncId,
    );
  }

  static DateTime _bangkokWallTime(DateTime instant) {
    final value = instant.toUtc().add(_bangkokOffset);
    return DateTime(
      value.year, value.month, value.day, value.hour, value.minute,
      value.second, value.millisecond, value.microsecond,
    );
  }

  @override
  Future<List<ManagedCalendarEvent>> listComparableLegacyEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) => _delegate.listComparableLegacyEvents(
    timeMin: timeMin, timeMax: timeMax, calendarId: calendarId,
  );

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) =>
      _delegate.insert(command);

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) => _delegate.update(eventId: eventId, command: command);

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) => _delegate.delete(eventId: eventId, calendarId: calendarId);

  @override
  Future<ManagedCalendarEvent> updateConditionally({
    required String eventId,
    required String expectedEtag,
    required String? expectedSyncId,
    required CalendarSyncCommand command,
  }) => _delegate.updateConditionally(
    eventId: eventId, expectedEtag: expectedEtag,
    expectedSyncId: expectedSyncId, command: command,
  );

  @override
  Future<void> deleteConditionally({
    required String eventId,
    required String calendarId,
    required String expectedEtag,
    required String? expectedSyncId,
  }) => _delegate.deleteConditionally(
    eventId: eventId, calendarId: calendarId,
    expectedEtag: expectedEtag, expectedSyncId: expectedSyncId,
  );

  @override
  Future<ManagedCalendarEvent?> getEventById({
    required String eventId,
    required String calendarId,
  }) => _delegate.getEventById(eventId: eventId, calendarId: calendarId);
}

class _CalendarPageResult {
  const _CalendarPageResult({
    required this.events,
    required this.rawEvents,
    required this.nextSyncToken,
  });

  final List<ManagedCalendarEvent> events;
  final List<calendar.Event> rawEvents;
  final String? nextSyncToken;
}

class _SyncTokenExpired implements Exception {
  const _SyncTokenExpired();
}

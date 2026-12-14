import 'managed_calendar_event.dart';

/// Durable provider cursor and the managed-event snapshot it describes.
///
/// The cursor and snapshot are one logical value: callers must replace them
/// together only after every page of a provider sync has been read.
class CalendarSyncState {
  CalendarSyncState({
    required this.accountId,
    required this.calendarId,
    required this.syncToken,
    required List<ManagedCalendarEvent> events,
  }) : events = List<ManagedCalendarEvent>.unmodifiable(events) {
    if (accountId.trim().isEmpty) {
      throw ArgumentError.value(accountId, 'accountId', 'must not be empty');
    }
    if (calendarId.trim().isEmpty) {
      throw ArgumentError.value(calendarId, 'calendarId', 'must not be empty');
    }
    if (syncToken.trim().isEmpty) {
      throw ArgumentError.value(syncToken, 'syncToken', 'must not be empty');
    }
    final eventIds = <String>{};
    final syncIds = <String>{};
    for (final event in this.events) {
      if (event.eventId.trim().isEmpty || event.syncId.trim().isEmpty) {
        throw ArgumentError('Calendar sync snapshots require event and sync IDs.');
      }
      if (!eventIds.add(event.eventId)) {
        throw ArgumentError('Calendar sync snapshot contains duplicate event IDs.');
      }
      if (!syncIds.add(event.syncId)) {
        throw ArgumentError('Calendar sync snapshot contains duplicate sync IDs.');
      }
    }
  }

  final String accountId;
  final String calendarId;
  final String syncToken;
  final List<ManagedCalendarEvent> events;
}

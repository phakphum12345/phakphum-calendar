import 'calendar_sync_state.dart';

/// Stores a provider cursor and its matching snapshot as one atomic record.
abstract interface class CalendarSyncStateRepository {
  Future<CalendarSyncState?> read({
    required String accountId,
    required String calendarId,
  });

  Future<void> write(CalendarSyncState state);

  Future<void> clear({
    required String accountId,
    required String calendarId,
  });
}

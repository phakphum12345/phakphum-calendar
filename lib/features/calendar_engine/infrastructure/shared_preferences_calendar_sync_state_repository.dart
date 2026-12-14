import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/calendar_sync_state.dart';
import '../domain/calendar_sync_state_repository.dart';
import 'calendar_sync_state_json_codec.dart';

/// Persists each Google account/calendar pair in its own atomic preference.
///
/// The raw Google account identifier is never used as a preference key.
class SharedPreferencesCalendarSyncStateRepository
    implements CalendarSyncStateRepository {
  SharedPreferencesCalendarSyncStateRepository({
    SharedPreferencesAsync? preferences,
    this._codec = const CalendarSyncStateJsonCodec(),
  }) : _preferences = preferences ?? SharedPreferencesAsync();

  static const String keyPrefix = 'sce.calendar_sync_state.v1.';
  final SharedPreferencesAsync _preferences;
  final CalendarSyncStateJsonCodec _codec;

  String _key(String accountId, String calendarId) {
    final account = accountId.trim();
    final calendar = calendarId.trim();
    if (account.isEmpty || calendar.isEmpty) {
      throw ArgumentError('Calendar sync state requires account and calendar IDs.');
    }
    final identity = '$account\u0000$calendar';
    final digest = sha256.convert(utf8.encode(identity));
    return '$keyPrefix$digest';
  }

  @override
  Future<CalendarSyncState?> read({
    required String accountId,
    required String calendarId,
  }) async {
    final key = _key(accountId, calendarId);
    final source = await _preferences.getString(key);
    if (source == null) return null;

    try {
      final state = _codec.decode(source);
      if (state.accountId != accountId.trim() ||
          state.calendarId != calendarId.trim()) {
        await _preferences.remove(key);
        return null;
      }
      return state;
    } on FormatException {
      await _preferences.remove(key);
      return null;
    } on TypeError {
      await _preferences.remove(key);
      return null;
    } on ArgumentError {
      await _preferences.remove(key);
      return null;
    }
  }

  @override
  Future<void> write(CalendarSyncState state) async {
    final key = _key(state.accountId, state.calendarId);
    // One preference value makes cursor and snapshot replacement atomic from
    // the repository's perspective. Never persist the token separately.
    await _preferences.setString(key, _codec.encode(state));
  }

  @override
  Future<void> clear({
    required String accountId,
    required String calendarId,
  }) => _preferences.remove(_key(accountId, calendarId));
}

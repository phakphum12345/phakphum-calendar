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
    SharedPreferences? preferences,
    this._codec = const CalendarSyncStateJsonCodec(),
  }) : _providedPreferences = preferences;

  static const String keyPrefix = 'sce.calendar_sync_state.v1.';
  final SharedPreferences? _providedPreferences;
  Future<SharedPreferences>? _preferencesFuture;
  final CalendarSyncStateJsonCodec _codec;

  // Resolve the platform-backed store only on first I/O. AppDependencies can
  // therefore be constructed in startup and unit-test contexts before the
  // SharedPreferences platform has been initialized.
  Future<SharedPreferences> get _preferences async {
    final provided = _providedPreferences;
    if (provided != null) return provided;
    return _preferencesFuture ??= SharedPreferences.getInstance();
  }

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
    final preferences = await _preferences;
    final source = preferences.getString(key);
    if (source == null) return null;

    try {
      final state = _codec.decode(source);
      if (state.accountId != accountId.trim() ||
          state.calendarId != calendarId.trim()) {
        await preferences.remove(key);
        return null;
      }
      return state;
    } on FormatException {
      await preferences.remove(key);
      return null;
    } on TypeError {
      await preferences.remove(key);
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
    final preferences = await _preferences;
    await preferences.setString(key, _codec.encode(state));
  }

  @override
  Future<void> clear({
    required String accountId,
    required String calendarId,
  }) async {
    final preferences = await _preferences;
    await preferences.remove(_key(accountId, calendarId));
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_state.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';
import 'package:phakphum_calendar/features/calendar_engine/infrastructure/shared_preferences_calendar_sync_state_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  CalendarSyncState state({
    required String accountId,
    required String calendarId,
    required String token,
  }) => CalendarSyncState(
    accountId: accountId,
    calendarId: calendarId,
    syncToken: token,
    events: [
      ManagedCalendarEvent(
        eventId: 'event-$token',
        syncId: 'shift-$token',
        title: 'เวรเช้า',
        start: DateTime(2026, 12, 14, 8),
        end: DateTime(2026, 12, 14, 16),
        etag: 'etag-$token',
      ),
    ],
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('isolates state by both Google account and calendar ID', () async {
    final repository = SharedPreferencesCalendarSyncStateRepository();
    await repository.write(state(
      accountId: 'account-a',
      calendarId: 'primary',
      token: 'a-primary',
    ));
    await repository.write(state(
      accountId: 'account-a',
      calendarId: 'team-calendar',
      token: 'a-team',
    ));
    await repository.write(state(
      accountId: 'account-b',
      calendarId: 'primary',
      token: 'b-primary',
    ));

    expect(
      (await repository.read(accountId: 'account-a', calendarId: 'primary'))!
          .syncToken,
      'a-primary',
    );
    expect(
      (await repository.read(accountId: 'account-a', calendarId: 'team-calendar'))!
          .syncToken,
      'a-team',
    );
    expect(
      (await repository.read(accountId: 'account-b', calendarId: 'primary'))!
          .syncToken,
      'b-primary',
    );
    expect(
      await repository.read(accountId: 'account-b', calendarId: 'team-calendar'),
      isNull,
    );
  });

  test('clears only the requested account/calendar cursor and snapshot', () async {
    final repository = SharedPreferencesCalendarSyncStateRepository();
    await repository.write(state(
      accountId: 'account-a',
      calendarId: 'primary',
      token: 'a-primary',
    ));
    await repository.write(state(
      accountId: 'account-b',
      calendarId: 'primary',
      token: 'b-primary',
    ));

    await repository.clear(accountId: 'account-a', calendarId: 'primary');

    expect(
      await repository.read(accountId: 'account-a', calendarId: 'primary'),
      isNull,
    );
    expect(
      (await repository.read(accountId: 'account-b', calendarId: 'primary'))!
          .syncToken,
      'b-primary',
    );
  });

  test('rejects empty identity rather than reading a shared fallback key', () async {
    final repository = SharedPreferencesCalendarSyncStateRepository();

    await expectLater(
      repository.read(accountId: ' ', calendarId: 'primary'),
      throwsArgumentError,
    );
    await expectLater(
      repository.clear(accountId: 'account', calendarId: ''),
      throwsArgumentError,
    );
  });
}

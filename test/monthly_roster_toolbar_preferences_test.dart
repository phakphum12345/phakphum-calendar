import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/ui/monthly_roster_toolbar_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('monthly roster toolbar starts with responsive default when unset', () async {
    expect(await MonthlyRosterToolbarPreferencesStore().load(), isNull);
  });

  test('monthly roster toolbar expansion state persists on this device', () async {
    final store = MonthlyRosterToolbarPreferencesStore();

    await store.save(true);
    expect(await store.load(), isTrue);

    await store.save(false);
    expect(await store.load(), isFalse);
  });
}

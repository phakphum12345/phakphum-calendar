import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/features/schedule/presentation/widgets/roster_display_preferences.dart';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RosterDisplayPreferences', () {
    test('round trips user display settings', () {
      const v = RosterDisplayPreferences(viewMode: 'week', zoom: 1.25, compact: true,
        maxAssignmentsPerDay: 8, showFilters: false, showStatistics: true, showLegend: false, focusMode: true);
      final r = RosterDisplayPreferences.decode(v.encode());
      expect(r.viewMode, 'week'); expect(r.zoom, 1.25); expect(r.compact, isTrue);
      expect(r.maxAssignmentsPerDay, 8); expect(r.showFilters, isFalse);
      expect(r.showStatistics, isTrue); expect(r.showLegend, isFalse);
      expect(r.focusMode, isTrue);
    });
    test('clamps invalid values and falls back for unknown versions', () {
      final r = RosterDisplayPreferences.decode('{"version":1,"viewMode":"bad","zoom":9,"maxAssignmentsPerDay":99}');
      expect(r.viewMode, 'month'); expect(r.zoom, 1.75); expect(r.maxAssignmentsPerDay, 12);
      expect(RosterDisplayPreferences.decode('{"version":2}').zoom, 1);
    });
    test('persists display settings through the preferences store', () async {
      const value = RosterDisplayPreferences(
        viewMode: 'timeline',
        zoom: 1.25,
        compact: true,
        maxAssignmentsPerDay: 6,
        showFilters: false,
        showStatistics: false,
        showLegend: true,
        focusMode: true,
      );
      final store = RosterDisplayPreferencesStore();

      await store.save(value);
      final restored = await store.load();

      expect(restored.viewMode, 'timeline');
      expect(restored.zoom, 1.25);
      expect(restored.compact, isTrue);
      expect(restored.maxAssignmentsPerDay, 6);
      expect(restored.showFilters, isFalse);
      expect(restored.showStatistics, isFalse);
      expect(restored.showLegend, isTrue);
      expect(restored.focusMode, isTrue);
    });
  });
}

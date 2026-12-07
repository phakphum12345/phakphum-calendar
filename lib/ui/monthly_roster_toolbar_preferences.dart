import 'package:shared_preferences/shared_preferences.dart';

/// Device-local expanded/collapsed state for the monthly roster toolbar.
class MonthlyRosterToolbarPreferencesStore {
  static const storageKey = 'monthly_roster.toolbar_expanded.v1';

  Future<bool?> load() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(storageKey);
  }

  Future<void> save(bool expanded) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(storageKey, expanded);
  }
}

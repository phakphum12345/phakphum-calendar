import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Display-only roster preferences; canonical schedule data is never mutated.
class RosterDisplayPreferences {
  const RosterDisplayPreferences({
    this.viewMode = 'month', this.zoom = 1, this.compact = false,
    this.maxAssignmentsPerDay = 3, this.showFilters = true,
    this.showStatistics = true, this.showLegend = true, this.focusMode = false,
  });
  static const storageKey = 'schedule.roster_display.v1';
  final String viewMode;
  final double zoom;
  final bool compact;
  final int maxAssignmentsPerDay;
  final bool showFilters;
  final bool showStatistics;
  final bool showLegend;
  final bool focusMode;

  RosterDisplayPreferences copyWith({
    String? viewMode, double? zoom, bool? compact, int? maxAssignmentsPerDay,
    bool? showFilters, bool? showStatistics, bool? showLegend,
    bool? focusMode,
  }) => RosterDisplayPreferences(
    viewMode: viewMode ?? this.viewMode,
    zoom: (zoom ?? this.zoom).clamp(0.75, 1.75).toDouble(),
    compact: compact ?? this.compact,
    maxAssignmentsPerDay: (maxAssignmentsPerDay ?? this.maxAssignmentsPerDay).clamp(1, 12).toInt(),
    showFilters: showFilters ?? this.showFilters,
    showStatistics: showStatistics ?? this.showStatistics,
    showLegend: showLegend ?? this.showLegend,
    focusMode: focusMode ?? this.focusMode,
  );

  String encode() => jsonEncode({
    'version': 1, 'viewMode': viewMode, 'zoom': zoom, 'compact': compact,
    'maxAssignmentsPerDay': maxAssignmentsPerDay, 'showFilters': showFilters,
    'showStatistics': showStatistics, 'showLegend': showLegend,
    'focusMode': focusMode,
  });

  factory RosterDisplayPreferences.decode(String source) {
    try {
      final v = jsonDecode(source);
      if (v is! Map<String, dynamic> || v['version'] != 1) {
        return const RosterDisplayPreferences();
      }
      const modes = {'month', 'week', 'day', 'year', 'table', 'timeline'};
      return RosterDisplayPreferences(
        viewMode: v['viewMode'] is String && modes.contains(v['viewMode']) ? v['viewMode'] as String : 'month',
        zoom: v['zoom'] is num ? (v['zoom'] as num).toDouble().clamp(0.75, 1.75).toDouble() : 1,
        compact: v['compact'] == true,
        maxAssignmentsPerDay: v['maxAssignmentsPerDay'] is num ? (v['maxAssignmentsPerDay'] as num).toInt().clamp(1, 12).toInt() : 3,
        showFilters: v['showFilters'] is bool ? v['showFilters'] as bool : true,
        showStatistics: v['showStatistics'] is bool ? v['showStatistics'] as bool : true,
        showLegend: v['showLegend'] is bool ? v['showLegend'] as bool : true,
        focusMode: v['focusMode'] == true,
      );
    } on Object {
      return const RosterDisplayPreferences();
    }
  }
}

class RosterDisplayPreferencesStore {
  Future<RosterDisplayPreferences> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(RosterDisplayPreferences.storageKey);
    return raw == null ? const RosterDisplayPreferences() : RosterDisplayPreferences.decode(raw);
  }
  Future<void> save(RosterDisplayPreferences value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(RosterDisplayPreferences.storageKey, value.encode());
  }
}

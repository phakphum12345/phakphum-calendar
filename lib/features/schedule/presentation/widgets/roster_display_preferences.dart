import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Display-only roster preferences; canonical schedule data is never mutated.
class RosterDisplayPreferences {
  const RosterDisplayPreferences({
    this.viewMode = 'month', this.zoom = 1, this.compact = false,
    this.maxAssignmentsPerDay = 3, this.showFilters = true,
    this.showStatistics = true, this.showLegend = true, this.focusMode = false,
    this.employeeColumnWidth = 168,
    this.dateColumnWidth = 136,
    this.shiftColumnWidth = 220,
    this.locationColumnWidth = 180,
    this.tableRowHeight = 56,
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
  final double employeeColumnWidth;
  final double dateColumnWidth;
  final double shiftColumnWidth;
  final double locationColumnWidth;
  final double tableRowHeight;

  RosterDisplayPreferences copyWith({
    String? viewMode, double? zoom, bool? compact, int? maxAssignmentsPerDay,
    bool? showFilters, bool? showStatistics, bool? showLegend,
    bool? focusMode,
    double? employeeColumnWidth,
    double? dateColumnWidth,
    double? shiftColumnWidth,
    double? locationColumnWidth,
    double? tableRowHeight,
  }) => RosterDisplayPreferences(
    viewMode: viewMode ?? this.viewMode,
    zoom: (zoom ?? this.zoom).clamp(0.75, 1.75).toDouble(),
    compact: compact ?? this.compact,
    maxAssignmentsPerDay: (maxAssignmentsPerDay ?? this.maxAssignmentsPerDay).clamp(1, 12).toInt(),
    showFilters: showFilters ?? this.showFilters,
    showStatistics: showStatistics ?? this.showStatistics,
    showLegend: showLegend ?? this.showLegend,
    focusMode: focusMode ?? this.focusMode,
    employeeColumnWidth: (employeeColumnWidth ?? this.employeeColumnWidth)
        .clamp(112, 320).toDouble(),
    dateColumnWidth: (dateColumnWidth ?? this.dateColumnWidth)
        .clamp(96, 240).toDouble(),
    shiftColumnWidth: (shiftColumnWidth ?? this.shiftColumnWidth)
        .clamp(140, 360).toDouble(),
    locationColumnWidth: (locationColumnWidth ?? this.locationColumnWidth)
        .clamp(120, 320).toDouble(),
    tableRowHeight: (tableRowHeight ?? this.tableRowHeight)
        .clamp(40, 100).toDouble(),
  );

  String encode() => jsonEncode({
    'version': 1, 'viewMode': viewMode, 'zoom': zoom, 'compact': compact,
    'maxAssignmentsPerDay': maxAssignmentsPerDay, 'showFilters': showFilters,
    'showStatistics': showStatistics, 'showLegend': showLegend,
    'focusMode': focusMode,
    'employeeColumnWidth': employeeColumnWidth,
    'dateColumnWidth': dateColumnWidth,
    'shiftColumnWidth': shiftColumnWidth,
    'locationColumnWidth': locationColumnWidth,
    'tableRowHeight': tableRowHeight,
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
        employeeColumnWidth: v['employeeColumnWidth'] is num
            ? (v['employeeColumnWidth'] as num).toDouble().clamp(112, 320).toDouble()
            : 168,
        dateColumnWidth: v['dateColumnWidth'] is num
            ? (v['dateColumnWidth'] as num).toDouble().clamp(96, 240).toDouble()
            : 136,
        shiftColumnWidth: v['shiftColumnWidth'] is num
            ? (v['shiftColumnWidth'] as num).toDouble().clamp(140, 360).toDouble()
            : 220,
        locationColumnWidth: v['locationColumnWidth'] is num
            ? (v['locationColumnWidth'] as num).toDouble().clamp(120, 320).toDouble()
            : 180,
        tableRowHeight: v['tableRowHeight'] is num
            ? (v['tableRowHeight'] as num).toDouble().clamp(40, 100).toDouble()
            : 56,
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

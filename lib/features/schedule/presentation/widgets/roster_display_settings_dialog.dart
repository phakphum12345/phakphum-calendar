import 'package:flutter/material.dart';
import 'roster_display_preferences.dart';

class RosterDisplaySettingsDialog extends StatefulWidget {
  const RosterDisplaySettingsDialog({required this.initialPreferences, super.key});
  final RosterDisplayPreferences initialPreferences;
  @override
  State<RosterDisplaySettingsDialog> createState() => _RosterDisplaySettingsDialogState();
}
class _RosterDisplaySettingsDialogState extends State<RosterDisplaySettingsDialog> {
  late RosterDisplayPreferences value = widget.initialPreferences;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Roster display settings'),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Compact layout'), value: value.compact,
          onChanged: (v) => setState(() => value = value.copyWith(compact: v))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show filters'), value: value.showFilters,
          onChanged: (v) => setState(() => value = value.copyWith(showFilters: v))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show statistics'), value: value.showStatistics,
          onChanged: (v) => setState(() => value = value.copyWith(showStatistics: v))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show shift legend'), value: value.showLegend,
          onChanged: (v) => setState(() => value = value.copyWith(showLegend: v))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Focus mode (hide secondary panels)'), value: value.focusMode,
          onChanged: (v) => setState(() => value = value.copyWith(focusMode: v))),
        Text('Grid scale: ${(value.zoom * 100).round()}%'),
        Slider(value: value.zoom, min: 0.75, max: 1.75, divisions: 8,
          onChanged: (v) => setState(() => value = value.copyWith(zoom: v))),
        Text('Assignments per day: ${value.maxAssignmentsPerDay}'),
        Slider(value: value.maxAssignmentsPerDay.toDouble(), min: 1, max: 12, divisions: 11,
          onChanged: (v) => setState(() => value = value.copyWith(maxAssignmentsPerDay: v.round()))),
      ],
    ))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(onPressed: () => Navigator.pop(context, const RosterDisplayPreferences()), child: const Text('Reset')),
      FilledButton(onPressed: () => Navigator.pop(context, value), child: const Text('Apply')),
    ],
  );
}

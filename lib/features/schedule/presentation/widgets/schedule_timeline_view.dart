import 'package:flutter/material.dart';

import '../../domain/schedule_day.dart';
import '../../domain/shift_assignment.dart';

class ScheduleTimelineView extends StatelessWidget {
  const ScheduleTimelineView({
    required this.days,
    required this.assignmentsFor,
    super.key,
  });

  final List<ScheduleDay> days;
  final List<ShiftAssignment> Function(ScheduleDay day) assignmentsFor;

  String _time(Duration value) {
    final hours = (value.inHours % 24).toString().padLeft(2, '0');
    final minutes = (value.inMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const Center(child: Text('No schedule days available.'));
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
            child: Text(
              MaterialLocalizations.of(context).formatFullDate(day.date),
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          for (final assignment in assignmentsFor(day).toList()
            ..sort((a, b) => a.shift.startTime.compareTo(b.shift.startTime)))
            Card(
              margin: const EdgeInsets.symmetric(vertical: 3),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  backgroundColor: Color(assignment.shift.color).withValues(alpha: 0.18),
                  child: Text(assignment.shift.code),
                ),
                title: Text(assignment.employee.displayName),
                subtitle: Text([
                  '${_time(assignment.shift.startTime)}–${_time(assignment.shift.endTime)}',
                  assignment.shift.name,
                  if (assignment.location?.isNotEmpty == true) assignment.location!,
                ].join(' · ')),
                trailing: assignment.remark?.isNotEmpty == true
                    ? Tooltip(message: assignment.remark!, child: const Icon(Icons.notes_outlined))
                    : null,
              ),
            ),
          if (assignmentsFor(day).isEmpty)
            const ListTile(dense: true, title: Text('No assignments')),
        ],
      ],
    );
  }
}

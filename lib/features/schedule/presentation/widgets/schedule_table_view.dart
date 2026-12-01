import 'package:flutter/material.dart';

import '../../domain/schedule_day.dart';
import '../../domain/shift_assignment.dart';

class ScheduleTableView extends StatelessWidget {
  const ScheduleTableView({
    required this.days,
    required this.assignmentsFor,
    super.key,
  });

  final List<ScheduleDay> days;
  final List<ShiftAssignment> Function(ScheduleDay day) assignmentsFor;

  @override
  Widget build(BuildContext context) {
    final rows = <DataRow>[];
    for (final day in days) {
      final assignments = assignmentsFor(day);
      if (assignments.isEmpty) {
        rows.add(DataRow(cells: [
          DataCell(Text(MaterialLocalizations.of(context).formatMediumDate(day.date))),
          const DataCell(Text('—')),
          const DataCell(Text('—')),
          const DataCell(Text('—')),
        ]));
      } else {
        for (final assignment in assignments) {
          rows.add(DataRow(cells: [
            DataCell(Text(MaterialLocalizations.of(context).formatMediumDate(day.date))),
            DataCell(Text('${assignment.shift.code} · ${assignment.shift.name}')),
            DataCell(Text(assignment.employee.displayName)),
            DataCell(Text(assignment.location ?? '—')),
          ]));
        }
      }
    }
    if (rows.isEmpty) return const Center(child: Text('No schedule days available.'));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Date')),
          DataColumn(label: Text('Shift')),
          DataColumn(label: Text('Employee')),
          DataColumn(label: Text('Location')),
        ],
        rows: rows,
      ),
    );
  }
}

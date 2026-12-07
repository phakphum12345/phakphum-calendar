import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/schedule/domain/department.dart';
import 'package:phakphum_calendar/features/schedule/domain/employee.dart';
import 'package:phakphum_calendar/features/schedule/domain/schedule_day.dart';
import 'package:phakphum_calendar/features/schedule/domain/shift.dart';
import 'package:phakphum_calendar/features/schedule/domain/shift_assignment.dart';
import 'package:phakphum_calendar/features/schedule/presentation/widgets/schedule_table_view.dart';
import 'package:phakphum_calendar/features/schedule/presentation/widgets/schedule_timeline_view.dart';

void main() {
  const department = Department(id: 'icu', code: 'ICU', name: 'ICU');
  const employee = Employee(id: 'e1', employeeCode: 'E01', firstName: 'Mali',
    lastName: 'Dee', nickname: 'Mai', department: department, position: 'Nurse');
  const shift = Shift(id: 'm', code: 'M', name: 'Morning', color: 0xFF00897B,
    startTime: Duration(hours: 8), endTime: Duration(hours: 16), workingHours: 8);
  final day = ScheduleDay(date: DateTime(2026, 7, 6),
    assignments: const [ShiftAssignment(employee: employee, shift: shift, location: 'ICU')]);

  testWidgets('table view displays date, shift, employee and location', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ScheduleTableView(
      days: [day], assignmentsFor: (value) => value.assignments,
    ))));
    expect(find.text('Mali Dee (Mai)'), findsOneWidget);
    expect(find.text('M · Morning'), findsOneWidget);
    expect(find.text('ICU'), findsOneWidget);
  });

  testWidgets('timeline view displays shift time and employee', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: ScheduleTimelineView(days: [day], assignmentsFor: (value) => value.assignments),
    ))));
    expect(find.text('Mali Dee (Mai)'), findsOneWidget);
    expect(find.textContaining('08:00–16:00'), findsOneWidget);
  });
}

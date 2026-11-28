import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_day.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_assignment.dart';
import 'package:phakphum_calendar/domain/entities/shift_type.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_calculator.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_fulfillment_evidence.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_profile.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_statement_builder.dart';

void main() {
  const builder = ShiftPayStatementBuilder();
  final day = ScheduleDay(
    date: DateTime(2026, 10, 26),
    assignments: [_assignment()],
  );
  final schedule = Schedule(
    id: 'schedule-a',
    name: 'October roster',
    months: [ScheduleMonth(month: DateTime(2026, 10), days: [day])],
  );

  ShiftPayFulfillmentEvidence evidence({
    String recipient = 'employee-a',
    String employee = 'employee-a',
    String status = 'approved',
    String sync = 'synced',
    DateTime? fulfilledAt,
    bool fulfilled = true,
  }) => ShiftPayFulfillmentEvidence(
    scheduleId: 'schedule-a',
    date: DateTime(2026, 10, 26),
    employeeId: employee,
    shiftTypeId: 'night',
    location: null,
    recipientEmployeeId: recipient,
    transactionStatus: status,
    syncStatus: sync,
    fulfilledAt: fulfilled ? (fulfilledAt ?? DateTime(2026, 10, 27, 8)) : null,
  );

  test('only verified post-shift fulfillment contributes to statement', () {
    final statement = builder.buildFromFulfillmentEvidence(
      statementId: 'verified-fulfillment',
      schedule: schedule,
      scheduleRevision: 'revision-1',
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      fulfillmentEvidence: [evidence()],
    );

    expect(statement.payableCount, 1);
    expect(statement.totalAmount, 750);
  });

  test('calendar sync without explicit fulfillment is not payable', () {
    final statement = builder.buildFromFulfillmentEvidence(
      statementId: 'calendar-only',
      schedule: schedule,
      scheduleRevision: 'revision-1',
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      fulfillmentEvidence: [evidence(fulfilled: false)],
    );
    expect(statement.totalAmount, 0);
    expect(
      statement.lines.single.status,
      ShiftPayStatementLineStatus.notConfirmed,
    );
  });

  test('rejects wrong recipient, unsynced and pre-end fulfillment evidence', () {
    final invalid = [
      evidence(recipient: 'employee-b'),
      evidence(employee: 'employee-b'),
      evidence(sync: 'pending'),
      evidence(status: 'pending_response'),
      evidence(fulfilledAt: DateTime(2026, 10, 27, 7, 59)),
    ];
    final statement = builder.buildFromFulfillmentEvidence(
      statementId: 'invalid-evidence',
      schedule: schedule,
      scheduleRevision: 'revision-1',
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      fulfillmentEvidence: invalid,
    );

    expect(statement.totalAmount, 0);
    expect(
      statement.lines.single.status,
      ShiftPayStatementLineStatus.notConfirmed,
    );
  });
}

ShiftAssignment _assignment() => ShiftAssignment(
  employee: Employee(
    id: 'employee-a',
    employeeCode: 'A',
    firstName: 'Staff',
    lastName: 'A',
    nickname: '',
    department: const Department(
      id: 'department-a',
      code: 'RAD',
      name: 'Radiology',
    ),
    position: 'Technician',
  ),
  shift: const ShiftType(
    id: 'night',
    code: 'N',
    name: 'Night',
    color: 0,
    startTime: Duration(hours: 20),
    endTime: Duration(hours: 8),
    workingHours: 12,
  ),
);

ShiftPayProfile _profile() => ShiftPayProfile(
  id: 'profile-a',
  mode: ShiftPayMode.personal,
  rules: [
    ShiftPayRuleEntry(
      source: ShiftPayRuleSource.personal,
      rule: ShiftPayRule(
        id: 'night-rule',
        employmentType: EmploymentType.salaried,
        dayCategory: WorkDayCategory.regularWeekday,
        shiftTypeId: 'night',
        fixedAmount: 750,
      ),
    ),
  ],
);

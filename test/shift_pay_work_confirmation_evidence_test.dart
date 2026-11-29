import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_day.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_assignment.dart';
import 'package:phakphum_calendar/domain/entities/shift_type.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_calculator.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_profile.dart';
import 'package:phakphum_calendar/domain/services/shift_pay_statement_builder.dart';
import 'package:phakphum_calendar/features/shift_pay/application/shift_pay_work_confirmation_evidence_mapper.dart';

void main() {
  const mapper = ShiftPayWorkConfirmationEvidenceMapper();
  const builder = ShiftPayStatementBuilder();
  final day = ScheduleDay(
    date: DateTime(2026, 10, 26),
    assignments: [_assignment()],
  );
  final scheduleFingerprint = List.filled(64, 'a').join();
  final schedule = Schedule(
    id: 'schedule-a',
    name: 'October roster',
    months: [ScheduleMonth(month: DateTime(2026, 10), days: [day])],
  );

  Map<String, dynamic> confirmation({
    String id = 'confirmation-1',
    String employeeId = 'employee-a',
    String status = 'approved',
    String submitter = 'user-member',
    String? reviewer = 'user-manager',
    String date = '2026-10-26',
    String shiftTypeId = 'night',
    String? location,
    String? submittedAt = '2026-10-27T08:01:00.000000Z',
    String? reviewedAt = '2026-10-27T09:00:00.000000Z',
    String? scheduledEndAt = '2026-10-27T08:00:00.000000Z',
  }) => {
    'id': id,
    'schedule_id': 'schedule-a',
    'schedule_generation': 3,
    'schedule_fingerprint': List.filled(64, 'a').join(),
    'date': date,
    'employee_id': employeeId,
    'shift_type_id': shiftTypeId,
    'location': location,
    'status': status,
    'submitted_by_user_id': submitter,
    'submitted_at': submittedAt,
    'reviewed_by_user_id': reviewer,
    'reviewed_at': reviewedAt,
    'scheduled_end_at': scheduledEndAt,
  };

  test('maps only complete approved work confirmation records', () {
    final evidence = mapper.fromConfirmations([
      confirmation(),
      confirmation(status: 'rejected', id: 'rejected'),
      confirmation(reviewer: null, id: 'unreviewed'),
      confirmation(scheduledEndAt: null, id: 'missing-end'),
    ]);

    expect(evidence, hasLength(2));
    expect(
      evidence.first.confirms(
        scheduleId: schedule.id,
        scheduleGeneration: 3,
        scheduleFingerprint: scheduleFingerprint,
        day: day,
        assignment: day.assignments.single,
      ),
      isTrue,
    );
    expect(
      evidence[1].confirms(
        scheduleId: schedule.id,
        scheduleGeneration: 3,
        scheduleFingerprint: scheduleFingerprint,
        day: day,
        assignment: day.assignments.single,
      ),
      isFalse,
    );
  });

  test('mapper rejects malformed or missing source revision fingerprints', () {
    final malformed = confirmation()..['schedule_fingerprint'] = 'not-a-sha256';
    final missingGeneration = confirmation()..remove('schedule_generation');

    expect(
      mapper.fromConfirmations([malformed, missingGeneration]),
      isEmpty,
    );
  });

  test('approved ordinary work confirmation can confirm without Calendar sync', () {
    final statement = builder.buildFromWorkConfirmationEvidence(
      statementId: 'ordinary-work-confirmation',
      schedule: schedule,
      scheduleRevision: scheduleFingerprint,
      scheduleGeneration: 3,
      scheduleFingerprint: scheduleFingerprint,
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      confirmations: mapper.fromConfirmations([confirmation()]),
    );

    expect(statement.payableCount, 1);
    expect(statement.totalAmount, 750);
    expect(
      statement.lines.single.status,
      ShiftPayStatementLineStatus.payable,
    );
  });

  test('rejects self-review, pre-shift confirmation and wrong assignment identity', () {
    final invalid = mapper.fromConfirmations([
      confirmation(id: 'self-review', reviewer: 'user-member'),
      confirmation(
        id: 'submitted-early',
        submittedAt: '2026-10-27T07:59:00.000000Z',
      ),
      confirmation(
        id: 'reviewed-early',
        reviewedAt: '2026-10-27T07:59:00.000000Z',
      ),
      confirmation(id: 'wrong-date', date: '2026-10-25'),
      confirmation(id: 'wrong-employee', employeeId: 'employee-b'),
      confirmation(id: 'wrong-shift', shiftTypeId: 'morning'),
      confirmation(id: 'wrong-schedule', employeeId: 'employee-a')
        ..['schedule_id'] = 'another-schedule',
    ]);

    final statement = builder.buildFromWorkConfirmationEvidence(
      statementId: 'invalid-work-confirmations',
      schedule: schedule,
      scheduleRevision: scheduleFingerprint,
      scheduleGeneration: 3,
      scheduleFingerprint: scheduleFingerprint,
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      confirmations: invalid,
    );

    expect(statement.totalAmount, 0);
    expect(
      statement.lines.single.status,
      ShiftPayStatementLineStatus.notConfirmed,
    );
  });

  test('stale generation or fingerprint cannot confirm an assignment', () {
    final evidence = mapper.fromConfirmations([confirmation()]);
    final staleGeneration = builder.buildFromWorkConfirmationEvidence(
      statementId: 'stale-generation',
      schedule: schedule,
      scheduleRevision: scheduleFingerprint,
      scheduleGeneration: 4,
      scheduleFingerprint: scheduleFingerprint,
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      confirmations: evidence,
    );
    final staleFingerprint = builder.buildFromWorkConfirmationEvidence(
      statementId: 'stale-fingerprint',
      schedule: schedule,
      scheduleRevision: List.filled(64, 'b').join(),
      scheduleGeneration: 3,
      scheduleFingerprint: List.filled(64, 'b').join(),
      profile: _profile(),
      periodStart: DateTime(2026, 10, 1),
      periodEnd: DateTime(2026, 10, 31),
      generatedAtUtc: DateTime.utc(2026, 11, 1),
      employmentTypeFor: (_) => EmploymentType.salaried,
      confirmations: evidence,
    );

    expect(staleGeneration.lines.single.status, ShiftPayStatementLineStatus.notConfirmed);
    expect(staleFingerprint.lines.single.status, ShiftPayStatementLineStatus.notConfirmed);
  });

  test('maps organization employee-code identity to the canonical employee', () {
    final evidence = mapper.fromConfirmations([
      confirmation(employeeId: 'E001'),
    ]);

    expect(
      evidence.single.confirms(
        scheduleId: schedule.id,
        scheduleGeneration: 3,
        scheduleFingerprint: scheduleFingerprint,
        day: day,
        assignment: day.assignments.single,
      ),
      isTrue,
    );
  });
}

ShiftAssignment _assignment() => ShiftAssignment(
  employee: Employee(
    id: 'employee-a',
    employeeCode: 'E001',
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

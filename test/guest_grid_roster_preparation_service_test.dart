import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/repositories/employee_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/application/guest_grid_roster_preparation_service.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';

void main() {
  const service = GuestGridRosterPreparationService();

  MonthlyRosterParseReport report(List<String> names) {
    return MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'Source roster',
          headerRowIndex: 1,
          assignments: [
            for (var index = 0; index < names.length; index++)
              MonthlyRosterAssignment(
                sectionTitle: 'Source roster',
                rowLabel: 'GEN',
                rowIndex: 2,
                workerName: names[index],
                date: DateTime(2026, 11, index + 1),
                sourceCell: 'B${index + 3}',
              ),
          ],
        ),
      ],
      warnings: const [],
      sourceFingerprint: 'sha256:guest-source',
      sourceSheetCount: 1,
    );
  }

  test('personal mode creates an explicit local owner when source has no names', () async {
    final repository = _MemoryEmployeeRepository();
    final result = await service.prepare(
      report: report(const ['', '  ']),
      employeeRepository: repository,
      mode: GuestGridRosterMode.personal,
    );

    expect(result, isA<Success<GuestGridRosterPreparation>>());
    final prepared = (result as Success<GuestGridRosterPreparation>).value;
    expect(prepared.employees, hasLength(1));
    expect(prepared.employees.single.id, 'guest-grid:personal-owner');
    expect(prepared.employees.single.displayName, 'ส่วนตัว');
    expect(prepared.defaultEmployeeId, prepared.employees.single.id);
    expect(prepared.report.assignments, hasLength(2));
    expect(repository.values, hasLength(1));
  });

  test('personal mode requires one explicit worker when source contains multiple names', () async {
    final repository = _MemoryEmployeeRepository();
    final result = await service.prepare(
      report: report(const ['นาย ก', 'นาย ข']),
      employeeRepository: repository,
      mode: GuestGridRosterMode.personal,
    );

    expect(result, isA<ValidationFailure<GuestGridRosterPreparation>>());
    expect(repository.values, isEmpty);
  });

  test('personal mode filters the report to the selected source worker', () async {
    final repository = _MemoryEmployeeRepository();
    final result = await service.prepare(
      report: report(const ['นาย ก', 'นาย ข', 'นาย ก']),
      employeeRepository: repository,
      mode: GuestGridRosterMode.personal,
      selectedWorkerName: 'นาย ก',
    );

    expect(result, isA<Success<GuestGridRosterPreparation>>());
    final prepared = (result as Success<GuestGridRosterPreparation>).value;
    expect(prepared.employees, hasLength(1));
    expect(prepared.employees.single.displayName, 'นาย ก');
    expect(prepared.defaultEmployeeId, prepared.employees.single.id);
    expect(
      prepared.report.assignments.map((assignment) => assignment.workerName),
      ['นาย ก', 'นาย ก'],
    );
    expect(repository.values, hasLength(1));
  });

  test('group mode creates source-observed candidates without preselecting one', () async {
    final repository = _MemoryEmployeeRepository();
    final result = await service.prepare(
      report: report(const ['นาย ก', 'นาย ข', ' นาย ก ']),
      employeeRepository: repository,
      mode: GuestGridRosterMode.group,
    );

    expect(result, isA<Success<GuestGridRosterPreparation>>());
    final prepared = (result as Success<GuestGridRosterPreparation>).value;
    expect(prepared.employees, hasLength(2));
    expect(prepared.defaultEmployeeId, isNull);
    expect(prepared.report.assignments, hasLength(3));
    expect(repository.values, hasLength(2));
  });

  test('existing guest employee details remain unchanged on later imports', () async {
    final repository = _MemoryEmployeeRepository();
    final first = await service.prepare(
      report: report(const ['นาย ก']),
      employeeRepository: repository,
      mode: GuestGridRosterMode.group,
    );
    final original = (first as Success<GuestGridRosterPreparation>)
        .value.employees.single;
    final edited = original.copyWith(
      nickname: 'ชื่อที่ผู้ใช้แก้',
      alternateNames: 'ชื่อเล่นเดิม',
    );
    repository.values[edited.id] = edited;

    final second = await service.prepare(
      report: report(const ['นาย ก']),
      employeeRepository: repository,
      mode: GuestGridRosterMode.group,
    );
    expect(second, isA<Success<GuestGridRosterPreparation>>());
    final retained = (second as Success<GuestGridRosterPreparation>)
        .value.employees.single;
    expect(retained.nickname, 'ชื่อที่ผู้ใช้แก้');
    expect(retained.alternateNames, 'ชื่อเล่นเดิม');
  });
}

class _MemoryEmployeeRepository implements EmployeeRepository {
  final Map<String, Employee> values = {};

  @override
  Future<Result<void>> delete(String id) async {
    values.remove(id);
    return const Success(null);
  }

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async =>
      Success([
        for (final employee in values.values)
          if (!activeOnly || employee.active) employee,
      ]);

  @override
  Future<Result<Employee?>> findById(String id) async =>
      Success(values[id]);

  @override
  Future<Result<List<Employee>>> search(String query) async {
    final normalized = query.toLowerCase();
    return Success([
      for (final employee in values.values)
        if (employee.matches(normalized)) employee,
    ]);
  }

  @override
  Future<Result<Employee>> save(Employee employee) async {
    values[employee.id] = employee;
    return Success(employee);
  }

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async {
    for (final employee in employees) {
      values[employee.id] = employee;
    }
    return Success(List.unmodifiable(employees));
  }
}

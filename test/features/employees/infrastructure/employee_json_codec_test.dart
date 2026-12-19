import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/employee_json_codec.dart';

void main() {
  const codec = EmployeeJsonCodec();

  test('organization membership department identity is transient and not persisted', () {
    const employee = Employee(
      id: 'employee-1',
      employeeCode: 'EMP-001',
      firstName: 'Somchai',
      lastName: 'Example',
      nickname: '',
      department: Department(
        id: 'local-department-id',
        code: 'LOCAL',
        name: 'Local department',
      ),
      position: 'Staff',
      organizationDepartmentId: 'organization-department-uuid',
      organizationDepartmentCode: 'RAD',
      organizationDepartmentName: 'Radiology',
      organizationDepartmentIsActive: false,
    );

    final encoded = codec.encode([employee]);
    final document = jsonDecode(encoded) as Map<String, dynamic>;
    final serializedEmployee =
        (document['employees'] as List<dynamic>).single as Map<String, dynamic>;
    final decoded = codec.decode(encoded).single;

    expect(
      serializedEmployee.containsKey('organizationDepartmentId'),
      isFalse,
    );
    expect(
      serializedEmployee['department']['id'],
      'local-department-id',
    );
    expect(decoded.organizationDepartmentId, isNull);
    expect(decoded.organizationDepartmentCode, isNull);
    expect(decoded.organizationDepartmentName, isNull);
    expect(decoded.organizationDepartmentIsActive, isNull);
    expect(decoded.department.id, 'local-department-id');
  });
}

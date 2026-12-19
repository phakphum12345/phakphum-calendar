import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/repositories/employee_repository.dart';
import 'package:phakphum_calendar/features/admin/domain/organization_admin_gateway.dart';
import 'package:phakphum_calendar/features/employees/application/employee_directory_scope_service.dart';

void main() {
  late _MemoryEmployeeRepository personal;
  late _MemoryEmployeeRepository organization;
  late String? owner;
  late List<OrganizationMembership> memberships;
  late List<OrganizationMember> organizationMembers;
  late EmployeeDirectoryScopeService service;

  setUp(() {
    owner = 'account-1';
    personal = _MemoryEmployeeRepository([_employee('personal-1')]);
    organization = _MemoryEmployeeRepository([_employee('org-1')]);
    memberships = [_membership('org-1')];
    organizationMembers = [
      const OrganizationMember(
        userId: 'user-1',
        name: 'Example Employee',
        email: 'employee@example.com',
        employeeId: 'org-1',
        role: 'staff',
        status: 'active',
        departmentId: 'organization-department-uuid',
        departmentCode: 'RAD',
        departmentName: 'Radiology',
        departmentIsActive: true,
      ),
    ];
    service = EmployeeDirectoryScopeService(
      personalRepository: personal,
      membershipsProvider: () async => memberships,
      organizationRepositoryFactory: (id) {
        expect(id, 'org-1');
        return organization;
      },
      ownerNamespaceProvider: () => owner,
      organizationMembersProvider: (id) async {
        expect(id, 'org-1');
        return organizationMembers;
      },
    );
  });

  test('uses personal directory until an organization is explicitly selected',
      () async {
    final result = await service.loadSnapshot();

    expect(result, isA<Success<EmployeeDirectoryScopeSnapshot>>());
    final snapshot =
        (result as Success<EmployeeDirectoryScopeSnapshot>).value;
    expect(snapshot.organizationId, isNull);
    expect(snapshot.employees.map((item) => item.id), ['personal-1']);
    expect(organization.readCount, 0);
  });

  test('loads only the explicitly selected organization directory', () async {
    service.selectOrganization('org-1');

    final result = await service.loadSnapshot();

    expect(result, isA<Success<EmployeeDirectoryScopeSnapshot>>());
    final snapshot =
        (result as Success<EmployeeDirectoryScopeSnapshot>).value;
    expect(snapshot.organizationId, 'org-1');
    expect(snapshot.employees.map((item) => item.id), ['org-1']);
    expect(
      snapshot.employees.single.organizationDepartmentId,
      'organization-department-uuid',
    );
    expect(
      snapshot.employees.single.departmentScopeId,
      'organization-department-uuid',
    );
    expect(snapshot.employees.single.organizationDepartmentCode, 'RAD');
    expect(snapshot.employees.single.organizationDepartmentIsActive, true);
    expect(personal.readCount, 0);
    expect(organization.readCount, 1);
  });

  test('does not attach a department when employee identity is ambiguous', () async {
    service.selectOrganization('org-1');
    organization.employees = [
      _employee('org-a', code: 'DUPLICATE'),
      _employee('org-b', code: 'DUPLICATE'),
    ];
    organizationMembers = [
      const OrganizationMember(
        userId: 'user-1',
        name: 'Member',
        email: 'member@example.com',
        employeeId: 'DUPLICATE',
        role: 'staff',
        status: 'active',
        departmentId: 'server-department',
        departmentCode: 'RAD',
        departmentName: 'Radiology',
        departmentIsActive: true,
      ),
    ];

    final result = await service.loadSnapshot(activeOnly: false);
    final snapshot =
        (result as Success<EmployeeDirectoryScopeSnapshot>).value;

    expect(
      snapshot.employees.map((item) => item.organizationDepartmentId),
      [null, null],
    );
  });

  test('does not attach a department when membership employee IDs are ambiguous', () async {
    service.selectOrganization('org-1');
    organizationMembers = [
      const OrganizationMember(
        userId: 'user-1',
        name: 'First member',
        email: 'first@example.com',
        employeeId: 'org-1',
        role: 'staff',
        status: 'active',
        departmentId: 'department-one',
        departmentCode: 'D1',
        departmentName: 'One',
        departmentIsActive: true,
      ),
      const OrganizationMember(
        userId: 'user-2',
        name: 'Second member',
        email: 'second@example.com',
        employeeId: 'org-1',
        role: 'staff',
        status: 'active',
        departmentId: 'department-two',
        departmentCode: 'D2',
        departmentName: 'Two',
        departmentIsActive: true,
      ),
    ];

    final result = await service.loadSnapshot();
    final snapshot =
        (result as Success<EmployeeDirectoryScopeSnapshot>).value;

    expect(snapshot.employees.single.organizationDepartmentId, isNull);
    expect(snapshot.employees.single.departmentScopeId, 'd1');
  });

  test('organization department changes invalidate an open review snapshot', () async {
    service.selectOrganization('org-1');
    final loaded = await service.loadSnapshot(activeOnly: false);
    final snapshot =
        (loaded as Success<EmployeeDirectoryScopeSnapshot>).value;
    organizationMembers = [
      const OrganizationMember(
        userId: 'user-1',
        name: 'Example Employee',
        email: 'employee@example.com',
        employeeId: 'org-1',
        role: 'staff',
        status: 'active',
        departmentId: 'department-changed',
        departmentCode: 'RAD',
        departmentName: 'Radiology',
        departmentIsActive: true,
      ),
    ];

    final valid = await service.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: {'org-1'},
    );

    expect(valid, isFalse);
  });

  test('retains an archived department mapping for historical review', () async {
    service.selectOrganization('org-1');
    organizationMembers = [
      const OrganizationMember(
        userId: 'user-1',
        name: 'Example Employee',
        email: 'employee@example.com',
        employeeId: 'org-1',
        role: 'staff',
        status: 'active',
        departmentId: 'archived-department',
        departmentCode: 'OLD',
        departmentName: 'Old Department',
        departmentIsActive: false,
      ),
    ];

    final loaded = await service.loadSnapshot(activeOnly: false);
    final snapshot =
        (loaded as Success<EmployeeDirectoryScopeSnapshot>).value;

    expect(snapshot.employees.single.organizationDepartmentId, 'archived-department');
    expect(snapshot.employees.single.organizationDepartmentName, 'Old Department');
    expect(snapshot.employees.single.organizationDepartmentIsActive, isFalse);
  });

  test('fails closed when account changes during organization member mapping', () async {
    final gate = Completer<List<OrganizationMember>>();
    service = EmployeeDirectoryScopeService(
      personalRepository: personal,
      membershipsProvider: () async => memberships,
      organizationRepositoryFactory: (_) => organization,
      ownerNamespaceProvider: () => owner,
      organizationMembersProvider: (_) => gate.future,
    )..selectOrganization('org-1');

    final pending = service.loadSnapshot();
    await Future<void>.delayed(Duration.zero);
    owner = 'account-2';
    gate.complete(organizationMembers);

    final result = await pending;

    expect(result, isA<Failure<EmployeeDirectoryScopeSnapshot>>());
    expect(organization.readCount, 1);
  });

  test('fails closed when organization membership has been revoked', () async {
    service.selectOrganization('org-1');
    memberships = const [];

    final result = await service.loadSnapshot();

    expect(result, isA<Failure<EmployeeDirectoryScopeSnapshot>>());
    expect(organization.readCount, 0);
    expect(personal.readCount, 0);
  });

  test('fails closed when account changes during membership discovery', () async {
    final gate = Completer<List<OrganizationMembership>>();
    service = EmployeeDirectoryScopeService(
      personalRepository: personal,
      membershipsProvider: () => gate.future,
      organizationRepositoryFactory: (_) => organization,
      ownerNamespaceProvider: () => owner,
    )..selectOrganization('org-1');

    final pending = service.loadSnapshot();
    owner = 'account-2';
    gate.complete([_membership('org-1')]);
    final result = await pending;

    expect(result, isA<Failure<EmployeeDirectoryScopeSnapshot>>());
    expect(organization.readCount, 0);
  });

  test('fails closed when scope changes during repository read', () async {
    final gate = Completer<Result<List<Employee>>>();
    organization.onFindAll = () => gate.future;
    service.selectOrganization('org-1');

    final pending = service.loadSnapshot();
    service.selectOrganization(null);
    gate.complete(Success([_employee('org-1')]));
    final result = await pending;

    expect(result, isA<Failure<EmployeeDirectoryScopeSnapshot>>());
  });

  test('review validation rejects a changed directory snapshot', () async {
    service.selectOrganization('org-1');
    final loaded = await service.loadSnapshot(activeOnly: false);
    final snapshot =
        (loaded as Success<EmployeeDirectoryScopeSnapshot>).value;
    organization.employees = [_employee('org-1', name: 'Changed Employee')];

    final valid = await service.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: {'org-1'},
    );

    expect(valid, isFalse);
  });

  test('review validation rejects a newly inactive selected employee', () async {
    service.selectOrganization('org-1');
    final loaded = await service.loadSnapshot(activeOnly: false);
    final snapshot =
        (loaded as Success<EmployeeDirectoryScopeSnapshot>).value;
    organization.employees = [_employee('org-1', active: false)];

    final valid = await service.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: {'org-1'},
    );

    expect(valid, isFalse);
  });

  test('review validation rejects account or scope switching', () async {
    service.selectOrganization('org-1');
    final loaded = await service.loadSnapshot(activeOnly: false);
    final snapshot =
        (loaded as Success<EmployeeDirectoryScopeSnapshot>).value;

    service.selectOrganization(null);
    final scopeValid = await service.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: {'org-1'},
    );
    expect(scopeValid, isFalse);

    service.selectOrganization('org-1');
    owner = 'account-2';
    final accountValid = await service.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: {'org-1'},
    );
    expect(accountValid, isFalse);
  });

  test('active-only filtering does not hide inactive data from fingerprint', () async {
    service.selectOrganization('org-1');
    organization.employees = [
      _employee('org-1'),
      _employee('inactive', active: false),
    ];
    final loaded = await service.loadSnapshot(activeOnly: true);
    final snapshot =
        (loaded as Success<EmployeeDirectoryScopeSnapshot>).value;
    expect(snapshot.employees.map((item) => item.id), ['org-1']);
    final fingerprint = snapshot.directoryFingerprint;

    organization.employees = [_employee('org-1')];
    final valid = await service.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: {'org-1'},
    );

    expect(fingerprint, isNotEmpty);
    expect(valid, isFalse);
  });
}

OrganizationMembership _membership(String id) => OrganizationMembership(
  id: id,
  name: 'Organization $id',
  slug: id,
  employeeId: 'member-1',
  role: 'owner',
);

Employee _employee(
  String id, {
  String name = 'Example Employee',
  String? code,
  bool active = true,
}) => Employee(
  id: id,
  employeeCode: code ?? id,
  firstName: name,
  lastName: 'Surname',
  nickname: name,
  department: const Department(id: 'd1', code: 'D1', name: 'Department'),
  position: 'Staff',
  active: active,
);

class _MemoryEmployeeRepository implements EmployeeRepository {
  _MemoryEmployeeRepository(this.employees);

  List<Employee> employees;
  int readCount = 0;
  Future<Result<List<Employee>>> Function()? onFindAll;

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async {
    readCount++;
    final override = onFindAll;
    if (override != null) return override();
    final values = activeOnly
        ? employees.where((employee) => employee.active).toList()
        : employees;
    return Success(values);
  }

  @override
  Future<Result<Employee?>> findById(String id) async =>
      Success(employees.where((item) => item.id == id).firstOrNull);

  @override
  Future<Result<List<Employee>>> search(String query) async =>
      Success(employees.where((item) => item.matches(query)).toList());

  @override
  Future<Result<Employee>> save(Employee employee) async {
    employees = [
      for (final item in employees)
        if (item.id != employee.id) item,
      employee,
    ];
    return Success(employee);
  }

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async {
    this.employees = List.of(employees);
    return Success(this.employees);
  }

  @override
  Future<Result<void>> delete(String id) async {
    employees = employees.where((item) => item.id != id).toList();
    return const Success(null);
  }
}

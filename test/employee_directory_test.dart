import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_day.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_assignment.dart';
import 'package:phakphum_calendar/domain/entities/shift_type.dart';
import 'package:phakphum_calendar/domain/repositories/employee_repository.dart';
import 'package:phakphum_calendar/features/admin/domain/organization_admin_gateway.dart';
import 'package:phakphum_calendar/features/employees/application/employee_directory_service.dart';
import 'package:phakphum_calendar/features/employees/application/employee_directory_scope_service.dart';
import 'package:phakphum_calendar/features/employees/presentation/controllers/employee_directory_controller.dart';

void main() {
  test('directory de-duplicates and orders canonical employees', () {
    final schedule = _schedule();
    final employees = const EmployeeDirectoryService().employees(schedule);

    expect(employees.map((employee) => employee.id), ['e2', 'e1']);
  });

  test('directory search matches a user-managed alternate employee name', () {
    final controller = EmployeeDirectoryController(schedule: _schedule());
    addTearDown(controller.dispose);

    controller.updateQuery('Former Name');

    expect(controller.employees.map((employee) => employee.id), ['e2']);
  });

  test('directory retains each employee assignment date and shift times', () {
    final schedule = _schedule();
    final assignments = const EmployeeDirectoryService().assignments(
      schedule,
      'e2',
    );

    expect(assignments, hasLength(2));
    expect(assignments.map((assignment) => assignment.date.day), [1, 2]);
    expect(assignments.first.start, DateTime(2026, 7, 1, 8));
    expect(assignments.first.end, DateTime(2026, 7, 1, 16));
  });

  test('controller combines query, department and active filters', () {
    final controller = EmployeeDirectoryController(schedule: _schedule());
    addTearDown(controller.dispose);

    expect(controller.employees, hasLength(1));

    controller.updateActiveOnly(false);
    expect(controller.employees, hasLength(2));

    controller.updateDepartment('radiology');
    controller.updateQuery('som');
    expect(controller.employees.map((employee) => employee.id), ['e1']);

    controller.clearFilters();
    expect(controller.activeOnly, isTrue);
    expect(controller.departmentId, isNull);
    expect(controller.query, isEmpty);
  });

  test('directory switches between personal and verified organization scope', () async {
    const organizationEmployee = Employee(
      id: 'org-e1',
      employeeCode: 'ORG-001',
      firstName: 'Organization',
      lastName: 'Employee',
      nickname: '',
      department: Department(
        id: 'org-dept',
        code: 'ORG',
        name: 'Organization',
      ),
      position: 'Staff',
    );
    final personal = _EmployeeRepository([]);
    final organization = _EmployeeRepository([organizationEmployee]);
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: personal,
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-1',
          name: 'Clinic One',
          slug: 'clinic-one',
          employeeId: 'staff-1',
          role: 'staff',
        ),
      ],
      organizationRepositoryFactory: (id) {
        expect(id, 'org-1');
        return organization;
      },
    );
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.organizationMemberships, hasLength(1));
    expect(await controller.selectOrganization('org-1'), isTrue);
    expect(controller.selectedOrganizationId, 'org-1');
    expect(controller.canEditDirectory, isFalse);
    expect(controller.employees.any((employee) => employee.id == 'org-e1'), isTrue);
    expect(controller.employees.any((employee) => employee.id == 'e1'), isFalse);
    expect(await controller.saveEmployee(organizationEmployee), isFalse);

    expect(await controller.selectOrganization(null), isTrue);
    expect(controller.selectedOrganizationId, isNull);
    expect(controller.canEditDirectory, isTrue);
    expect(controller.employees.any((employee) => employee.id == 'org-e1'), isFalse);
  });

  test('directory rebuilds selected organization repository on account refresh', () async {
    const firstAccountEmployee = Employee(
      id: 'org-a',
      employeeCode: 'A-001',
      firstName: 'Account A',
      lastName: 'Employee',
      nickname: '',
      department: Department(id: 'dept-a', code: 'A', name: 'A'),
      position: 'Staff',
    );
    const secondAccountEmployee = Employee(
      id: 'org-b',
      employeeCode: 'B-001',
      firstName: 'Account B',
      lastName: 'Employee',
      nickname: '',
      department: Department(id: 'dept-b', code: 'B', name: 'B'),
      position: 'Staff',
    );
    var repositoryGeneration = 0;
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: _EmployeeRepository([]),
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-1',
          name: 'Clinic One',
          slug: 'clinic-one',
          employeeId: 'staff-1',
          role: 'staff',
        ),
      ],
      organizationRepositoryFactory: (_) {
        repositoryGeneration++;
        return _EmployeeRepository(
          repositoryGeneration == 1
              ? [firstAccountEmployee]
              : [secondAccountEmployee],
        );
      },
    );
    addTearDown(controller.dispose);

    await controller.load();
    await controller.selectOrganization('org-1');
    expect(controller.employees.any((employee) => employee.id == 'org-a'), isTrue);

    await controller.load();

    expect(repositoryGeneration, 2);
    expect(controller.employees.any((employee) => employee.id == 'org-a'), isFalse);
    expect(controller.employees.any((employee) => employee.id == 'org-b'), isTrue);
  });

  test('directory returns to personal scope after membership is revoked', () async {
    const membership = OrganizationMembership(
      id: 'org-1',
      name: 'Clinic One',
      slug: 'clinic-one',
      employeeId: 'staff-1',
      role: 'staff',
    );
    const organizationEmployee = Employee(
      id: 'org-e1',
      employeeCode: 'ORG-001',
      firstName: 'Organization',
      lastName: 'Employee',
      nickname: '',
      department: Department(
        id: 'org-dept',
        code: 'ORG',
        name: 'Organization',
      ),
      position: 'Staff',
    );
    var memberships = const [membership];
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: _EmployeeRepository([]),
      organizationMembershipsProvider: () async => memberships,
      organizationRepositoryFactory: (_) =>
          _EmployeeRepository([organizationEmployee]),
    );
    addTearDown(controller.dispose);

    await controller.load();
    expect(await controller.selectOrganization('org-1'), isTrue);
    memberships = const [];

    await controller.load();

    expect(controller.selectedOrganizationId, isNull);
    expect(controller.isOrganizationScope, isFalse);
    expect(controller.employees.any((employee) => employee.id == 'org-e1'), isFalse);
    expect(controller.error, contains('สิ้นสุดแล้ว'));
  });


  test('directory scope selection is shared with import snapshot provider', () async {
    const organizationEmployee = Employee(
      id: 'org-e1',
      employeeCode: 'ORG-001',
      firstName: 'Organization',
      lastName: 'Employee',
      nickname: '',
      department: Department(
        id: 'org-dept',
        code: 'ORG',
        name: 'Organization',
      ),
      position: 'Staff',
    );
    final personal = _EmployeeRepository([]);
    final organization = _EmployeeRepository([organizationEmployee]);
    final scopeService = EmployeeDirectoryScopeService(
      personalRepository: personal,
      membershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-1',
          name: 'Clinic One',
          slug: 'clinic-one',
          employeeId: 'staff-1',
          role: 'staff',
        ),
      ],
      organizationRepositoryFactory: (_) => organization,
      ownerNamespaceProvider: () => 'account-1',
    );
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: personal,
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-1',
          name: 'Clinic One',
          slug: 'clinic-one',
          employeeId: 'staff-1',
          role: 'staff',
        ),
      ],
      organizationRepositoryFactory: (_) => organization,
      scopeService: scopeService,
    );
    addTearDown(controller.dispose);
    addTearDown(scopeService.dispose);

    await controller.load();
    expect(await controller.selectOrganization('org-1'), isTrue);
    final snapshotResult = await scopeService.loadSnapshot();

    expect(snapshotResult, isA<Success<EmployeeDirectoryScopeSnapshot>>());
    final snapshot =
        (snapshotResult as Success<EmployeeDirectoryScopeSnapshot>).value;
    expect(snapshot.organizationId, 'org-1');
    expect(snapshot.employees.map((employee) => employee.id), ['org-e1']);
  });

  test('organization directory fails closed if membership discovery goes offline', () async {
    final personal = _EmployeeRepository([_employee]);
    final organization = _EmployeeRepository([
      const Employee(
        id: 'org-e1',
        employeeCode: 'ORG-001',
        firstName: 'Organization',
        lastName: 'Employee',
        nickname: '',
        department: Department(id: 'org-dept', code: 'ORG', name: 'Organization'),
        position: 'Staff',
      ),
    ]);
    var failMemberships = false;
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: personal,
      organizationMembershipsProvider: () async {
        if (failMemberships) throw StateError('offline');
        return const [
          OrganizationMembership(
            id: 'org-1',
            name: 'Clinic One',
            slug: 'clinic-one',
            employeeId: 'staff-1',
            role: 'staff',
          ),
        ];
      },
      organizationRepositoryFactory: (_) => organization,
    );
    addTearDown(controller.dispose);

    await controller.load();
    expect(await controller.selectOrganization('org-1'), isTrue);
    failMemberships = true;
    await controller.load();

    expect(controller.selectedOrganizationId, 'org-1');
    expect(controller.employees, isEmpty);
    expect(controller.employees.any((employee) => employee.id == _employee.id), isFalse);
    expect(controller.error, contains('offline'));
  });


  test('clears the previous organization snapshot before a failed account refresh', () async {
    const oldAccountEmployee = Employee(
      id: 'old-org-employee',
      employeeCode: 'OLD-001',
      firstName: 'Old Account',
      lastName: 'Employee',
      nickname: '',
      department: Department(id: 'dept-old', code: 'OLD', name: 'Old'),
      position: 'Staff',
    );
    var generation = 0;
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: _EmployeeRepository([]),
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-1',
          name: 'Clinic One',
          slug: 'clinic-one',
          employeeId: 'staff-1',
          role: 'staff',
        ),
      ],
      organizationRepositoryFactory: (_) {
        generation++;
        return generation == 1
            ? _EmployeeRepository([oldAccountEmployee])
            : _FailingEmployeeRepository();
      },
    );
    addTearDown(controller.dispose);

    await controller.load();
    await controller.selectOrganization('org-1');
    expect(controller.employees.map((employee) => employee.id), ['old-org-employee']);

    await controller.load();

    expect(controller.employees, isEmpty);
    expect(controller.error, 'organization repository unavailable');
  });

  test('directory refuses an organization not in verified membership list', () async {
    final controller = EmployeeDirectoryController(
      schedule: _schedule(),
      repository: _EmployeeRepository([]),
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-1',
          name: 'Clinic One',
          slug: 'clinic-one',
          employeeId: 'staff-1',
          role: 'staff',
        ),
      ],
      organizationRepositoryFactory: (_) => _EmployeeRepository([]),
    );
    addTearDown(controller.dispose);

    await controller.load();

    expect(await controller.selectOrganization('org-unrelated'), isFalse);
    expect(controller.selectedOrganizationId, isNull);
    expect(controller.error, contains('ไม่มีสิทธิ์'));
  });

  test(
    'directory does not merge different employees with the same name',
    () async {
      const sameNameDifferentEmployee = Employee(
        id: 'e3',
        employeeCode: '003',
        firstName: 'Somchai',
        lastName: 'Dee',
        nickname: '',
        department: Department(id: 'radiology', code: 'RAD', name: 'Radiology'),
        position: 'Technologist',
      );
      final controller = EmployeeDirectoryController(
        schedule: _schedule(),
        repository: _EmployeeRepository([sameNameDifferentEmployee]),
      );
      addTearDown(controller.dispose);

      await controller.load();
      controller.updateActiveOnly(false);

      expect(
        controller.employees
            .where((employee) => employee.firstName == 'Somchai')
            .map((employee) => employee.id),
        unorderedEquals(['e1', 'e3']),
      );
    },
  );
}

Schedule _schedule() {
  const radiology = Department(id: 'radiology', code: 'RAD', name: 'Radiology');
  const emergency = Department(id: 'er', code: 'ER', name: 'Emergency');
  const somchai = Employee(
    id: 'e1',
    employeeCode: '001',
    firstName: 'Somchai',
    lastName: 'Dee',
    nickname: '',
    department: radiology,
    position: 'Technologist',
    active: false,
  );
  const anan = Employee(
    id: 'e2',
    employeeCode: '002',
    firstName: 'Anan',
    lastName: 'Sukjai',
    nickname: 'Nan',
    alternateNames: 'Former Name, Old Record Name',
    department: emergency,
    position: 'Nurse',
  );
  const shift = ShiftType(
    id: 'day',
    code: 'D',
    name: 'Day',
    color: 0xFF00695C,
    startTime: Duration(hours: 8),
    endTime: Duration(hours: 16),
    workingHours: 8,
  );
  return Schedule(
    id: 'schedule',
    name: 'July',
    months: [
      ScheduleMonth(
        month: DateTime(2026, 7),
        days: [
          ScheduleDay(
            date: DateTime(2026, 7, 1),
            assignments: const [
              ShiftAssignment(employee: somchai, shift: shift),
              ShiftAssignment(employee: anan, shift: shift),
            ],
          ),
          ScheduleDay(
            date: DateTime(2026, 7, 2),
            assignments: const [ShiftAssignment(employee: anan, shift: shift)],
          ),
        ],
      ),
    ],
  );
}

class _EmployeeRepository implements EmployeeRepository {
  _EmployeeRepository(this.employees);

  final List<Employee> employees;

  @override
  Future<Result<void>> delete(String id) async => const Success(null);

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async =>
      Success(
        employees.where((employee) => !activeOnly || employee.active).toList(),
      );

  @override
  Future<Result<Employee?>> findById(String id) async =>
      Success(employees.where((employee) => employee.id == id).firstOrNull);

  @override
  Future<Result<Employee>> save(Employee employee) async => Success(employee);

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async =>
      Success(employees);

  @override
  Future<Result<List<Employee>>> search(String query) async =>
      Success(employees.where((employee) => employee.matches(query)).toList());
}

class _FailingEmployeeRepository implements EmployeeRepository {
  @override
  Future<Result<void>> delete(String id) async => const Success(null);

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async =>
      const PersistenceFailure('organization repository unavailable');

  @override
  Future<Result<Employee?>> findById(String id) async => const Success(null);

  @override
  Future<Result<Employee>> save(Employee employee) async =>
      const PersistenceFailure('organization repository unavailable');

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async =>
      const PersistenceFailure('organization repository unavailable');

  @override
  Future<Result<List<Employee>>> search(String query) async =>
      const PersistenceFailure('organization repository unavailable');
}

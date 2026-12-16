import 'package:flutter/foundation.dart';

import '../../../../core/result/result.dart';
import '../../../../core/google/google_scopes.dart';
import '../../../../domain/entities/employee.dart';
import '../../../../domain/entities/schedule.dart';
import '../../../../domain/repositories/employee_repository.dart';
import '../../../../services/google_auth_service.dart';
import '../../../../services/google_api_client.dart';
import '../../application/employee_directory_service.dart';
import '../../application/employee_directory_scope_service.dart';
import '../../infrastructure/google_employee_sync_service.dart';
import '../../../admin/domain/organization_admin_gateway.dart';
import '../../infrastructure/backend_employee_repository.dart';

/// Controls search and filtering for the employee directory.
class EmployeeDirectoryController extends ChangeNotifier {
  EmployeeDirectoryController({
    required Schedule schedule,
    EmployeeRepository? repository,
    GoogleAuthGateway? googleAuth,
    Future<List<OrganizationMembership>> Function()? organizationMembershipsProvider,
    EmployeeRepository Function(String organizationId)? organizationRepositoryFactory,
    EmployeeDirectoryScopeService? scopeService,
    EmployeeDirectoryService service = const EmployeeDirectoryService(),
  }) : this._(
         schedule,
         service,
         repository,
         googleAuth,
         organizationMembershipsProvider,
         organizationRepositoryFactory,
         scopeService,
       );

  EmployeeDirectoryController._(
    this._schedule,
    this._service,
    EmployeeRepository? repository,
    this._googleAuth,
    this._organizationMembershipsProvider,
    this._organizationRepositoryFactory,
    this._scopeService,
  ) : _repository = repository,
      _personalRepository = repository,
      _selectedOrganizationId = _scopeService?.selectedOrganizationId;

  Schedule _schedule;
  final EmployeeDirectoryService _service;
  EmployeeRepository? _repository;
  final EmployeeRepository? _personalRepository;
  final GoogleAuthGateway? _googleAuth;
  final Future<List<OrganizationMembership>> Function()?
  _organizationMembershipsProvider;
  final EmployeeRepository Function(String organizationId)?
  _organizationRepositoryFactory;
  final EmployeeDirectoryScopeService? _scopeService;
  List<OrganizationMembership> _organizationMemberships = const [];
  String? _selectedOrganizationId;
  List<Employee> _repositoryEmployees = const [];
  String _query = '';
  String? _departmentId;
  bool _activeOnly = true;
  bool _loading = false;
  String? _error;

  /// Whether repository work is running.
  bool get loading => _loading;

  /// Available organizations for the current signed-in account.
  List<OrganizationMembership> get organizationMemberships =>
      List.unmodifiable(_organizationMemberships);

  /// Selected organization, or null when using the personal directory.
  String? get selectedOrganizationId => _selectedOrganizationId;

  bool get isOrganizationScope => _selectedOrganizationId != null;

  /// Only organization owners and admins can change the shared directory.
  bool get canEditDirectory {
    if (!isOrganizationScope) return true;
    return _organizationMemberships.any(
      (membership) =>
          membership.id == _selectedOrganizationId &&
          membership.canReviewRequests,
    );
  }

  bool get supportsOrganizationScope =>
      _organizationMembershipsProvider != null &&
      _organizationRepositoryFactory != null;

  /// Controlled repository error, if any.
  String? get error => _error;

  /// Current free-text search.
  String get query => _query;

  /// Selected department identifier, or null for every department.
  String? get departmentId => _departmentId;

  /// Whether inactive employees are excluded.
  bool get activeOnly => _activeOnly;

  /// Departments represented by the current canonical schedule.
  List<String> get departmentIds {
    final values =
        _allEmployees.map((employee) => employee.department.id).toSet().toList()
          ..sort();
    return List.unmodifiable(values);
  }

  /// Employees matching all active filters.
  List<Employee> get employees => List.unmodifiable(
    _allEmployees.where((employee) {
      if (_activeOnly && !employee.active) return false;
      if (_departmentId != null && employee.department.id != _departmentId) {
        return false;
      }
      return employee.matches(_query);
    }),
  );

  List<EmployeeShiftDate> shiftsFor(String employeeId) =>
      _service.assignments(_schedule, employeeId);

  List<Employee> get contactExportCandidates =>
      List.unmodifiable(_allEmployees.where((employee) => employee.active));

  List<Employee> get _allEmployees {
    if (isOrganizationScope) {
      final values = List<Employee>.of(_repositoryEmployees)
        ..sort((left, right) {
          final department = left.department.name.compareTo(
            right.department.name,
          );
          if (department != 0) return department;
          final name = left.displayName.compareTo(right.displayName);
          return name != 0 ? name : left.id.compareTo(right.id);
        });
      return List.unmodifiable(values);
    }
    final persistedByCode = {
      for (final employee in _repositoryEmployees)
        if (_normalize(employee.employeeCode).isNotEmpty)
          _normalize(employee.employeeCode): employee,
    };
    final valuesById = <String, Employee>{};
    for (final scheduled in _service.employees(_schedule)) {
      final code = _normalize(scheduled.employeeCode);
      final persisted =
          (code.isEmpty ? null : persistedByCode[code]) ??
          _repositoryEmployees
              .where((employee) => _sameDirectoryIdentity(employee, scheduled))
              .firstOrNull;
      final selected = persisted ?? scheduled;
      valuesById[selected.id] = selected;
    }
    for (final employee in _repositoryEmployees) {
      valuesById[employee.id] = employee;
    }
    final values = valuesById.values.toList()
      ..sort((left, right) {
        final department = left.department.name.compareTo(
          right.department.name,
        );
        if (department != 0) return department;
        final name = left.displayName.compareTo(right.displayName);
        return name != 0 ? name : left.id.compareTo(right.id);
      });
    return values;
  }

  /// Loads the durable employee directory when configured.
  Future<void> load() async {
    if (_loading) return;
    _setLoading(true);
    try {
      final membershipsProvider = _organizationMembershipsProvider;
      if (membershipsProvider != null) {
        try {
          _organizationMemberships = await membershipsProvider();
          final selectedOrganizationId = _selectedOrganizationId;
          if (selectedOrganizationId != null &&
              !_organizationMemberships.any(
                (membership) => membership.id == selectedOrganizationId,
              )) {
            _selectedOrganizationId = null;
            _scopeService?.selectOrganization(null);
            _repository = _personalRepository;
            _repositoryEmployees = const [];
            _error = 'สิทธิ์เข้าถึงองค์กรนี้สิ้นสุดแล้ว กลับไปใช้ทำเนียบส่วนตัว';
          } else if (selectedOrganizationId != null &&
              _organizationRepositoryFactory != null) {
            // Drop the previous account's snapshot before rebuilding the repo.
            _repositoryEmployees = const [];
            _repository = _organizationRepositoryFactory(
              selectedOrganizationId,
            );
          }
        } catch (error) {
          // Never show personal records under an organization scope label.
          if (_selectedOrganizationId != null) {
            _repository = null;
            _repositoryEmployees = const [];
          }
          _error = 'โหลดรายชื่อองค์กรไม่สำเร็จ: $error';
        }
      }
      final repository = _repository;
      if (repository == null) return;
      final result = await repository.findAll(activeOnly: false);
      switch (result) {
        case Success<List<Employee>>(value: final employees):
          _repositoryEmployees = employees;
        case Failure<List<Employee>>():
          _error = result.message;
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }


  /// Whether this repository can offer an explicit migration from the old device-wide store.
  bool get supportsLegacyDirectoryMigration =>
      !isOrganizationScope && _repository is BackendEmployeeRepository;

  /// Switches between personal and an explicitly selected organization directory.
  /// Only organizations returned by the authenticated membership endpoint are selectable.
  Future<bool> selectOrganization(String? organizationId) async {
    if (_loading || organizationId == _selectedOrganizationId) return false;
    final repositoryFactory = _organizationRepositoryFactory;
    if (organizationId != null &&
        (repositoryFactory == null ||
            !_organizationMemberships.any(
              (membership) => membership.id == organizationId,
            ))) {
      _error = 'บัญชีนี้ไม่มีสิทธิ์เข้าถึงองค์กรที่เลือก';
      notifyListeners();
      return false;
    }
    try {
      final nextRepository = organizationId == null
          ? _personalRepository
          : repositoryFactory!(organizationId);
      if (nextRepository == null) {
        _error = 'ยังไม่ได้ตั้งค่าที่เก็บข้อมูลทำเนียบส่วนตัว';
        notifyListeners();
        return false;
      }
      _setLoading(true);
      _repository = nextRepository;
      _selectedOrganizationId = organizationId;
      _scopeService?.selectOrganization(organizationId);
      _repositoryEmployees = const [];
      _departmentId = null;
      final result = await nextRepository.findAll(activeOnly: false);
      switch (result) {
        case Success<List<Employee>>(value: final employees):
          _repositoryEmployees = employees;
          _error = null;
        case Failure<List<Employee>>():
          _error = result.message;
      }
      return result.isSuccess;
    } catch (error) {
      _error = 'เปิดทำเนียบพนักงานไม่สำเร็จ: $error';
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Reads local data only after the user explicitly requests a preview.
  Future<List<Employee>> loadLegacyMigrationCandidate() async {
    final repository = _repository;
    if (repository is! BackendEmployeeRepository) return const [];
    final result = await repository.loadMigrationCandidate();
    return switch (result) {
      Success<List<Employee>>(value: final employees) => employees,
      Failure<List<Employee>>() => throw StateError(result.message),
    };
  }

  /// Migrates only the exact previewed snapshot after UI confirmation.
  Future<bool> migrateLegacyDirectory(List<Employee> expectedEmployees) async {
    final repository = _repository;
    if (repository is! BackendEmployeeRepository) return false;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final result = await repository.migrateLocalData(
        expectedEmployees: expectedEmployees,
        explicitlyApproved: true,
      );
      switch (result) {
        case Success<List<Employee>>(value: final employees):
          _repositoryEmployees = employees;
        case Failure<List<Employee>>():
          _error = result.message;
      }
      return result.isSuccess;
    } catch (error) {
      _error = 'ย้ายทำเนียบพนักงานไม่สำเร็จ: $error';
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Creates or replaces an employee through the repository.
  Future<bool> saveEmployee(Employee employee) async {
    if (!canEditDirectory) {
      _error = 'เฉพาะเจ้าขององค์กรหรือผู้ดูแลองค์กรเท่านั้นที่แก้ไขทำเนียบร่วมได้';
      notifyListeners();
      return false;
    }
    final repository = _repository;
    if (repository == null) {
      _error = 'Employee persistence is not configured.';
      notifyListeners();
      return false;
    }
    _loading = true;
    _error = null;
    notifyListeners();
    final result = await repository.save(employee);
    switch (result) {
      case Success<Employee>():
        final values = List<Employee>.of(_repositoryEmployees);
        final index = values.indexWhere((item) => item.id == employee.id);
        if (index == -1) {
          values.add(employee);
        } else {
          values[index] = employee;
        }
        _repositoryEmployees = List.unmodifiable(values);
      case Failure<Employee>():
        _error = result.message;
    }
    _loading = false;
    notifyListeners();
    return result.isSuccess;
  }

  /// Merges this device's directory into the signed-in account's private Drive
  /// app-data file, then publishes the merged directory back to both locations.
  Future<String> syncWithGoogle() async {
    final repository = _repository;
    final auth = _googleAuth;
    if (isOrganizationScope) {
      throw StateError('ทำเนียบองค์กรใช้การซิงค์ผ่าน Laravel ไม่ใช้ Google Drive ส่วนตัว');
    }
    if (repository == null || auth == null || !auth.isSignedIn) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อนซิงค์รายชื่อ');
    }
    _setLoading(true);
    GoogleApiClient? client;
    try {
      client = await auth.clientFor(GoogleScopes.employeeDirectory);
      final localResult = await repository.findAll(activeOnly: false);
      if (localResult case Failure<List<Employee>>()) {
        throw StateError(localResult.message);
      }
      final localEmployees = (localResult as Success<List<Employee>>).value;
      final cloud = GoogleEmployeeSyncService(client);
      final remoteEmployees = await cloud.download();
      final mergedByCode = <String, Employee>{};
      for (final employee in remoteEmployees) {
        mergedByCode[_directoryKey(employee)] = employee;
      }
      for (final employee in _service.employees(_schedule)) {
        final duplicateKey = mergedByCode.entries
            .where((entry) => _sameDirectoryIdentity(entry.value, employee))
            .map((entry) => entry.key)
            .firstOrNull;
        if (duplicateKey != null) continue;
        mergedByCode.putIfAbsent(_directoryKey(employee), () => employee);
      }
      for (final employee in localEmployees) {
        final duplicateKey = mergedByCode.entries
            .where((entry) => _sameDirectoryIdentity(entry.value, employee))
            .map((entry) => entry.key)
            .firstOrNull;
        if (duplicateKey != null) mergedByCode.remove(duplicateKey);
        mergedByCode[_directoryKey(employee)] = employee;
      }
      final merged = mergedByCode.values.toList()
        ..sort(
          (left, right) => left.employeeCode.compareTo(right.employeeCode),
        );
      final saved = await repository.saveAll(merged);
      if (saved case Failure<List<Employee>>()) {
        throw StateError(saved.message);
      }
      await cloud.upload(merged);
      _repositoryEmployees = List.unmodifiable(merged);
      _error = null;
      _loading = false;
      notifyListeners();
      return 'ซิงค์รายชื่อ ${merged.length} รายการกับบัญชี Google สำเร็จ '
          '(หากข้อมูลรหัสเดียวกันต่างกัน จะใช้ข้อมูลในอุปกรณ์นี้)';
    } catch (error) {
      _error = 'ซิงค์รายชื่อไม่สำเร็จ: $error';
      _loading = false;
      notifyListeners();
      rethrow;
    } finally {
      client?.close();
    }
  }

  /// Reads Google Contacts for a user-reviewed import preview.
  Future<List<Employee>> previewGoogleContactsImport() async {
    final auth = _googleAuth;
    if (isOrganizationScope) {
      throw StateError('การนำเข้า Google Contacts ต้องทำผ่านทำเนียบส่วนตัวก่อน');
    }
    if (auth == null || !auth.isSignedIn) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อนอ่าน Google Contacts');
    }
    _setLoading(true);
    GoogleApiClient? client;
    try {
      client = await auth.clientFor(GoogleScopes.contactTransfer);
      return await GoogleContactsService(client).importableEmployees();
    } catch (error) {
      _error = 'อ่าน Google Contacts ไม่สำเร็จ: $error';
      rethrow;
    } finally {
      client?.close();
      _loading = false;
      notifyListeners();
    }
  }

  /// Imports a previously previewed set and persists it on this device.
  Future<int> importGoogleContacts(List<Employee> incoming) async {
    if (isOrganizationScope) {
      throw StateError('นำเข้า Google Contacts ได้เฉพาะทำเนียบส่วนตัว');
    }
    final repository = _repository;
    if (repository == null) {
      throw StateError('ยังไม่ได้ตั้งค่าที่เก็บข้อมูลรายชื่อ');
    }
    _setLoading(true);
    final current = List<Employee>.of(_allEmployees);
    for (final contact in incoming) {
      final existingIndex = current.indexWhere(
        (employee) => _sameDirectoryIdentity(employee, contact),
      );
      if (existingIndex == -1) {
        current.add(contact);
        continue;
      }
      final existing = current[existingIndex];
      current[existingIndex] = contact.copyWith(
        id: existing.id,
        employeeCode: existing.employeeCode,
        active: existing.active,
        department: contact.department.name == 'Google Contacts'
            ? existing.department
            : contact.department,
      );
    }
    final mergedById = <String, Employee>{
      for (final employee in current) employee.id: employee,
    };
    final merged = mergedById.values.toList();
    final saved = await repository.saveAll(merged);
    if (saved case Failure<List<Employee>>()) {
      _error = 'นำเข้ารายชื่อไม่สำเร็จ: ${saved.message}';
      _loading = false;
      notifyListeners();
      throw StateError(saved.message);
    }
    _repositoryEmployees = List.unmodifiable(merged);
    _error = null;
    _loading = false;
    notifyListeners();
    return incoming.length;
  }

  /// Exports confirmed active directory entries to Google Contacts.
  Future<GoogleContactTransferResult> exportGoogleContacts() async {
    final auth = _googleAuth;
    if (isOrganizationScope) {
      throw StateError('การส่งออก Google Contacts ใช้ได้เฉพาะทำเนียบส่วนตัว');
    }
    if (auth == null || !auth.isSignedIn) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อนส่งออก Google Contacts');
    }
    final candidates = contactExportCandidates;
    _setLoading(true);
    GoogleApiClient? client;
    try {
      client = await auth.clientFor(GoogleScopes.contactTransfer);
      return await GoogleContactsService(client).exportEmployees(candidates);
    } catch (error) {
      _error = 'ส่งออก Google Contacts ไม่สำเร็จ: $error';
      rethrow;
    } finally {
      client?.close();
      _loading = false;
      notifyListeners();
    }
  }

  void _setLoading(bool value) {
    _loading = value;
    _error = null;
    notifyListeners();
  }

  String _normalize(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  String _directoryKey(Employee employee) {
    final code = _normalize(employee.employeeCode);
    return code.isEmpty ? 'id:${employee.id}' : 'code:$code';
  }

  bool _sameDirectoryIdentity(Employee left, Employee right) {
    final leftCode = _normalize(left.employeeCode);
    final rightCode = _normalize(right.employeeCode);
    if (leftCode.isNotEmpty && rightCode.isNotEmpty) {
      return leftCode == rightCode;
    }
    final leftName = _normalize('${left.firstName} ${left.lastName}');
    final rightName = _normalize('${right.firstName} ${right.lastName}');
    return leftName.isNotEmpty && leftName == rightName;
  }

  /// Deactivates an employee without deleting historical identity.
  Future<bool> deactivateEmployee(Employee employee) {
    return saveEmployee(employee.copyWith(active: false));
  }

  /// Replaces the schedule source without retaining stale employees.
  void updateSchedule(Schedule schedule) {
    if (identical(_schedule, schedule)) return;
    _schedule = schedule;
    if (_departmentId != null && !departmentIds.contains(_departmentId)) {
      _departmentId = null;
    }
    notifyListeners();
  }

  /// Updates free-text search.
  void updateQuery(String value) {
    if (_query == value) return;
    _query = value;
    notifyListeners();
  }

  /// Filters by one department, or clears the filter with null.
  void updateDepartment(String? value) {
    if (_departmentId == value) return;
    _departmentId = value;
    notifyListeners();
  }

  /// Toggles exclusion of inactive employees.
  void updateActiveOnly(bool value) {
    if (_activeOnly == value) return;
    _activeOnly = value;
    notifyListeners();
  }

  /// Restores the default directory filters.
  void clearFilters() {
    if (_query.isEmpty && _departmentId == null && _activeOnly) return;
    _query = '';
    _departmentId = null;
    _activeOnly = true;
    notifyListeners();
  }
}

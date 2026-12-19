import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/employee.dart';
import '../../../domain/repositories/employee_repository.dart';
import '../../admin/domain/organization_admin_gateway.dart';

/// Immutable employee-directory view captured for one roster-import review.
class EmployeeDirectoryScopeSnapshot {
  EmployeeDirectoryScopeSnapshot({
    required this.ownerNamespace,
    required this.organizationId,
    required List<Employee> employees,
    required this.directoryFingerprint,
  }) : employees = List.unmodifiable(employees);

  final String? ownerNamespace;
  final String? organizationId;
  final List<Employee> employees;
  final String directoryFingerprint;

  bool get isOrganizationScope => organizationId != null;
}

/// Shares the selected employee-directory scope between the directory screen
/// and every roster-import entry point.
///
/// Organization membership is rechecked for every snapshot. A review can be
/// committed only while the account, selected scope, and complete directory
/// contents still match the snapshot captured when review began.
class EmployeeDirectoryScopeService extends ChangeNotifier {
  EmployeeDirectoryScopeService({
    required this.personalRepository,
    required this.membershipsProvider,
    required this.organizationRepositoryFactory,
    required this.ownerNamespaceProvider,
    this.organizationMembersProvider,
  });

  final EmployeeRepository personalRepository;
  final Future<List<OrganizationMembership>> Function() membershipsProvider;
  final EmployeeRepository Function(String organizationId)
  organizationRepositoryFactory;
  final String? Function() ownerNamespaceProvider;
  final Future<List<OrganizationMember>> Function(String organizationId)?
  organizationMembersProvider;

  String? _selectedOrganizationId;

  String? get selectedOrganizationId => _selectedOrganizationId;
  bool get isOrganizationScope => _selectedOrganizationId != null;

  void selectOrganization(String? organizationId) {
    if (_selectedOrganizationId == organizationId) return;
    _selectedOrganizationId = organizationId;
    notifyListeners();
  }

  /// Loads a fresh directory snapshot from the currently selected scope.
  ///
  /// The full directory is fingerprinted before active-only filtering so a
  /// change to an inactive record also invalidates an in-flight review.
  Future<Result<EmployeeDirectoryScopeSnapshot>> loadSnapshot({
    bool activeOnly = true,
  }) async {
    final owner = ownerNamespaceProvider();
    final organizationId = _selectedOrganizationId;
    try {
      final EmployeeRepository repository;
      if (organizationId == null) {
        repository = personalRepository;
      } else {
        if (owner == null || owner.trim().isEmpty) {
          return const ValidationFailure(
            'กรุณาเข้าสู่ระบบก่อนใช้ทำเนียบพนักงานองค์กร',
          );
        }
        final memberships = await membershipsProvider();
        if (ownerNamespaceProvider() != owner ||
            _selectedOrganizationId != organizationId) {
          return const ValidationFailure(
            'บัญชีหรือขอบเขตทำเนียบเปลี่ยนระหว่างโหลดข้อมูล กรุณาลองใหม่',
          );
        }
        if (!memberships.any((item) => item.id == organizationId)) {
          return const ValidationFailure(
            'บัญชีนี้ไม่มีสิทธิ์เข้าถึงทำเนียบองค์กรที่เลือกแล้ว',
          );
        }
        repository = organizationRepositoryFactory(organizationId);
      }

      final result = await repository.findAll(activeOnly: false);
      if (result case Failure<List<Employee>>()) {
        return PersistenceFailure(
          result.message,
          cause: result,
        );
      }
      final employees = (result as Success<List<Employee>>).value;
      if (ownerNamespaceProvider() != owner ||
          _selectedOrganizationId != organizationId) {
        return const ValidationFailure(
          'บัญชีหรือขอบเขตทำเนียบเปลี่ยนระหว่างโหลดข้อมูล กรุณาโหลดใหม่',
        );
      }

      var scopedEmployees = employees;
      if (organizationId != null) {
        final memberships = await membershipsProvider();
        if (ownerNamespaceProvider() != owner ||
            _selectedOrganizationId != organizationId ||
            !memberships.any((item) => item.id == organizationId)) {
          return const ValidationFailure(
            'สิทธิ์เข้าถึงทำเนียบองค์กรเปลี่ยนระหว่างโหลดข้อมูล',
          );
        }

        final loadMembers = organizationMembersProvider;
        if (loadMembers != null) {
          final organizationMembers = await loadMembers(organizationId);
          if (ownerNamespaceProvider() != owner ||
              _selectedOrganizationId != organizationId) {
            return const ValidationFailure(
              'บัญชีหรือขอบเขตทำเนียบเปลี่ยนระหว่างโหลดสมาชิกองค์กร',
            );
          }
          final latestMemberships = await membershipsProvider();
          if (ownerNamespaceProvider() != owner ||
              _selectedOrganizationId != organizationId ||
              !latestMemberships.any((item) => item.id == organizationId)) {
            return const ValidationFailure(
              'สิทธิ์เข้าถึงทำเนียบองค์กรเปลี่ยนระหว่างโหลดสมาชิกองค์กร',
            );
          }
          scopedEmployees = _attachOrganizationDepartments(
            employees,
            organizationMembers,
          );
        }
      }

      final fingerprint = _fingerprint(scopedEmployees);
      final visibleEmployees = activeOnly
          ? scopedEmployees.where((employee) => employee.active).toList()
          : scopedEmployees;
      return Success(
        EmployeeDirectoryScopeSnapshot(
          ownerNamespace: owner,
          organizationId: organizationId,
          employees: visibleEmployees,
          directoryFingerprint: fingerprint,
        ),
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'โหลดทำเนียบพนักงานตามขอบเขตที่เลือกไม่สำเร็จ',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Rejects commit if the account, scope, membership, or directory changed
  /// after the user opened the roster review.
  Future<bool> validateReviewSelection({
    required EmployeeDirectoryScopeSnapshot snapshot,
    required Set<String> selectedEmployeeIds,
  }) async {
    if (_selectedOrganizationId != snapshot.organizationId ||
        ownerNamespaceProvider() != snapshot.ownerNamespace) {
      return false;
    }
    final current = await loadSnapshot(activeOnly: false);
    if (current case Failure<EmployeeDirectoryScopeSnapshot>()) {
      return false;
    }
    final latest =
        (current as Success<EmployeeDirectoryScopeSnapshot>).value;
    if (latest.ownerNamespace != snapshot.ownerNamespace ||
        latest.organizationId != snapshot.organizationId ||
        latest.directoryFingerprint != snapshot.directoryFingerprint) {
      return false;
    }
    final activeIds = latest.employees
        .where((employee) => employee.active)
        .map((employee) => employee.id)
        .toSet();
    return selectedEmployeeIds.every(activeIds.contains);
  }

  /// Attaches organization department UUIDs only through an exact,
  /// unambiguous employee-code ↔ membership employee_id match. Department
  /// names/codes are never used to infer identity.
  List<Employee> _attachOrganizationDepartments(
    List<Employee> employees,
    List<OrganizationMember> members,
  ) {
    final membersByEmployeeId = <String, List<OrganizationMember>>{};
    for (final member in members.where((item) => item.status == 'active')) {
      final employeeId = member.employeeId.trim();
      if (employeeId.isEmpty) continue;
      membersByEmployeeId.putIfAbsent(employeeId, () => []).add(member);
    }

    final employeeCodeCounts = <String, int>{};
    for (final employee in employees) {
      final code = employee.employeeCode.trim();
      if (code.isEmpty) continue;
      employeeCodeCounts.update(code, (count) => count + 1, ifAbsent: () => 1);
    }

    return List.unmodifiable([
      for (final employee in employees)
        if (_hasUniqueOrganizationDepartmentMatch(
          employee,
          employeeCodeCounts,
          membersByEmployeeId,
        ))
          employee.copyWith(
            organizationDepartmentId:
                membersByEmployeeId[employee.employeeCode.trim()]!.single
                    .departmentId,
            organizationDepartmentCode:
                membersByEmployeeId[employee.employeeCode.trim()]!.single
                    .departmentCode,
            organizationDepartmentName:
                membersByEmployeeId[employee.employeeCode.trim()]!.single
                    .departmentName,
            organizationDepartmentIsActive:
                membersByEmployeeId[employee.employeeCode.trim()]!.single
                    .departmentIsActive,
          )
        else
          employee,
    ]);
  }

  bool _hasUniqueOrganizationDepartmentMatch(
    Employee employee,
    Map<String, int> employeeCodeCounts,
    Map<String, List<OrganizationMember>> membersByEmployeeId,
  ) {
    final code = employee.employeeCode.trim();
    if (code.isEmpty || employeeCodeCounts[code] != 1) return false;
    final matches = membersByEmployeeId[code];
    return matches != null &&
        matches.length == 1 &&
        matches.single.departmentId?.trim().isNotEmpty == true;
  }

  String _fingerprint(Iterable<Employee> employees) {
    final ordered = employees.toList()
      ..sort((left, right) => left.id.compareTo(right.id));
    return jsonEncode([
      for (final employee in ordered)
        [
          employee.id,
          employee.employeeCode,
          employee.firstName,
          employee.lastName,
          employee.nickname,
          employee.department.id,
          employee.department.code,
          employee.department.name,
          employee.organizationDepartmentId,
          employee.organizationDepartmentCode,
          employee.organizationDepartmentName,
          employee.organizationDepartmentIsActive,
          employee.position,
          employee.alternateNames,
          employee.active,
        ],
    ]);
  }
}

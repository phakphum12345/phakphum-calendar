import '../../../domain/entities/employee.dart';

enum EmployeeMatchStatus { matched, ambiguous, unmatched }

/// A conservative employee lookup result for roster-import review.
///
/// Only one exact identity match is safe to resolve automatically. Partial
/// matches are suggestions, never an implicit assignment.
class EmployeeMatchResult {
  EmployeeMatchResult({
    required this.status,
    required List<Employee> candidates,
    this.employee,
    this.reason,
  }) : candidates = List.unmodifiable(candidates);

  final EmployeeMatchStatus status;
  final List<Employee> candidates;
  final Employee? employee;
  final String? reason;

  bool get requiresReview => status != EmployeeMatchStatus.matched;
}

/// Resolves imported roster names against the user's employee directory.
///
/// Matching is exact-first and conservative. Inactive employees are excluded,
/// user-maintained alternate names are valid identity evidence, and department
/// conflicts never fall back to a cross-department automatic match.
class EmployeeMatchResolver {
  const EmployeeMatchResolver();

  EmployeeMatchResult resolve({
    required String importedName,
    required Iterable<Employee> employees,
    String? department,
  }) {
    final query = _normalize(importedName);
    if (query.isEmpty) {
      return EmployeeMatchResult(
        status: EmployeeMatchStatus.unmatched,
        candidates: const [],
        reason: 'Employee name is empty',
      );
    }

    final directory = employees
        .where((employee) => employee.active)
        .toList(growable: false);
    final codeMatches = directory
        .where((employee) => _normalize(employee.employeeCode) == query)
        .toList(growable: false);
    if (codeMatches.length == 1) {
      return EmployeeMatchResult(
        status: EmployeeMatchStatus.matched,
        candidates: codeMatches,
        employee: codeMatches.single,
        reason: 'Exact employee code',
      );
    }
    if (codeMatches.length > 1) {
      return EmployeeMatchResult(
        status: EmployeeMatchStatus.ambiguous,
        candidates: codeMatches,
        reason: 'Employee code is not unique',
      );
    }

    final exactNameMatches = directory.where((employee) {
      return _aliases(employee).contains(query);
    }).toList(growable: false);

    if (exactNameMatches.isNotEmpty) {
      final departmentQuery = _normalize(department ?? '');
      if (departmentQuery.isNotEmpty) {
        final departmentMatches = exactNameMatches
            .where(
              (employee) =>
                  _normalize(employee.department.name) == departmentQuery ||
                  _normalize(employee.department.code) == departmentQuery ||
                  _normalize(employee.department.id) == departmentQuery,
            )
            .toList(growable: false);

        if (departmentMatches.isEmpty) {
          return EmployeeMatchResult(
            status: EmployeeMatchStatus.ambiguous,
            candidates: exactNameMatches,
            reason: 'Exact name found, but department does not match',
          );
        }
        if (departmentMatches.length == 1) {
          return EmployeeMatchResult(
            status: EmployeeMatchStatus.matched,
            candidates: departmentMatches,
            employee: departmentMatches.single,
            reason: 'Exact name and department',
          );
        }
        return EmployeeMatchResult(
          status: EmployeeMatchStatus.ambiguous,
          candidates: departmentMatches,
          reason: 'More than one employee has this name in the department',
        );
      }

      if (exactNameMatches.length == 1) {
        return EmployeeMatchResult(
          status: EmployeeMatchStatus.matched,
          candidates: exactNameMatches,
          employee: exactNameMatches.single,
          reason: 'Exact name',
        );
      }
      return EmployeeMatchResult(
        status: EmployeeMatchStatus.ambiguous,
        candidates: exactNameMatches,
        reason: 'More than one employee has this name',
      );
    }

    final suggestions = directory.where((employee) {
      return _aliases(employee).any(
        (alias) => alias.contains(query) || query.contains(alias),
      );
    }).toList(growable: false);

    if (suggestions.isNotEmpty) {
      return EmployeeMatchResult(
        status: EmployeeMatchStatus.ambiguous,
        candidates: suggestions,
        reason: 'Name is similar but not an exact match',
      );
    }

    return EmployeeMatchResult(
      status: EmployeeMatchStatus.unmatched,
      candidates: const [],
      reason: 'No employee matches this name',
    );
  }

  Set<String> _aliases(Employee employee) {
    return {
      _normalize(employee.fullName),
      _normalize(employee.displayName),
      _normalize(employee.nickname),
      for (final alias in employee.aliases) _normalize(alias),
    }..remove('');
  }

  String _normalize(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

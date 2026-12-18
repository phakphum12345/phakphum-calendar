import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/department.dart';
import '../../../domain/entities/employee.dart';
import '../../../domain/repositories/employee_repository.dart';
import '../domain/monthly_roster_section.dart';

enum GuestGridRosterMode { personal, group }

class GuestGridRosterPreparation {
  const GuestGridRosterPreparation({
    required this.report,
    required this.employees,
    this.defaultEmployeeId,
    this.personalSourceName,
  });

  final MonthlyRosterParseReport report;
  final List<Employee> employees;
  final String? defaultEmployeeId;
  final String? personalSourceName;
}

/// Builds a device-local employee candidate set from source-observed names.
///
/// Existing guest employee records are never overwritten. Personal mode only
/// retains one explicitly selected source person; an empty-name source can be
/// assigned to the explicit local "ส่วนตัว" owner. Group mode never chooses
/// employees on the reviewer's behalf.
class GuestGridRosterPreparationService {
  const GuestGridRosterPreparationService();

  static const _localDepartment = Department(
    id: 'guest-grid-source',
    code: 'LOCAL',
    name: 'ข้อมูลจากไฟล์ในอุปกรณ์',
  );

  Future<Result<GuestGridRosterPreparation>> prepare({
    required MonthlyRosterParseReport report,
    required EmployeeRepository employeeRepository,
    required GuestGridRosterMode mode,
    String? selectedWorkerName,
  }) async {
    final names = _distinctWorkerNames(report.assignments);
    String? personalName;
    late final List<Employee> candidates;
    late final String? defaultEmployeeId;
    late final MonthlyRosterParseReport preparedReport;

    if (mode == GuestGridRosterMode.personal) {
      if (names.isEmpty) {
        if (selectedWorkerName?.trim().isNotEmpty == true) {
          return const ValidationFailure(
            'The selected person is not present in the source roster.',
          );
        }
        final owner = _personalOwner();
        candidates = [owner];
        defaultEmployeeId = owner.id;
        personalName = null;
        preparedReport = report;
      } else {
        if (names.length > 1 && selectedWorkerName?.trim().isEmpty != false) {
          return const ValidationFailure(
            'A personal import with multiple source names requires one explicit selection.',
          );
        }
        final requested = selectedWorkerName?.trim();
        final selected = requested == null || requested.isEmpty
            ? names.single
            : names.where(
                (name) => _normalize(name) == _normalize(requested),
              ).firstOrNull;
        if (selected == null) {
          return const ValidationFailure(
            'The selected person is not present in the source roster.',
          );
        }
        final employee = _employeeForName(selected);
        candidates = [employee];
        defaultEmployeeId = employee.id;
        personalName = selected;
        preparedReport = _filterReportToWorker(report, selected);
        if (preparedReport.assignments.isEmpty) {
          return const ValidationFailure(
            'No source assignments matched the selected person.',
          );
        }
      }
    } else {
      if (names.isEmpty) {
        return const ValidationFailure(
          'No worker names were found. Choose Personal mode only when this source belongs to one person, or correct the source identity first.',
        );
      }
      candidates = names.map(_employeeForName).toList(growable: false);
      defaultEmployeeId = null;
      preparedReport = report;
    }

    final existingResult = await employeeRepository.findAll(activeOnly: false);
    if (existingResult case Failure<List<Employee>>()) {
      return PersistenceFailure(
        'Could not load the guest-local employee directory.',
        cause: existingResult,
      );
    }
    final existing = (existingResult as Success<List<Employee>>).value;
    final existingById = {for (final employee in existing) employee.id: employee};
    final missing = candidates
        .where((candidate) => !existingById.containsKey(candidate.id))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      final saved = await employeeRepository.saveAll([...existing, ...missing]);
      if (saved case Failure<List<Employee>>()) {
        return PersistenceFailure(
          'Could not persist source-observed guest employees.',
          cause: saved,
        );
      }
    }

    // Return stable persisted records so prior user edits remain authoritative.
    final persistedById = {
      ...existingById,
      for (final candidate in candidates)
        if (existingById[candidate.id] == null) candidate.id: candidate,
    };
    return Success(
      GuestGridRosterPreparation(
        report: preparedReport,
        employees: List.unmodifiable([
          for (final candidate in candidates) persistedById[candidate.id]!,
        ]),
        defaultEmployeeId: defaultEmployeeId,
        personalSourceName: personalName,
      ),
    );
  }

  List<String> _distinctWorkerNames(Iterable<MonthlyRosterAssignment> values) {
    final byNormalized = <String, String>{};
    for (final assignment in values) {
      final display = assignment.workerName.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (display.isEmpty) continue;
      byNormalized.putIfAbsent(_normalize(display), () => display);
    }
    return List.unmodifiable(byNormalized.values);
  }

  String _normalize(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();

  Employee _employeeForName(String name) {
    final normalized = _normalize(name);
    final digest = sha256.convert(utf8.encode(normalized)).toString();
    return Employee(
      id: 'guest-grid:$digest',
      employeeCode: 'GUEST-${digest.substring(0, 12).toUpperCase()}',
      firstName: name.trim(),
      lastName: '',
      nickname: '',
      department: _localDepartment,
      position: 'บุคลากรจากต้นฉบับในอุปกรณ์',
    );
  }

  Employee _personalOwner() => const Employee(
    id: 'guest-grid:personal-owner',
    employeeCode: 'GUEST-PERSONAL',
    firstName: 'ส่วนตัว',
    lastName: '',
    nickname: '',
    department: _localDepartment,
    position: 'เจ้าของตารางส่วนตัวในอุปกรณ์',
  );

  MonthlyRosterParseReport _filterReportToWorker(
    MonthlyRosterParseReport report,
    String workerName,
  ) {
    final normalized = _normalize(workerName);
    final sections = <MonthlyRosterSection>[];
    for (final section in report.sections) {
      final assignments = section.assignments
          .where((assignment) =>
              _normalize(assignment.workerName) == normalized)
          .toList(growable: false);
      // A date anomaly in an unrelated region must not block the personal
      // import after the reviewer explicitly filtered that region out.
      if (assignments.isEmpty) continue;
      sections.add(
        MonthlyRosterSection(
          title: section.title,
          headerRowIndex: section.headerRowIndex,
          assignments: List.unmodifiable(assignments),
          rowLabels: section.rowLabels,
          dateColumns: section.dateColumns,
          rosterRows: section.rosterRows,
          startDate: section.startDate,
          endDate: section.endDate,
          dateAnomalies: section.dateAnomalies,
          sourceSpreadsheetId: section.sourceSpreadsheetId,
          sourceSheetId: section.sourceSheetId,
          sourceSheetTitle: section.sourceSheetTitle,
          sourcePageIndex: section.sourcePageIndex,
          sourcePageFingerprint: section.sourcePageFingerprint,
          sourceRegionId: section.sourceRegionId,
          sourceRegionStartRow: section.sourceRegionStartRow,
          sourceRegionEndRow: section.sourceRegionEndRow,
          sourceRegionStartColumn: section.sourceRegionStartColumn,
          sourceRegionEndColumn: section.sourceRegionEndColumn,
          sourceCells: section.sourceCells,
          orientation: section.orientation,
          sourceLocationKind: section.sourceLocationKind,
        ),
      );
    }
    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: report.warnings,
      sourceSheetCount: report.sourceSheetCount,
      sheetSummaries: report.sheetSummaries,
      sourceFingerprint: report.sourceFingerprint,
      sourceObservations: report.sourceObservations,
      imageProvenance: report.imageProvenance,
      regionCandidates: report.regionCandidates,
    );
  }
}

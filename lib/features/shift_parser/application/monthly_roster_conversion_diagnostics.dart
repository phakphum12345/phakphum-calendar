import '../../../models/shift.dart';
import '../../../domain/entities/shift_template.dart';
import '../domain/monthly_roster_section.dart';
import 'monthly_roster_section_parser.dart';

/// Result of converting monthly-grid assignments into calendar shifts.
///
/// Unsupported row labels are kept visible instead of disappearing from the
/// conversion count. This report is diagnostic only and never syncs data.
class MonthlyRosterConversionReport {
  const MonthlyRosterConversionReport({
    required this.shifts,
    required this.unconvertedAssignments,
    this.blockingDateAnomalies = const [],
  });

  final List<Shift> shifts;
  final List<MonthlyRosterAssignment> unconvertedAssignments;
  final List<MonthlyRosterDateAnomaly> blockingDateAnomalies;

  bool get hasBlockingDateAnomalies => blockingDateAnomalies.isNotEmpty;

  int get convertedCount => shifts.length;
  int get unconvertedCount => unconvertedAssignments.length;
  bool get hasUnconvertedAssignments => unconvertedAssignments.isNotEmpty;
}

/// Adds a loss-detection pass around the legacy adapter without changing its
/// existing conversion behavior or shift-time rules.
extension MonthlyRosterShiftAdapterDiagnostics on MonthlyRosterShiftAdapter {
  MonthlyRosterConversionReport parseForWorkersWithDiagnostics(
    MonthlyRosterParseReport report, {
    required Iterable<String> targetNames,
    Iterable<ShiftTemplate> shiftTemplates = const [],
    bool includeAllAssignments = false,
    String? personalDisplayName,
    bool exactTargetMatch = false,
  }) {
    final targets = targetNames
        .map(_compact)
        .where((value) => value.length >= 2)
        .toSet();
    if (targets.isEmpty && !includeAllAssignments) {
      return MonthlyRosterConversionReport(
        shifts: [],
        unconvertedAssignments: [],
        blockingDateAnomalies: report.blockingDateAnomalies,
      );
    }

    final eligible = report.sections
        .where((section) => !section.hasBlockingDateAnomalies)
        .expand((section) => section.assignments)
        .where((assignment) {
          if (includeAllAssignments) return true;
          final worker = _compact(assignment.workerName);
          return worker.isNotEmpty &&
              (exactTargetMatch
                  ? targets.contains(worker)
                  : targets.any(worker.contains));
        })
        .toList(growable: false);

    final shifts = parseForWorkers(
      report,
      targetNames: targetNames,
      shiftTemplates: shiftTemplates,
      includeAllAssignments: includeAllAssignments,
      personalDisplayName: personalDisplayName,
      exactTargetMatch: exactTargetMatch,
    );
    final convertedSources = shifts.map((shift) {
      if (shift.sourceSpreadsheetId != null && shift.sourceSheetId != null) {
        return '${shift.sourceSpreadsheetId}|${shift.sourceSheetId}|${shift.cell.toUpperCase()}';
      }
      return shift.cell.toUpperCase();
    }).toSet();
    final unconverted = eligible
        .where((assignment) => !convertedSources.contains(assignment.sourceIdentityKey))
        .toList(growable: false);

    return MonthlyRosterConversionReport(
      shifts: List.unmodifiable(shifts),
      unconvertedAssignments: List.unmodifiable(unconverted),
      blockingDateAnomalies: report.blockingDateAnomalies,
    );
  }

  String _compact(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();
}

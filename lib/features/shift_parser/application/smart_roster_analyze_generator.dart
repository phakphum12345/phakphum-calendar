import '../../../models/shift.dart';

/// Compares the legacy parser with the monthly-grid parser and produces a
/// reviewable merge result. Monthly-only records are candidates for recovery;
/// the analyzer does not write to Google Calendar or mutate the source roster.
class SmartRosterAnalysis {
  const SmartRosterAnalysis({
    required this.mergedShifts,
    required this.recoveredShifts,
    required this.possibleDuplicates,
  });

  final List<Shift> mergedShifts;
  final List<Shift> recoveredShifts;
  final List<SmartRosterDuplicate> possibleDuplicates;

  int get recoveredCount => recoveredShifts.length;
}

class SmartRosterDuplicate {
  const SmartRosterDuplicate({
    required this.legacyShift,
    required this.monthlyShift,
  });

  final Shift legacyShift;
  final Shift monthlyShift;
}

/// Analyze → compare → generate recovered candidates → flag possible duplicates.
class SmartRosterAnalyzeGenerator {
  const SmartRosterAnalyzeGenerator();

  SmartRosterAnalysis analyze({
    required Iterable<Shift> legacyShifts,
    required Iterable<Shift> monthlyShifts,
  }) {
    final monthly = monthlyShifts.toList(growable: false);
    final legacy = legacyShifts.toList(growable: false);
    final mergedBySource = <String, Shift>{};
    final legacyByLogicalCell = <String, Shift>{};
    for (final shift in legacy) {
      mergedBySource.putIfAbsent(shift.sourceIdentityKey, () => shift);
      if (shift.cell.trim().isNotEmpty && shift.sheetTitle.trim().isNotEmpty) {
        legacyByLogicalCell.putIfAbsent(_logicalCellKey(shift), () => shift);
      }
    }

    final recovered = <Shift>[];
    final possibleDuplicates = <SmartRosterDuplicate>[];
    final legacyByDayAndWorker = <String, List<Shift>>{};
    for (final shift in legacy) {
      legacyByDayAndWorker
          .putIfAbsent(_dayWorkerKey(shift), () => <Shift>[])
          .add(shift);
    }

    for (final candidate in monthly) {
      if (mergedBySource.containsKey(candidate.sourceIdentityKey)) continue;

      // The legacy parser may omit spreadsheet/sheet IDs while the monthly
      // parser supplies synthetic local source IDs. Prefer the monthly record
      // (which carries source coordinates) for the same worksheet cell only
      // when date, worker and shift code agree. It is a provenance upgrade,
      // not a recovered second assignment.
      if (candidate.cell.trim().isNotEmpty &&
          candidate.sheetTitle.trim().isNotEmpty) {
        final logicalCellKey = _logicalCellKey(candidate);
        final existingAtCell = legacyByLogicalCell[logicalCellKey];
        if (existingAtCell != null &&
            _dayWorkerKey(existingAtCell) == _dayWorkerKey(candidate) &&
            _normalize(existingAtCell.code) == _normalize(candidate.code)) {
          mergedBySource.remove(existingAtCell.sourceIdentityKey);
          mergedBySource[candidate.sourceIdentityKey] = candidate;
          legacyByLogicalCell[logicalCellKey] = candidate;
          continue;
        }
      }

      final sameDayWorker =
          legacyByDayAndWorker[_dayWorkerKey(candidate)] ?? const <Shift>[];
      if (sameDayWorker.isNotEmpty) {
        possibleDuplicates.add(
          SmartRosterDuplicate(
            legacyShift: sameDayWorker.first,
            monthlyShift: candidate,
          ),
        );
      }

      // Keep the monthly candidate visible for review, but never auto-sync it.
      mergedBySource[candidate.sourceKey] = candidate;
      recovered.add(candidate);
    }

    final merged = mergedBySource.values.toList(growable: false)
      ..sort((a, b) => a.start.compareTo(b.start));
    return SmartRosterAnalysis(
      mergedShifts: List.unmodifiable(merged),
      recoveredShifts: List.unmodifiable(recovered),
      possibleDuplicates: List.unmodifiable(possibleDuplicates),
    );
  }

  String _logicalCellKey(Shift shift) =>
      '${_normalize(shift.sheetTitle)}|${shift.cell.trim().toUpperCase().replaceAll(r'
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
}
, '')}';

  String _dayWorkerKey(Shift shift) =>
      '${shift.start.year}-${shift.start.month}-${shift.start.day}|'
      '${_normalize(shift.assignedName)}';

  String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
}

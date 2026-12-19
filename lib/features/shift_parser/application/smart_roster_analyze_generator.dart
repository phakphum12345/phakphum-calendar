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
    final monthlyByLogicalCell = <String, List<Shift>>{};
    for (final shift in monthly) {
      if (shift.cell.trim().isEmpty || shift.sheetTitle.trim().isEmpty) {
        continue;
      }
      monthlyByLogicalCell
          .putIfAbsent(_logicalCellKey(shift), () => <Shift>[])
          .add(shift);
    }

    // The legacy parser may omit spreadsheet/sheet IDs while the monthly
    // parser supplies synthetic local source IDs. Treat the same worksheet
    // cell as one source only when its date, worker and shift code also agree.
    // This prevents a mixed-parser local import from persisting one assignment
    // twice without collapsing genuinely distinct shifts in the same day.
    final legacy = legacyShifts.where((shift) {
      final candidates = monthlyByLogicalCell[_logicalCellKey(shift)];
      if (candidates == null) return true;
      return !candidates.any(
        (candidate) =>
            _dayWorkerKey(candidate) == _dayWorkerKey(shift) &&
            _normalize(candidate.code) == _normalize(shift.code),
      );
    }).toList(growable: false);

    final mergedBySource = <String, Shift>{};
    for (final shift in legacy) {
      mergedBySource.putIfAbsent(shift.sourceIdentityKey, () => shift);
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

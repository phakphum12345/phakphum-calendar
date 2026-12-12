import '../domain/monthly_roster_section.dart';
import '../domain/grid_roster_import_provenance.dart';

enum RosterRevisionChangeKind {
  unchanged,
  added,
  removed,
  changed,
  ambiguous,
  matchedNeedsReview,
}

class RosterRevisionAssignmentChange {
  const RosterRevisionAssignmentChange({
    required this.kind,
    required this.previousAssignments,
    required this.currentAssignments,
    this.stableSourceKey,
    this.changedFields = const [],
  });

  final RosterRevisionChangeKind kind;
  final String? stableSourceKey;
  final List<MonthlyRosterAssignment> previousAssignments;
  final List<MonthlyRosterAssignment> currentAssignments;
  final List<String> changedFields;

  /// A candidate for reviewer-assisted decision carry-forward, never approval.
  bool get canOfferPriorDecision => kind == RosterRevisionChangeKind.unchanged;
}

class RosterRevisionDiff {
  RosterRevisionDiff({
    required this.previousSourceFingerprint,
    required this.currentSourceFingerprint,
    required List<RosterRevisionAssignmentChange> changes,
  }) : changes = List.unmodifiable(changes);

  final String? previousSourceFingerprint;
  final String? currentSourceFingerprint;
  final List<RosterRevisionAssignmentChange> changes;

  int get unchangedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.unchanged).length;
  int get addedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.added).length;
  int get removedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.removed).length;
  int get changedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.changed).length;
  int get ambiguousCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.ambiguous).length;
  bool get hasAmbiguities => ambiguousCount > 0;

  /// The diff is always a review aid. It never authorizes a Schedule write.
  bool get canCommit => false;
}


class RosterRevisionProvenanceChange {
  const RosterRevisionProvenanceChange({
    required this.kind,
    required this.previousAssignments,
    required this.currentAssignments,
    this.stableSourceKey,
    this.changedFields = const [],
  });

  final RosterRevisionChangeKind kind;
  final String? stableSourceKey;
  final List<GridRosterAssignmentProvenance> previousAssignments;
  final List<MonthlyRosterAssignment> currentAssignments;
  final List<String> changedFields;

  /// Prior reviewer choices are display-only; this result never reapplies them.
  bool get canOfferPriorDecision => false;
}

class RosterRevisionProvenanceDiff {
  RosterRevisionProvenanceDiff({
    required this.previousImportRunId,
    required this.previousSourceFingerprint,
    required this.currentSourceFingerprint,
    required List<RosterRevisionProvenanceChange> changes,
  }) : changes = List.unmodifiable(changes);

  final String previousImportRunId;
  final String previousSourceFingerprint;
  final String? currentSourceFingerprint;
  final List<RosterRevisionProvenanceChange> changes;

  int get matchedNeedsReviewCount => changes
      .where((item) => item.kind == RosterRevisionChangeKind.matchedNeedsReview)
      .length;
  int get addedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.added).length;
  int get removedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.removed).length;
  int get changedCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.changed).length;
  int get ambiguousCount =>
      changes.where((item) => item.kind == RosterRevisionChangeKind.ambiguous).length;
  bool get hasAmbiguities => ambiguousCount > 0;
  bool get canCommit => false;
}

/// Compares two parsed source revisions by stable sheet/page and source-cell
/// identity. Fingerprints are deliberately excluded from the matching key:
/// a revision changes the fingerprint, not necessarily the source location.
class RosterRevisionDiffService {
  const RosterRevisionDiffService();

  RosterRevisionDiff compare({
    required MonthlyRosterParseReport previous,
    required MonthlyRosterParseReport current,
  }) {
    final previousGroups = _group(previous.assignments);
    final currentGroups = _group(current.assignments);
    final keys = <String>{
      ...previousGroups.keys.whereType<String>(),
      ...currentGroups.keys.whereType<String>(),
    }.toList()..sort();

    final changes = <RosterRevisionAssignmentChange>[];
    for (final key in keys) {
      final before = previousGroups[key] ?? const <MonthlyRosterAssignment>[];
      final after = currentGroups[key] ?? const <MonthlyRosterAssignment>[];
      if (before.length > 1 || after.length > 1) {
        changes.add(
          RosterRevisionAssignmentChange(
            kind: RosterRevisionChangeKind.ambiguous,
            stableSourceKey: key,
            previousAssignments: before,
            currentAssignments: after,
            changedFields: const ['duplicate_source_identity'],
          ),
        );
      } else if (before.isEmpty) {
        changes.add(
          RosterRevisionAssignmentChange(
            kind: RosterRevisionChangeKind.added,
            stableSourceKey: key,
            previousAssignments: const [],
            currentAssignments: after,
          ),
        );
      } else if (after.isEmpty) {
        changes.add(
          RosterRevisionAssignmentChange(
            kind: RosterRevisionChangeKind.removed,
            stableSourceKey: key,
            previousAssignments: before,
            currentAssignments: const [],
          ),
        );
      } else {
        final changedFields = _changedFields(before.single, after.single);
        changes.add(
          RosterRevisionAssignmentChange(
            kind: changedFields.isEmpty
                ? RosterRevisionChangeKind.unchanged
                : RosterRevisionChangeKind.changed,
            stableSourceKey: key,
            previousAssignments: before,
            currentAssignments: after,
            changedFields: changedFields,
          ),
        );
      }
    }

    final previousUnkeyed = previous.assignments
        .where((item) => _stableKey(item) == null)
        .toList(growable: false);
    final currentUnkeyed = current.assignments
        .where((item) => _stableKey(item) == null)
        .toList(growable: false);
    for (final item in previousUnkeyed) {
      changes.add(
        RosterRevisionAssignmentChange(
          kind: RosterRevisionChangeKind.ambiguous,
          previousAssignments: [item],
          currentAssignments: const [],
          changedFields: const ['stable_source_identity_missing'],
        ),
      );
    }
    for (final item in currentUnkeyed) {
      changes.add(
        RosterRevisionAssignmentChange(
          kind: RosterRevisionChangeKind.ambiguous,
          previousAssignments: const [],
          currentAssignments: [item],
          changedFields: const ['stable_source_identity_missing'],
        ),
      );
    }

    return RosterRevisionDiff(
      previousSourceFingerprint: previous.sourceFingerprint,
      currentSourceFingerprint: current.sourceFingerprint,
      changes: changes,
    );
  }


  /// Compares a new parse with the last committed import provenance. A
  /// matching coordinate is only a review candidate: prior employee/shift
  /// choices are not re-applied because durable provenance intentionally does
  /// not retain raw worker or shift text.
  RosterRevisionProvenanceDiff compareWithProvenance({
    required GridRosterImportProvenance previous,
    required MonthlyRosterParseReport current,
  }) {
    final previousSections = {
      for (final section in previous.sections) section.sectionId: section,
    };
    final oldGroups = <String, List<GridRosterAssignmentProvenance>>{};
    final oldUnkeyed = <GridRosterAssignmentProvenance>[];
    for (final assignment in previous.assignments) {
      final section = previousSections[assignment.sectionId];
      final key = section == null ? null : _provenanceKey(section, assignment);
      if (key == null) {
        oldUnkeyed.add(assignment);
      } else {
        oldGroups.putIfAbsent(key, () => []).add(assignment);
      }
    }
    final newGroups = _group(current.assignments);
    final keys = <String>{
      ...oldGroups.keys,
      ...newGroups.keys.whereType<String>(),
    }.toList()..sort();
    final changes = <RosterRevisionProvenanceChange>[];

    for (final key in keys) {
      final before = oldGroups[key] ?? const <GridRosterAssignmentProvenance>[];
      final after = newGroups[key] ?? const <MonthlyRosterAssignment>[];
      if (before.length > 1 || after.length > 1) {
        changes.add(
          RosterRevisionProvenanceChange(
            kind: RosterRevisionChangeKind.ambiguous,
            stableSourceKey: key,
            previousAssignments: before,
            currentAssignments: after,
            changedFields: const ['duplicate_source_identity'],
          ),
        );
      } else if (before.isEmpty) {
        changes.add(
          RosterRevisionProvenanceChange(
            kind: RosterRevisionChangeKind.added,
            stableSourceKey: key,
            previousAssignments: const [],
            currentAssignments: after,
          ),
        );
      } else if (after.isEmpty) {
        changes.add(
          RosterRevisionProvenanceChange(
            kind: RosterRevisionChangeKind.removed,
            stableSourceKey: key,
            previousAssignments: before,
            currentAssignments: const [],
          ),
        );
      } else {
        final priorDate = before.single.assignmentDate;
        final currentDate = _dateOnly(after.single.date);
        final dateChanged = priorDate != null && _dateOnly(priorDate) != currentDate;
        changes.add(
          RosterRevisionProvenanceChange(
            kind: dateChanged
                ? RosterRevisionChangeKind.changed
                : RosterRevisionChangeKind.matchedNeedsReview,
            stableSourceKey: key,
            previousAssignments: before,
            currentAssignments: after,
            changedFields: dateChanged
                ? const ['date']
                : const ['employee_and_shift_semantics_require_reconfirmation'],
          ),
        );
      }
    }

    for (final assignment in oldUnkeyed) {
      changes.add(
        RosterRevisionProvenanceChange(
          kind: RosterRevisionChangeKind.ambiguous,
          previousAssignments: [assignment],
          currentAssignments: const [],
          changedFields: const ['stable_source_identity_missing'],
        ),
      );
    }
    for (final assignment in current.assignments.where((item) => _stableKey(item) == null)) {
      changes.add(
        RosterRevisionProvenanceChange(
          kind: RosterRevisionChangeKind.ambiguous,
          previousAssignments: const [],
          currentAssignments: [assignment],
          changedFields: const ['stable_source_identity_missing'],
        ),
      );
    }

    return RosterRevisionProvenanceDiff(
      previousImportRunId: previous.importRunId,
      previousSourceFingerprint: previous.sourceFingerprint,
      currentSourceFingerprint: current.sourceFingerprint,
      changes: changes,
    );
  }

  String? _provenanceKey(
    GridRosterProvenanceSection section,
    GridRosterAssignmentProvenance assignment,
  ) {
    final sheetId = section.sourceSheetId;
    final sheetTitle = section.sourceSheetTitle?.trim() ?? '';
    final sourceCell = assignment.sourceCellReference?.trim() ?? '';
    if (sheetId == null || sheetTitle.isEmpty || sourceCell.isEmpty) return null;
    return [
      section.sourceSpreadsheetId ?? 'local-source',
      sheetId.toString(),
      sheetTitle.toLowerCase(),
      assignment.sourcePageIndex?.toString() ??
          section.sourcePageIndex?.toString() ??
          '',
      section.title.trim().toLowerCase(),
      sourceCell.toUpperCase(),
    ].join('|');
  }

  Map<String, List<MonthlyRosterAssignment>> _group(
    List<MonthlyRosterAssignment> assignments,
  ) {
    final result = <String, List<MonthlyRosterAssignment>>{};
    for (final assignment in assignments) {
      final key = _stableKey(assignment);
      if (key == null) continue;
      result.putIfAbsent(key, () => []).add(assignment);
    }
    return result;
  }

  String? _stableKey(MonthlyRosterAssignment assignment) {
    final sourceCell = assignment.sourceCell.trim();
    final sheetTitle = assignment.sheetTitle?.trim() ?? '';
    final sheetId = assignment.sheetId;
    if (sourceCell.isEmpty || sheetTitle.isEmpty || sheetId == null) return null;
    final pageIndex = assignment.sourceLocation?.pageIndex;
    return [
      assignment.spreadsheetId ?? 'local-source',
      sheetId.toString(),
      sheetTitle.toLowerCase(),
      pageIndex?.toString() ?? '',
      assignment.sectionTitle.trim().toLowerCase(),
      sourceCell.toUpperCase(),
    ].join('|');
  }

  List<String> _changedFields(
    MonthlyRosterAssignment before,
    MonthlyRosterAssignment after,
  ) {
    final changed = <String>[];
    if (_dateOnly(before.date) != _dateOnly(after.date)) changed.add('date');
    if (_normalize(before.workerName) != _normalize(after.workerName)) {
      changed.add('worker_name');
    }
    if (_normalize(before.rowLabel) != _normalize(after.rowLabel)) {
      changed.add('shift_label');
    }
    return List.unmodifiable(changed);
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _normalize(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

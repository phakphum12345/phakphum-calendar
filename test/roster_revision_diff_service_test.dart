import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_revision_diff_service.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  const service = RosterRevisionDiffService();

  MonthlyRosterAssignment assignment({
    String worker = 'A Person',
    String shift = 'GEN',
    DateTime? date,
    String sourceCell = 'B3',
    int? sheetId = 7,
    String sheetTitle = 'December 2569',
    String? spreadsheetId = 'book-1',
    String? spreadsheetId = 'book-1',
    int? pageIndex,
  }) {
    return MonthlyRosterAssignment(
      sectionTitle: 'US Clinic',
      rowLabel: shift,
      rowIndex: 2,
      workerName: worker,
      date: date ?? DateTime(2026, 12, 1),
      sourceCell: sourceCell,
      spreadsheetId: spreadsheetId,
      spreadsheetId: spreadsheetId,
      sheetId: sheetId,
      sheetTitle: sheetTitle,
      sourceLocation: pageIndex == null
          ? null
          : RosterSourceLocation.ocrTextSequence(
              reference: 'OCR-TEXT:R3C2',
              rowIndex: 2,
              columnIndex: 1,
              pageIndex: pageIndex,
            ),
    );
  }

  MonthlyRosterParseReport report(
    List<MonthlyRosterAssignment> assignments, {
    String fingerprint = 'sha256:revision',
  }) => MonthlyRosterParseReport(
    sections: [
      MonthlyRosterSection(
        title: 'US Clinic',
        headerRowIndex: 0,
        assignments: assignments,
        sourceSpreadsheetId: 'book-1',
        sourceSheetId: 7,
        sourceSheetTitle: 'December 2569',
      ),
    ],
    warnings: const [],
    sourceFingerprint: fingerprint,
  );

  GridRosterImportProvenance previousProvenance({
    DateTime? assignmentDate,
    GridRosterReviewDecision decision = GridRosterReviewDecision.include,
  }) {
    final section = GridRosterProvenanceSection(
      sectionId: 'section-1',
      title: 'US Clinic',
      readinessCode: 'ready',
      reasonCodes: const [],
      sourceSpreadsheetId: 'book-1',
      sourceSheetId: 7,
      sourceSheetTitle: 'December 2569',
    );
    final priorAssignment = GridRosterAssignmentProvenance(
      sourceAssignmentId: 'prior-assignment-1',
      sectionId: 'section-1',
      sourceCellReference: 'B3',
      assignmentDate: assignmentDate ?? DateTime.utc(2026, 12, 1),
      canonicalEmployeeId: 'employee-prior',
      shiftTemplateId: 'template-prior',
      shiftRuleKind: GridRosterShiftRuleKind.configuredTemplate,
      reviewDecision: decision,
      reviewerId: 'reviewer-prior',
      reviewedAtUtc: DateTime.utc(2026, 12, 1, 10),
    );
    return GridRosterImportProvenance(
      importRunId: 'prior-run',
      sourceFingerprint: 'sha256:prior-source',
      parserVersion: 'grid-parser/1',
      createdAtUtc: DateTime.utc(2026, 12, 1, 11),
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'v1:prior',
      lifecycle: GridRosterImportLifecycle.committed,
      sections: [section],
      assignments: [priorAssignment],
      diagnostics: const [],
    );
  }

  test('changed source revision date never carries a prior reviewer decision', () {
    final previous = previousProvenance();
    final current = report(
      [assignment(date: DateTime(2026, 12, 2), worker: 'New source value')],
      fingerprint: 'sha256:revised-source',
    );

    final diff = service.compareWithProvenance(
      previous: previous,
      current: current,
    );

    expect(diff.previousImportRunId, 'prior-run');
    expect(diff.previousSourceFingerprint, 'sha256:prior-source');
    expect(diff.currentSourceFingerprint, 'sha256:revised-source');
    expect(diff.changedCount, 1);
    expect(diff.changes.single.kind, RosterRevisionChangeKind.changed);
    expect(diff.changes.single.changedFields, ['date']);
    expect(diff.changes.single.canOfferPriorDecision, isFalse);
    expect(diff.canCommit, isFalse);
    expect(
      diff.changes.single.previousAssignments.single.reviewDecision,
      GridRosterReviewDecision.include,
    );
  });

  test('same source coordinate in a new revision requires semantic reconfirmation', () {
    final previous = previousProvenance();
    final current = report(
      [assignment(worker: 'Different employee text', shift: 'NIGHT')],
      fingerprint: 'sha256:revised-source',
    );

    final diff = service.compareWithProvenance(
      previous: previous,
      current: current,
    );

    expect(diff.matchedNeedsReviewCount, 1);
    expect(
      diff.changes.single.kind,
      RosterRevisionChangeKind.matchedNeedsReview,
    );
    expect(
      diff.changes.single.changedFields,
      ['employee_and_shift_semantics_require_reconfirmation'],
    );
    expect(diff.changes.single.canOfferPriorDecision, isFalse);
    expect(diff.canCommit, isFalse);
    expect(
      diff.changes.single.previousAssignments.single.reviewerId,
      'reviewer-prior',
    );
  });

  GridRosterImportProvenance previousProvenance({
    DateTime? assignmentDate,
  }) {
    final section = GridRosterProvenanceSection(
      sectionId: 'section-1',
      title: 'US Clinic',
      readinessCode: 'ready',
      reasonCodes: const [],
      sourceSpreadsheetId: 'book-1',
      sourceSheetId: 7,
      sourceSheetTitle: 'December 2569',
    );
    final priorAssignment = GridRosterAssignmentProvenance(
      sourceAssignmentId: 'prior-assignment-1',
      sectionId: 'section-1',
      sourceCellReference: 'B3',
      assignmentDate: assignmentDate ?? DateTime.utc(2026, 12, 1),
      canonicalEmployeeId: 'employee-prior',
      shiftTemplateId: 'template-prior',
      shiftRuleKind: GridRosterShiftRuleKind.configuredTemplate,
      reviewDecision: GridRosterReviewDecision.include,
      reviewerId: 'reviewer-prior',
      reviewedAtUtc: DateTime.utc(2026, 12, 1, 10),
    );
    return GridRosterImportProvenance(
      importRunId: 'prior-run',
      sourceFingerprint: 'sha256:prior-source',
      parserVersion: 'grid-parser/1',
      createdAtUtc: DateTime.utc(2026, 12, 1, 11),
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'v1:prior',
      lifecycle: GridRosterImportLifecycle.committed,
      sections: [section],
      assignments: [priorAssignment],
      diagnostics: const [],
    );
  }

  test('changed source revision date never carries a prior reviewer decision', () {
    final previous = previousProvenance();
    final current = report(
      [assignment(date: DateTime(2026, 12, 2), worker: 'New source value')],
      fingerprint: 'sha256:revised-source',
    );

    final diff = service.compareWithProvenance(
      previous: previous,
      current: current,
    );

    expect(diff.previousImportRunId, 'prior-run');
    expect(diff.previousSourceFingerprint, 'sha256:prior-source');
    expect(diff.currentSourceFingerprint, 'sha256:revised-source');
    expect(diff.changedCount, 1);
    expect(diff.changes.single.kind, RosterRevisionChangeKind.changed);
    expect(diff.changes.single.changedFields, ['date']);
    expect(diff.changes.single.canOfferPriorDecision, isFalse);
    expect(diff.canCommit, isFalse);
    expect(
      diff.changes.single.previousAssignments.single.reviewDecision,
      GridRosterReviewDecision.include,
    );
  });

  test('same source coordinate in a new revision requires semantic reconfirmation', () {
    final previous = previousProvenance();
    final current = report(
      [assignment(worker: 'Different employee text', shift: 'NIGHT')],
      fingerprint: 'sha256:revised-source',
    );

    final diff = service.compareWithProvenance(
      previous: previous,
      current: current,
    );

    expect(diff.matchedNeedsReviewCount, 1);
    expect(
      diff.changes.single.kind,
      RosterRevisionChangeKind.matchedNeedsReview,
    );
    expect(
      diff.changes.single.changedFields,
      ['employee_and_shift_semantics_require_reconfirmation'],
    );
    expect(diff.changes.single.canOfferPriorDecision, isFalse);
    expect(diff.canCommit, isFalse);
    expect(
      diff.changes.single.previousAssignments.single.reviewerId,
      'reviewer-prior',
    );
  });

  test('matches unchanged source cells across different content fingerprints', () {
    final diff = service.compare(
      previous: report([assignment()], fingerprint: 'sha256:old'),
      current: report([assignment()], fingerprint: 'sha256:new'),
    );

    expect(diff.unchangedCount, 1);
    expect(diff.changes.single.canOfferPriorDecision, isTrue);
    expect(diff.canCommit, isFalse);
  });

  test('marks semantic changes instead of carrying prior decisions', () {
    final diff = service.compare(
      previous: report([assignment(worker: 'A Person', shift: 'GEN')]),
      current: report([assignment(worker: 'B Person', shift: 'NIGHT')]),
    );

    expect(diff.changedCount, 1);
    expect(
      diff.changes.single.changedFields,
      containsAll(['worker_name', 'shift_label']),
    );
    expect(diff.changes.single.canOfferPriorDecision, isFalse);
  });

  test('reports added and removed source cells separately', () {
    final diff = service.compare(
      previous: report([assignment(sourceCell: 'B3')]),
      current: report([
        assignment(sourceCell: 'B3'),
        assignment(sourceCell: 'C3'),
      ]),
    );

    expect(diff.unchangedCount, 1);
    expect(diff.addedCount, 1);
    expect(diff.removedCount, 0);
  });

  test('blocks duplicate source-cell identities as ambiguous', () {
    final diff = service.compare(
      previous: report([assignment()]),
      current: report([
        assignment(),
        assignment(worker: 'Second person'),
      ]),
    );

    expect(diff.hasAmbiguities, isTrue);
    expect(diff.ambiguousCount, 1);
    expect(diff.changes.single.canOfferPriorDecision, isFalse);
  });

  test('does not match assignments with missing stable source coordinates', () {
    final diff = service.compare(
      previous: report([assignment(sheetId: null)]),
      current: report([assignment(sheetId: null)]),
    );

    expect(diff.ambiguousCount, 2);
    expect(diff.unchangedCount, 0);
  });

  test('keeps the same cell reference on different PDF pages separate', () {
    final diff = service.compare(
      previous: report([
        assignment(pageIndex: 0, sheetTitle: 'Roster.pdf • Page 1'),
        assignment(
          pageIndex: 1,
          sheetTitle: 'Roster.pdf • Page 2',
          worker: 'B Person',
        ),
      ]),
      current: report([
        assignment(pageIndex: 0, sheetTitle: 'Roster.pdf • Page 1'),
        assignment(
          pageIndex: 1,
          sheetTitle: 'Roster.pdf • Page 2',
          worker: 'B Person',
        ),
      ]),
    );

    expect(diff.unchangedCount, 2);
    expect(diff.changes.map((item) => item.stableSourceKey).toSet(), hasLength(2));
  });
}

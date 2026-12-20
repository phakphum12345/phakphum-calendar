import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_review_session.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_safety.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_section_context.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_region_candidate.dart';
import 'package:phakphum_calendar/features/excel_import/domain/worksheet_info.dart';

void main() {
  const builder = GridRosterReviewSessionBuilder();

  test('organization department UUID never matches a coincidental local department key', () {
    final section = _report().sections.single;
    final contextId = GridRosterSectionContext.idFor(section);
    final localCollision = _employee.copyWith(
      id: 'employee-local-collision',
      department: const Department(
        id: 'organization-department-uuid',
        code: 'LOCAL',
        name: 'Local department',
      ),
    );
    final organizationMapped = _employee.copyWith(
      id: 'employee-organization-mapped',
      department: const Department(
        id: 'local-department-key',
        code: 'LOCAL',
        name: 'Local department',
      ),
      organizationDepartmentId: 'organization-department-uuid',
      organizationDepartmentCode: 'RAD',
      organizationDepartmentName: 'Radiology',
      organizationDepartmentIsActive: true,
    );

    final session = builder.build(
      report: _report(),
      employees: [localCollision, organizationMapped],
      shiftTemplates: const [],
      sourceFingerprint: 'source-organization-department',
      targetScheduleId: 'schedule-organization-department',
      targetScheduleRevision: 'revision-organization-department',
      sectionContexts: {
        contextId: GridRosterSectionContext.forSection(
          section: section,
          sourceRevisionFingerprint: 'source-organization-department',
          employeeIds: {
            'employee-local-collision',
            'employee-organization-mapped',
          },
          shiftTemplates: const [],
          calendarSystem: GridRosterCalendarSystem.gregorian,
          timeZone: 'Asia/Bangkok',
          departmentId: 'organization-department-uuid',
          usesOrganizationDepartmentIds: true,
        ),
      },
    );

    expect(
      session.assignments.single.identity.candidates.map((item) => item.employee.id),
      ['employee-organization-mapped'],
    );
  });

  test('section context identity includes PDF page index and source fingerprint', () {
    final firstPage = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetTitle: 'Roster.pdf',
      sourcePageIndex: 0,
      sourcePageFingerprint: 'sha256:page-0',
    );
    final secondPage = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetTitle: 'Roster.pdf',
      sourcePageIndex: 1,
      sourcePageFingerprint: 'sha256:page-1',
    );
    final revisedFirstPage = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetTitle: 'Roster.pdf',
      sourcePageIndex: 0,
      sourcePageFingerprint: 'sha256:page-0-revised',
    );

    expect(
      GridRosterSectionContext.idFor(firstPage),
      isNot(GridRosterSectionContext.idFor(secondPage)),
    );
    expect(
      GridRosterSectionContext.idFor(firstPage),
      isNot(GridRosterSectionContext.idFor(revisedFirstPage)),
    );
  });

  test('section context identity cannot collide on source delimiters', () {
    final first = MonthlyRosterSection(
      title: 'Roster',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetTitle: 'Page|One',
      sourceRegionId: 'Region',
    );
    final second = MonthlyRosterSection(
      title: 'Roster',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetTitle: 'Page',
      sourceRegionId: 'One|Region',
    );

    expect(
      GridRosterSectionContext.idFor(first),
      isNot(GridRosterSectionContext.idFor(second)),
    );
  });


  test('builds an immutable review snapshot with source and target revisions', () {
    final report = _report();
    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-1',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-7',
    );

    expect(session.sourceFingerprint, 'sha256:source-1');
    expect(session.targetScheduleId, 'schedule-1');
    expect(session.targetScheduleRevision, 'revision-7');
    expect(session.sections, hasLength(1));
    expect(session.assignments, hasLength(1));
    expect(
      session.sections.single.assessment.readiness,
      MonthlyRosterSectionReadiness.ready,
    );
    expect(
      session.assignments.single.identity.candidates.single.employee.id,
      'employee-1',
    );
    expect(
      session.assignments.single.shiftRule.status,
      MonthlyRosterShiftRuleStatus.unsupportedLabel,
    );
    expect(session.assignments.single.shiftRule.code, isNull);
    expect(session.requiresHumanReview, isTrue);
    expect(session.canCommit, isFalse);
    expect(session.assignments.single.canCommit, isFalse);
  });

  test('carries immutable worksheet merged-range evidence into review session', () {
    final base = _report();
    final summary = MonthlyRosterSheetScanSummary(
      sheetId: 3,
      title: 'Merged headers',
      hidden: false,
      blockCount: 1,
      assignmentCount: 2,
      warningCount: 0,
      mergedRanges: const [
        WorksheetMergedRangeInfo(
          rangeA1: 'A1:B1',
          startRowIndex: 0,
          startColumnIndex: 0,
          endRowIndex: 0,
          endColumnIndex: 1,
        ),
        WorksheetMergedRangeInfo(
          rangeA1: 'C3:D4',
          startRowIndex: 2,
          startColumnIndex: 2,
          endRowIndex: 3,
          endColumnIndex: 3,
        ),
      ],
    );
    final report = MonthlyRosterParseReport(
      sections: base.sections,
      warnings: base.warnings,
      sourceSheetCount: 4,
      sheetSummaries: [summary],
    );

    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'source-merged-ranges',
      targetScheduleId: 'schedule-merged-ranges',
      targetScheduleRevision: 'revision-merged-ranges',
    );

    expect(session.sheetSummaries, hasLength(1));
    expect(
      session.sheetSummaries.single.mergedRanges
          .map((range) => range.rangeA1),
      ['A1:B1', 'C3:D4'],
    );
    expect(
      () => session.sheetSummaries.add(summary),
      throwsUnsupportedError,
    );
  });

  test('preserves unaccepted source region candidates in the review snapshot', () {
    const region = RosterRegionCandidate(
      id: 'sheet-10:r0-2:c0-7',
      sheetId: 10,
      sheetTitle: 'GEN',
      startRow: 0,
      endRow: 2,
      startColumn: 0,
      endColumn: 7,
      sourceCells: [],
      evidence: ['blank_column_boundary_evidence'],
      blankColumnGaps: [2],
    );
    final base = _report();
    final report = MonthlyRosterParseReport(
      sections: base.sections,
      warnings: base.warnings,
      regionCandidates: const [region],
    );

    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'source-region',
      targetScheduleId: 'schedule-region',
      targetScheduleRevision: 'revision-region',
    );

    expect(session.regionCandidates, hasLength(1));
    expect(session.regionCandidates.single.id, region.id);
    expect(session.regionCandidates.single.blankColumnGaps, [2]);
    expect(session.regionCandidates.single.isAcceptedContext, isFalse);
  });

  test('preserves blocked-section assignments but marks them non-committable', () {
    final report = _report(
      dateAnomalies: const [
        MonthlyRosterDateAnomaly(
          code: 'duplicate_day',
          message: 'Duplicate date column.',
          columnIndex: 18,
          displayedDay: 30,
        ),
      ],
    );

    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'source-2',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-7',
    );

    expect(session.assignments, hasLength(1));
    expect(session.assignments.single.sectionBlocked, isTrue);
    expect(
      session.sections.single.assessment.readiness,
      MonthlyRosterSectionReadiness.blockedDate,
    );
    expect(session.canCommit, isFalse);
  });

  test('isolates staff and shift templates by section context', () {
    final report = _report();
    final section = report.sections.single;
    final contextId = GridRosterSectionContext.idFor(section);
    final scoped = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'source-context',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-7',
      sectionContexts: {
        contextId: GridRosterSectionContext.forSection(
          section: section,
          sourceRevisionFingerprint: 'source-context',
          employeeIds: {'someone-else'},
          shiftTemplates: const [],
          calendarSystem: GridRosterCalendarSystem.thaiBuddhist,
          timeZone: 'Asia/Bangkok',
        ),
      },
    );

    expect(scoped.sections.single.contextConfigured, isTrue);
    expect(
      scoped.sections.single.context?.calendarSystem,
      GridRosterCalendarSystem.thaiBuddhist,
    );
    expect(scoped.assignments.single.identity.candidates, isEmpty);
    expect(scoped.assignments.single.contextId, contextId);
  });


  test('uses independent section context identities for separate PDF pages', () {
    final firstPage = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetId: 0,
      sourceSheetTitle: 'Roster.pdf • Page 1',
      sourcePageIndex: 0,
      sourcePageFingerprint: 'sha256:page-0',
    );
    final secondPage = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: 4,
      assignments: const [],
      sourceSheetId: 1,
      sourceSheetTitle: 'Roster.pdf • Page 2',
      sourcePageIndex: 1,
      sourcePageFingerprint: 'sha256:page-1',
    );

    expect(
      GridRosterSectionContext.idFor(firstPage),
      isNot(GridRosterSectionContext.idFor(secondPage)),
    );
  });

  test('fails closed when context isolation is enabled but section is unmapped', () {
    // An empty map means legacy/unscoped mode. Supplying a non-matching
    // context enables isolation and must not fall back to global records.
    final section = _report().sections.single;
    final isolated = builder.build(
      report: _report(),
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'source-unmapped',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-7',
      sectionContexts: {
        '${GridRosterSectionContext.idFor(section)}|other':
            GridRosterSectionContext.forSection(
              section: section,
              sourceRevisionFingerprint: 'source-unmapped',
              employeeIds: {'employee-1'},
              shiftTemplates: const [],
              calendarSystem: GridRosterCalendarSystem.gregorian,
              timeZone: 'UTC',
            ),
      },
    );

    expect(isolated.sections.single.contextConfigured, isFalse);
    expect(isolated.assignments.single.identity.candidates, isEmpty);
    expect(isolated.assignments.single.shiftRule.code, isNull);
  });


  test('resolves identical shift labels only against each section context', () {
    final base = _report().sections.single;
    final firstAssignment = MonthlyRosterAssignment(
      sectionTitle: 'US Clinic',
      rowLabel: 'GEN',
      rowIndex: 10,
      workerName: 'A Person',
      date: DateTime(2026, 12, 1),
      sourceCell: 'E11',
      sheetId: 0,
      sheetTitle: 'Page A',
    );
    final secondAssignment = MonthlyRosterAssignment(
      sectionTitle: 'US Clinic',
      rowLabel: 'GEN',
      rowIndex: 10,
      workerName: 'A Person',
      date: DateTime(2026, 12, 1),
      sourceCell: 'E11',
      sheetId: 1,
      sheetTitle: 'Page B',
    );
    final firstSection = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: base.headerRowIndex,
      assignments: [firstAssignment],
      dateColumns: base.dateColumns,
      rosterRows: base.rosterRows,
      sourceSheetId: 0,
      sourceSheetTitle: 'Page A',
    );
    final secondSection = MonthlyRosterSection(
      title: 'US Clinic',
      headerRowIndex: base.headerRowIndex,
      assignments: [secondAssignment],
      dateColumns: base.dateColumns,
      rosterRows: base.rosterRows,
      sourceSheetId: 1,
      sourceSheetTitle: 'Page B',
    );
    const dayTemplate = ShiftTemplate(
      id: 'shift-day',
      code: 'GEN',
      name: 'GEN Day',
      shortName: 'GEN-D',
      startTime: Duration(hours: 8),
      endTime: Duration(hours: 16),
      color: 0xff0000ff,
      workingHours: 8,
    );
    const nightTemplate = ShiftTemplate(
      id: 'shift-night',
      code: 'GEN',
      name: 'GEN Night',
      shortName: 'GEN-N',
      startTime: Duration(hours: 20),
      endTime: Duration(hours: 8),
      color: 0xff0000ff,
      workingHours: 12,
    );
    final firstContextId = GridRosterSectionContext.idFor(firstSection);
    final secondContextId = GridRosterSectionContext.idFor(secondSection);

    final session = builder.build(
      report: MonthlyRosterParseReport(
        sections: [firstSection, secondSection],
        warnings: const [],
      ),
      employees: [_employee],
      shiftTemplates: const [dayTemplate, nightTemplate],
      sourceFingerprint: 'sha256:two-contexts',
      targetScheduleId: 'schedule-contexts',
      targetScheduleRevision: 'revision-contexts',
      sectionContexts: {
        firstContextId: GridRosterSectionContext.forSection(
          section: firstSection,
          sourceRevisionFingerprint: 'sha256:two-contexts',
          employeeIds: {'employee-1'},
          shiftTemplates: const [dayTemplate],
          calendarSystem: GridRosterCalendarSystem.gregorian,
          timeZone: 'Asia/Bangkok',
        ),
        secondContextId: GridRosterSectionContext.forSection(
          section: secondSection,
          sourceRevisionFingerprint: 'sha256:two-contexts',
          employeeIds: {'employee-1'},
          shiftTemplates: const [nightTemplate],
          calendarSystem: GridRosterCalendarSystem.thaiBuddhist,
          timeZone: 'Asia/Bangkok',
        ),
      },
    );

    expect(session.sections, hasLength(2));
    expect(session.sections[0].assignments.single.shiftRule.templateId, 'shift-day');
    expect(session.sections[1].assignments.single.shiftRule.templateId, 'shift-night');
    expect(session.sections[0].assignments.single.contextId, firstContextId);
    expect(session.sections[1].assignments.single.contextId, secondContextId);
  });

  test('stale source revision fails closed without reusing employee context', () {
    final report = _report();
    final section = report.sections.single;
    final contextId = GridRosterSectionContext.idFor(section);
    final staleContext = GridRosterSectionContext.forSection(
      section: section,
      sourceRevisionFingerprint: 'sha256:old-source',
      employeeIds: {'employee-1'},
      shiftTemplates: const [],
      calendarSystem: GridRosterCalendarSystem.gregorian,
      timeZone: 'Asia/Bangkok',
    );
    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:new-source',
      targetScheduleId: 'schedule-source-revision',
      targetScheduleRevision: 'revision-source-revision',
      sectionContexts: {contextId: staleContext},
    );
    expect(session.sections.single.contextConfigured, isFalse);
    expect(session.sections.single.context, isNull);
    expect(session.assignments.single.identity.candidates, isEmpty);
    expect(session.assignments.single.sectionBlocked, isTrue);
  });

  test('changed pay or timing invalidates a selected shift-rule fingerprint', () {
    final section = MonthlyRosterSection(
      title: 'Pay-sensitive roster',
      headerRowIndex: 0,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      assignments: [
        MonthlyRosterAssignment(
          sectionTitle: 'Pay-sensitive roster',
          rowLabel: 'GEN',
          rowIndex: 1,
          workerName: 'สมชาย ใจดี',
          date: DateTime(2026, 11, 1),
          sourceCell: 'B2',
        ),
      ],
    );
    const reviewedRule = ShiftTemplate(
      id: 'rule-gen',
      code: 'GEN',
      name: 'GEN Day',
      shortName: 'GEN',
      startTime: Duration(hours: 8),
      endTime: Duration(hours: 16),
      color: 0xff123456,
      workingHours: 8,
      rate: 500,
      location: 'Clinic A',
    );
    final changedRule = reviewedRule.copyWith(
      startTime: const Duration(hours: 9),
      rate: 650,
      location: 'Clinic B',
    );
    final contextId = GridRosterSectionContext.idFor(section);
    final context = GridRosterSectionContext.forSection(
      section: section,
      sourceRevisionFingerprint: 'sha256:rule-source',
      employeeIds: {'employee-1'},
      shiftTemplates: const [reviewedRule],
      calendarSystem: GridRosterCalendarSystem.gregorian,
      timeZone: 'Asia/Bangkok',
    );
    final session = builder.build(
      report: MonthlyRosterParseReport(sections: [section], warnings: const []),
      employees: [_employee],
      shiftTemplates: [changedRule],
      sourceFingerprint: 'sha256:rule-source',
      targetScheduleId: 'schedule-rule-revision',
      targetScheduleRevision: 'revision-rule-revision',
      sectionContexts: {contextId: context},
    );
    expect(session.sections.single.contextConfigured, isFalse);
    expect(session.assignments.single.shiftRule.templateId, isNull);
    expect(session.assignments.single.sectionBlocked, isTrue);
    expect(
      GridRosterSectionContext.fingerprintShiftRules([reviewedRule]),
      isNot(GridRosterSectionContext.fingerprintShiftRules([changedRule])),
    );
  });

  test('date scope rejects assignments outside the discovered section range', () {
    final section = MonthlyRosterSection(
      title: 'Range mismatch',
      headerRowIndex: 0,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      assignments: [
        MonthlyRosterAssignment(
          sectionTitle: 'Range mismatch',
          rowLabel: 'GEN',
          rowIndex: 1,
          workerName: 'สมชาย ใจดี',
          date: DateTime(2026, 12, 1),
          sourceCell: 'B2',
        ),
      ],
    );
    final contextId = GridRosterSectionContext.idFor(section);
    final context = GridRosterSectionContext.forSection(
      section: section,
      sourceRevisionFingerprint: 'sha256:range-source',
      employeeIds: {'employee-1'},
      shiftTemplates: const [],
      calendarSystem: GridRosterCalendarSystem.gregorian,
      timeZone: 'Asia/Bangkok',
    );
    final session = builder.build(
      report: MonthlyRosterParseReport(sections: [section], warnings: const []),
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:range-source',
      targetScheduleId: 'schedule-range',
      targetScheduleRevision: 'revision-range',
      sectionContexts: {contextId: context},
    );
    expect(context.dateScopeStart, isNull);
    expect(context.dateScopeEnd, isNull);
    expect(session.sections.single.contextConfigured, isFalse);
    expect(session.assignments.single.identity.candidates, isEmpty);
    expect(session.assignments.single.sectionBlocked, isTrue);
  });

  test('preserves explicit isolation when every section context is unconfigured', () {
    final isolated = builder.build(
      report: _report(),
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'source-empty-isolation',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-7',
      contextIsolationEnabled: true,
    );

    expect(isolated.contextIsolationEnabled, isTrue);
    expect(isolated.sections.single.contextConfigured, isFalse);
    expect(isolated.assignments.single.identity.candidates, isEmpty);
    expect(isolated.assignments.single.shiftRule.code, isNull);
  });

  test('isolates identical labels across confirmed regions on the same worksheet', () {
    final base = _report().sections.single;
    final secondEmployee = _employee.copyWith(
      id: 'employee-2',
      employeeCode: '002',
    );
    const dayTemplate = ShiftTemplate(
      id: 'region-a-day',
      code: 'GEN',
      name: 'GEN Day',
      shortName: 'GEN-D',
      startTime: Duration(hours: 8),
      endTime: Duration(hours: 16),
      color: 0xff0000ff,
      workingHours: 8,
    );
    const nightTemplate = ShiftTemplate(
      id: 'region-b-night',
      code: 'GEN',
      name: 'GEN Night',
      shortName: 'GEN-N',
      startTime: Duration(hours: 20),
      endTime: Duration(hours: 8),
      color: 0xff0000ff,
      workingHours: 12,
    );
    MonthlyRosterSection section({
      required String regionId,
      required int startColumn,
      required String sourceCell,
      required Employee employee,
    }) => MonthlyRosterSection(
      title: 'GEN November 2026',
      headerRowIndex: base.headerRowIndex,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      dateColumns: base.dateColumns,
      rosterRows: base.rosterRows,
      sourceSpreadsheetId: 'book-1',
      sourceSheetId: 7,
      sourceSheetTitle: 'Sheet A',
      sourceRegionId: regionId,
      sourceRegionStartRow: 0,
      sourceRegionEndRow: 4,
      sourceRegionStartColumn: startColumn,
      sourceRegionEndColumn: startColumn + 4,
      assignments: [
        MonthlyRosterAssignment(
          sectionTitle: 'GEN November 2026',
          rowLabel: 'GEN',
          rowIndex: 3,
          workerName: employee.fullName,
          date: DateTime(2026, 11, 1),
          sourceCell: sourceCell,
          sheetId: 7,
          sheetTitle: 'Sheet A',
        ),
      ],
    );

    final regionA = section(
      regionId: 'sheet-7:r0-4:c0-4',
      startColumn: 0,
      sourceCell: 'B4',
      employee: _employee,
    );
    final regionB = section(
      regionId: 'sheet-7:r0-4:c6-10',
      startColumn: 6,
      sourceCell: 'H4',
      employee: secondEmployee,
    );
    final regionAContextId = GridRosterSectionContext.idFor(regionA);
    final regionBContextId = GridRosterSectionContext.idFor(regionB);
    final session = builder.build(
      report: MonthlyRosterParseReport(
        sections: [regionA, regionB],
        warnings: const [],
      ),
      employees: [_employee, secondEmployee],
      shiftTemplates: const [dayTemplate, nightTemplate],
      sourceFingerprint: 'sha256:same-sheet-two-regions',
      targetScheduleId: 'schedule-two-regions',
      targetScheduleRevision: 'revision-two-regions',
      sectionContexts: {
        regionAContextId: GridRosterSectionContext.forSection(
          section: regionA,
          sourceRevisionFingerprint: 'sha256:same-sheet-two-regions',
          employeeIds: const {'employee-1'},
          shiftTemplates: const [dayTemplate],
          calendarSystem: GridRosterCalendarSystem.gregorian,
          timeZone: 'Asia/Bangkok',
        ),
        regionBContextId: GridRosterSectionContext.forSection(
          section: regionB,
          sourceRevisionFingerprint: 'sha256:same-sheet-two-regions',
          employeeIds: const {'employee-2'},
          shiftTemplates: const [nightTemplate],
          calendarSystem: GridRosterCalendarSystem.thaiBuddhist,
          timeZone: 'Asia/Bangkok',
        ),
      },
    );

    expect(session.sections, hasLength(2));
    expect(regionAContextId, isNot(regionBContextId));
    expect(
      GridRosterSectionContext.sourceRegionIdentityFor(regionA),
      isNot(GridRosterSectionContext.sourceRegionIdentityFor(regionB)),
    );
    expect(
      session.sections[0].assignments.single.identity.candidates
          .map((candidate) => candidate.employee.id),
      ['employee-1'],
    );
    expect(
      session.sections[1].assignments.single.identity.candidates
          .map((candidate) => candidate.employee.id),
      ['employee-2'],
    );
    expect(
      session.sections[0].assignments.single.shiftRule.templateId,
      'region-a-day',
    );
    expect(
      session.sections[1].assignments.single.shiftRule.templateId,
      'region-b-night',
    );
    expect(session.sections[0].context?.calendarSystem,
      GridRosterCalendarSystem.gregorian);
    expect(session.sections[1].context?.calendarSystem,
      GridRosterCalendarSystem.thaiBuddhist);
  });

  test('rejects missing source or target revision evidence', () {
    expect(
      () => builder.build(
        report: _report(),
        employees: [_employee],
        shiftTemplates: const [],
        sourceFingerprint: ' ',
        targetScheduleId: 'schedule-1',
        targetScheduleRevision: 'revision-7',
      ),
      throwsArgumentError,
    );
    expect(
      () => builder.build(
        report: _report(),
        employees: [_employee],
        shiftTemplates: const [],
        sourceFingerprint: 'source-1',
        targetScheduleId: 'schedule-1',
        targetScheduleRevision: ' ',
      ),
      throwsArgumentError,
    );
  });
}

MonthlyRosterParseReport _report({
  List<MonthlyRosterDateAnomaly> dateAnomalies = const [],
}) {
  return MonthlyRosterParseReport(
    sections: [
      MonthlyRosterSection(
        title: 'GEN November 2026',
        headerRowIndex: 1,
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
        dateAnomalies: dateAnomalies,
        assignments: [
          MonthlyRosterAssignment(
            sectionTitle: 'GEN November 2026',
            rowLabel: 'GEN',
            rowIndex: 2,
            workerName: 'สมชาย ใจดี',
            date: DateTime(2026, 11, 1),
            sourceCell: 'B3',
          ),
        ],
      ),
    ],
    warnings: const [],
  );
}

const _department = Department(id: 'd1', code: 'D1', name: 'Department');
const _employee = Employee(
  id: 'employee-1',
  employeeCode: '001',
  firstName: 'สมชาย',
  lastName: 'ใจดี',
  nickname: 'ชาย',
  department: _department,
  position: 'Staff',
);

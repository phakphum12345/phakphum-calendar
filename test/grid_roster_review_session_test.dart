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
        contextId: GridRosterSectionContext(
          id: contextId,
          employeeIds: {
            'employee-local-collision',
            'employee-organization-mapped',
          },
          shiftTemplateIds: const {},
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
        contextId: GridRosterSectionContext(
          id: contextId,
          employeeIds: {'someone-else'},
          shiftTemplateIds: {},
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
        '${GridRosterSectionContext.idFor(section)}|other': GridRosterSectionContext(
          id: '${GridRosterSectionContext.idFor(section)}|other',
          employeeIds: {'employee-1'},
          shiftTemplateIds: {},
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
        firstContextId: GridRosterSectionContext(
          id: firstContextId,
          employeeIds: {'employee-1'},
          shiftTemplateIds: {'shift-day'},
          calendarSystem: GridRosterCalendarSystem.gregorian,
          timeZone: 'Asia/Bangkok',
        ),
        secondContextId: GridRosterSectionContext(
          id: secondContextId,
          employeeIds: {'employee-1'},
          shiftTemplateIds: {'shift-night'},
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

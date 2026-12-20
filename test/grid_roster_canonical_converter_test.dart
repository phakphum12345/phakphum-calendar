import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_review_session.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_safety.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_import_provenance_json_codec.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_section_context.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_region_candidate.dart';

void main() {
  const builder = GridRosterReviewSessionBuilder();
  const converter = GridRosterCanonicalConverter();
  final createdAt = DateTime.utc(2026, 11, 24, 12);

  test('converts an explicitly reviewed assignment into canonical Schedule', () {
    final regionCandidate = RosterRegionCandidate(
      id: 'sheet-10:r0-2:c0-7',
      sheetId: 10,
      sheetTitle: 'X-OPD',
      startRow: 0,
      endRow: 2,
      startColumn: 0,
      endColumn: 7,
      sourceCells: const [],
      evidence: const ['blank_column_boundary_evidence'],
      blankColumnGaps: const [3],
    );
    final session = _session(
      builder,
      regionCandidates: [regionCandidate],
      acceptedRegion: regionCandidate,
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          shiftTemplateId: _genTemplate.id,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-1',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    final day = result.schedule.month(DateTime(2026, 11, 1))!
        .day(DateTime(2026, 11, 1))!;
    expect(result.includedAssignmentCount, 1);
    expect(result.excludedAssignmentCount, 0);
    expect(day.assignments, hasLength(1));
    expect(day.assignments.single.employee.id, _employee.id);
    expect(day.assignments.single.shift.code, 'GEN');
    expect(result.preparedProvenance.lifecycle.name, 'prepared');
    expect(result.preparedProvenance.regionCandidates, hasLength(1));
    expect(
      result.preparedProvenance.regionCandidates.single.regionId,
      'sheet-10:r0-2:c0-7',
    );
    expect(result.preparedProvenance.sections.single.sourceRegionId, regionCandidate.id);
    expect(result.preparedProvenance.sections.single.sourceRegionStartRow, 0);
    expect(result.preparedProvenance.sections.single.sourceRegionEndColumn, 7);
    expect(
      result.preparedProvenance.assignments.single.reviewDecision.name,
      'include',
    );

    final committed = result.committedProvenance(
      acceptedScheduleFingerprint: 'sha256:accepted-1',
    );
    expect(committed.lifecycle.name, 'committed');
    expect(committed.acceptedScheduleFingerprint, 'sha256:accepted-1');
    expect(committed.regionCandidates, hasLength(1));
    expect(committed.regionCandidates.single.blankColumnGaps, [3]);
    expect(committed.sections.single.sourceRegionId, regionCandidate.id);
    expect(committed.sections.single.sourceRegionStartColumn, 0);
    expect(committed.sections.single.sourceRegionEndRow, 2);
  });


  test('persists the exact section context snapshot with committed provenance', () {
    final session = _session(
      builder,
      contextIsolation: true,
      contextEmployeeIds: const {'employee-1'},
      contextShiftTemplateIds: const {'template-gen'},
      shiftTemplates: const [_genTemplate],
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: const [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          employeeId: _employee.id,
          shiftTemplateId: _genTemplate.id,
          reviewerId: 'reviewer-context',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-context-provenance',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    final prepared = result.preparedProvenance;
    expect(prepared.contextIsolationEnabled, isTrue);
    final snapshot = prepared.sections.single.contextSnapshot!;
    expect(snapshot.contextId, session.sections.single.context!.id);
    expect(snapshot.sourceRevisionFingerprint, session.sourceFingerprint);
    expect(
      snapshot.sourceRegionIdentity,
      GridRosterSectionContext.sourceRegionIdentityFor(
        session.sections.single.assessment.section,
      ),
    );
    expect(snapshot.dateScopeStart, DateTime.utc(2026, 11, 1));
    expect(snapshot.dateScopeEnd, DateTime.utc(2026, 11, 30));
    expect(snapshot.employeeIds, ['employee-1']);
    expect(snapshot.shiftTemplateIds, ['template-gen']);
    expect(snapshot.calendarSystem, 'gregorian');
    expect(snapshot.timeZone, 'Asia/Bangkok');
    expect(
      snapshot.shiftRuleFingerprint,
      GridRosterSectionContext.fingerprintShiftRules(const [_genTemplate]),
    );
    expect(prepared.assignments.single.canonicalEmployeeId, 'employee-1');
    expect(prepared.assignments.single.shiftTemplateId, 'template-gen');

    final committed = result.committedProvenance(
      acceptedScheduleFingerprint: 'sha256:accepted-context',
    );
    expect(committed.contextIsolationEnabled, isTrue);
    expect(
      committed.sections.single.contextSnapshot!.shiftRuleFingerprint,
      snapshot.shiftRuleFingerprint,
    );
    const codec = GridRosterImportProvenanceJsonCodec();
    final recovered = codec.decode(codec.encode(committed));
    expect(recovered.contextIsolationEnabled, isTrue);
    expect(recovered.sections.single.contextSnapshot!.employeeIds, ['employee-1']);
    expect(
      recovered.sections.single.contextSnapshot!.shiftRuleFingerprint,
      snapshot.shiftRuleFingerprint,
    );
  });

  test('rejects employee selections outside an isolated section context', () {
    final session = _session(
      builder,
      contextIsolation: true,
      shiftTemplates: const [
        ShiftTemplate(
          id: 'template-gen',
          code: 'GEN',
          name: 'GEN clinic',
          shortName: 'GEN',
          startTime: Duration(hours: 7, minutes: 30),
          endTime: Duration(hours: 12),
          color: 0xff123456,
          workingHours: 4.5,
        ),
      ],
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            shiftTemplateId: _genTemplate.id,
            employeeId: _employee.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-context-rejected',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('rejects shift template selections outside an isolated section context', () {
    const template = ShiftTemplate(
      id: 'template-gen',
      code: 'GEN',
      name: 'GEN clinic',
      shortName: 'GEN',
      startTime: Duration(hours: 7, minutes: 30),
      endTime: Duration(hours: 12),
      color: 0xff123456,
      workingHours: 4.5,
    );
    final session = _session(
      builder,
      contextIsolation: true,
      contextEmployeeIds: const {'employee-1'},
      contextShiftTemplateIds: const {'another-template'},
      shiftTemplates: const [template],
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [template],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            shiftTemplateId: template.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-template-context-rejected',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('persists a reviewer-confirmed OCR layout mapping with its source', () {
    final observations = [
      RosterSourceObservation(
        id: 'ocr-1',
        text: '๐๑/๑๑/๒๕๖๙',
        bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'ocr-2',
        text: '02/11/2569',
        bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'ocr-3',
        text: 'Somchai Example',
        bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
      ),
      RosterSourceObservation(
        id: 'ocr-4',
        text: 'GEN',
        bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.65, bottom: 0.41),
      ),
    ];
    final session = _session(builder, sourceObservations: observations);
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final review = GridRosterOcrLayoutReview(
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: observations.first.coordinateSpace,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'reviewer-ocr',
      reviewedAtUtc: createdAt,
      sourceObservationIds: observations.map((item) => item.id).toList(),
    );

    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          shiftTemplateId: _genTemplate.id,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-ocr-layout',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
      ocrLayoutReview: review,
      ocrCellMappings: {
        sourceId: GridRosterOcrCellMapping(
          sourceAssignmentId: sourceId,
          sourceFingerprint: session.sourceFingerprint,
          coordinateSpace: observations.first.coordinateSpace,
          dateObservationId: 'ocr-1',
          employeeObservationId: 'ocr-3',
          shiftObservationId: 'ocr-4',
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
    );

    expect(result.preparedProvenance.assignments.single.ocrCellMapping, isNotNull);
    expect(result.preparedProvenance.sections.single.ocrObservationIds.toSet(),
        {'ocr-1', 'ocr-3', 'ocr-4'});
    expect(result.preparedProvenance.ocrLayoutReview, isNotNull);
    expect(result.preparedProvenance.ocrLayoutReview!.sourceObservationIds,
        ['ocr-1', 'ocr-2', 'ocr-3', 'ocr-4']);
    expect(
      result.committedProvenance(
        acceptedScheduleFingerprint: 'sha256:ocr-layout',
      ).ocrLayoutReview!.reviewerId,
      'reviewer-ocr',
    );
  });


  test('rejects OCR semantic evidence that differs from parsed date, person or shift', () {
    final mismatches = <({String date, String person, String shift})>[
      (date: '02/11/2569', person: 'Somchai Example', shift: 'GEN'),
      (date: '01/11/2569', person: 'Different Person', shift: 'GEN'),
      (date: '01/11/2569', person: 'Somchai Example', shift: 'NIGHT'),
    ];

    for (final mismatch in mismatches) {
      final observations = [
        RosterSourceObservation(
          id: 'semantic-date',
          text: mismatch.date,
          bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
        ),
        RosterSourceObservation(
          id: 'semantic-person',
          text: mismatch.person,
          bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
        ),
        RosterSourceObservation(
          id: 'semantic-shift',
          text: mismatch.shift,
          bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.70, bottom: 0.41),
        ),
      ];
      final session = _session(builder, sourceObservations: observations);
      final source = session.assignments.single.source;
      final sourceId = GridRosterCanonicalConverter.assignmentId(
        session.sourceFingerprint,
        source,
      );
      final layout = GridRosterOcrLayoutReview(
        sourceFingerprint: session.sourceFingerprint,
        coordinateSpace: observations.first.coordinateSpace,
        orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
        dateHeaderIndex: 0,
        employeeHeaderIndex: 0,
        reviewerId: 'semantic-layout-reviewer',
        reviewedAtUtc: createdAt,
        sourceObservationIds: observations.map((item) => item.id).toList(),
      );
      final mapping = GridRosterOcrCellMapping(
        sourceAssignmentId: sourceId,
        sourceFingerprint: session.sourceFingerprint,
        coordinateSpace: observations.first.coordinateSpace,
        dateObservationId: 'semantic-date',
        employeeObservationId: 'semantic-person',
        shiftObservationId: 'semantic-shift',
        reviewerId: 'semantic-assignment-reviewer',
        reviewedAtUtc: createdAt,
      );

      expect(
        () => converter.convert(
          session: session,
          targetSchedule: Schedule(
            id: 'schedule-semantic',
            name: 'Semantic OCR review',
          ),
          employees: [_employee],
          shiftTemplates: const [_genTemplate],
          decisions: {
            sourceId: GridRosterAssignmentDecision(
              include: true,
              shiftTemplateId: _genTemplate.id,
              employeeId: _employee.id,
              reviewerId: 'semantic-assignment-reviewer',
              reviewedAtUtc: createdAt,
            ),
          },
          importRunId: 'semantic-mismatch',
          parserVersion: 'grid-parser/1',
          createdAtUtc: createdAt,
          ocrLayoutReview: layout,
          ocrCellMappings: {sourceId: mapping},
        ),
        throwsA(isA<GridRosterCanonicalConversionException>()),
        reason: 'OCR source values must equal the parsed assignment before conversion.',
      );
    }
  });

  test('converts OCR assignments using a section-scoped layout review', () {
    final observations = [
      RosterSourceObservation(
        id: 'scoped-date-1',
        text: '๐๑/๑๑/๒๕๖๙',
        bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'scoped-date-2',
        text: '02/11/2569',
        bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'scoped-person',
        text: 'Somchai Example',
        bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
      ),
      RosterSourceObservation(
        id: 'scoped-shift',
        text: 'GEN',
        bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.65, bottom: 0.41),
      ),
    ];
    final session = _session(builder, sourceObservations: observations);
    final section = session.sections.single.assessment.section;
    final sectionId = GridRosterCanonicalConverter.sectionIdFor(
      session.sourceFingerprint,
      section,
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final layout = GridRosterOcrLayoutReview(
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: observations.first.coordinateSpace,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'reviewer-layout',
      reviewedAtUtc: createdAt,
      sourceObservationIds: observations.map((item) => item.id).toList(),
    );
    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          shiftTemplateId: _genTemplate.id,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-section-layout',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
      sectionOcrLayoutReviews: {sectionId: layout},
      ocrCellMappings: {
        sourceId: GridRosterOcrCellMapping(
          sourceAssignmentId: sourceId,
          sourceFingerprint: session.sourceFingerprint,
          coordinateSpace: observations.first.coordinateSpace,
          dateObservationId: 'scoped-date-1',
          employeeObservationId: 'scoped-person',
          shiftObservationId: 'scoped-shift',
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
    );

    expect(result.preparedProvenance.ocrLayoutReview, isNull);
    expect(result.preparedProvenance.sectionOcrLayoutReviews, hasLength(1));
    expect(
      result.preparedProvenance.sectionOcrLayoutReviews.single.sectionId,
      sectionId,
    );
    expect(
      result.committedProvenance(
        acceptedScheduleFingerprint: 'sha256:section-layout',
      ).sectionOcrLayoutReviews,
      hasLength(1),
    );
  });

  test('rejects OCR observations owned by more than one Section layout', () {
    final observations = [
      RosterSourceObservation(
        id: 'shared-date-1',
        text: '01/11/2569',
        bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'shared-date-2',
        text: '02/11/2569',
        bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'shared-person',
        text: 'Somchai Example',
        bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
      ),
      RosterSourceObservation(
        id: 'shared-shift',
        text: 'GEN',
        bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.80, bottom: 0.41),
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        for (final item in [('Alpha', 0, 'B2'), ('Beta', 4, 'G6')])
          MonthlyRosterSection(
            title: item.$1,
            headerRowIndex: item.$2,
            startDate: DateTime(2026, 12, 1),
            endDate: DateTime(2026, 12, 2),
            sourceSpreadsheetId: '',
            sourceSheetId: 0,
            sourceSheetTitle: 'One sheet',
            assignments: [
              MonthlyRosterAssignment(
                sectionTitle: item.$1,
                rowLabel: 'GEN',
                rowIndex: item.$2 + 1,
                workerName: 'Somchai Example',
                date: DateTime(2026, 12, 1),
                sourceCell: item.$3,
                spreadsheetId: '',
                sheetId: 0,
                sheetTitle: 'One sheet',
              ),
            ],
          ),
      ],
      warnings: const [],
      sourceObservations: observations,
    );
    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:shared-observation',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-1',
    );
    final sectionIds = session.sections.map((item) =>
      GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        item.assessment.section,
      ),
    ).toList(growable: false);
    GridRosterOcrLayoutReview layoutForReviewer(String reviewer) =>
        GridRosterOcrLayoutReview(
          sourceFingerprint: session.sourceFingerprint,
          coordinateSpace: observations.first.coordinateSpace,
          orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
          dateHeaderIndex: 0,
          employeeHeaderIndex: 0,
          reviewerId: reviewer,
          reviewedAtUtc: createdAt,
          sourceObservationIds: const [
            'shared-date-1',
            'shared-date-2',
            'shared-person',
            'shared-shift',
          ],
        );
    final decisions = {
      for (final review in session.assignments)
        GridRosterCanonicalConverter.assignmentId(
          session.sourceFingerprint,
          review.source,
        ): GridRosterAssignmentDecision(
          include: false,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
    };

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'December 2026'),
        employees: [_employee],
        shiftTemplates: const [],
        decisions: decisions,
        importRunId: 'run-shared-observation',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
        sectionOcrLayoutReviews: {
          sectionIds[0]: layoutForReviewer('reviewer-alpha'),
          sectionIds[1]: layoutForReviewer('reviewer-beta'),
        },
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('rejects OCR layout mapping that references a different source geometry', () {
    final observations = [
      RosterSourceObservation(
        id: 'ocr-a',
        text: 'Date',
        bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.3, bottom: 0.2),
      ),
      RosterSourceObservation(
        id: 'ocr-b',
        text: 'Employee',
        bounds: RosterSourceBounds(left: 0.6, top: 0.1, right: 0.8, bottom: 0.2),
      ),
      RosterSourceObservation(
        id: 'ocr-c',
        text: 'GEN',
        bounds: RosterSourceBounds(left: 0.1, top: 0.4, right: 0.3, bottom: 0.5),
      ),
      RosterSourceObservation(
        id: 'ocr-d',
        text: 'Somchai Example',
        bounds: RosterSourceBounds(left: 0.6, top: 0.4, right: 0.8, bottom: 0.5),
      ),
    ];
    final session = _session(builder, sourceObservations: observations);
    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [],
        decisions: {
          GridRosterCanonicalConverter.assignmentId(
            session.sourceFingerprint,
            session.assignments.single.source,
          ): GridRosterAssignmentDecision(
            include: false,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-ocr-invalid',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
        ocrLayoutReview: GridRosterOcrLayoutReview(
          sourceFingerprint: 'sha256:other-source',
          coordinateSpace: observations.first.coordinateSpace,
          orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
          dateHeaderIndex: 0,
          employeeHeaderIndex: 0,
          reviewerId: 'reviewer-ocr',
          reviewedAtUtc: createdAt,
          sourceObservationIds: observations.map((item) => item.id).toList(),
        ),
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('uses the selected active configured shift template', () {
    const template = ShiftTemplate(
      id: 'template-gen',
      code: 'GEN',
      name: 'GEN clinic',
      shortName: 'GEN',
      startTime: Duration(hours: 7, minutes: 30),
      endTime: Duration(hours: 12),
      color: 0xff123456,
      workingHours: 4.5,
      location: 'Clinic A',
    );
    final session = _session(builder, shiftTemplates: const [template]);
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [template],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-template',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    final assignment = result.schedule
        .month(DateTime(2026, 11, 1))!
        .day(DateTime(2026, 11, 1))!
        .assignments.single;
    expect(assignment.shift.id, 'template-gen');
    expect(assignment.shift.name, source.rowLabel);
    expect(assignment.shift.code, 'GEN');
    expect(assignment.location, 'Clinic A');
    expect(
      result.preparedProvenance.assignments.single.shiftTemplateId,
      'template-gen',
    );
  });



  test('accepts an arbitrary source shift label with reviewer-confirmed times and no template', () {
    const sourceLabel = '  เวรเฉพาะกิจ / Night-X  ';
    final session = _session(
      builder,
      rowLabel: sourceLabel,
      contextIsolation: true,
      contextEmployeeIds: {_employee.id},
      contextShiftTemplateIds: const {},
    );
    expect(session.assignments.single.shiftRule.isResolved, isFalse);
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          employeeId: _employee.id,
          startTime: const Duration(hours: 19, minutes: 30),
          endTime: const Duration(hours: 7, minutes: 30),
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-source-label-manual-time',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    final assignment = result.schedule
        .month(DateTime(2026, 11, 1))!
        .day(DateTime(2026, 11, 1))!
        .assignments.single;
    expect(assignment.shift.name, sourceLabel);
    expect(assignment.shift.code, sourceLabel.trim());
    expect(assignment.shift.startTime, const Duration(hours: 19, minutes: 30));
    expect(assignment.shift.endTime, const Duration(hours: 7, minutes: 30));
    expect(assignment.shift.workingHours, 12);
    expect(result.preparedProvenance.assignments.single.shiftTemplateId, isNull);
    expect(
      result.preparedProvenance.assignments.single.shiftRuleKind,
      GridRosterShiftRuleKind.reviewerConfirmedTime,
    );
  });

  test('does not guess times for an unknown source shift label', () {
    final session = _session(builder, rowLabel: 'Unlisted source label');
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-unknown-label-no-time',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('rejects partial reviewer-confirmed shift times', () {
    final session = _session(builder, rowLabel: 'Unlisted source label');
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            startTime: const Duration(hours: 8),
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-partial-manual-time',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('rejects a template that does not accept the original source label', () {
    const template = ShiftTemplate(
      id: 'template-special',
      code: 'SPECIAL',
      name: 'Special Clinic',
      shortName: 'SPC',
      startTime: Duration(hours: 9),
      endTime: Duration(hours: 13),
      color: 0xff654321,
      workingHours: 4,
    );
    final session = _session(builder, rowLabel: 'คลินิกพิเศษ');
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [template],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            shiftTemplateId: template.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-reject-unmatched-template',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('rejects a configured template changed after the review snapshot', () {
    const reviewedTemplate = ShiftTemplate(
      id: 'template-gen',
      code: 'GEN',
      name: 'GEN clinic',
      shortName: 'GEN',
      startTime: Duration(hours: 7, minutes: 30),
      endTime: Duration(hours: 12),
      color: 0xff123456,
      workingHours: 4.5,
    );
    const changedTemplate = ShiftTemplate(
      id: 'template-gen',
      code: 'GEN',
      name: 'GEN clinic',
      shortName: 'GEN',
      startTime: Duration(hours: 8),
      endTime: Duration(hours: 12),
      color: 0xff123456,
      workingHours: 4,
    );
    final session = _session(
      builder,
      shiftTemplates: const [reviewedTemplate],
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [changedTemplate],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-template-drift',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });


  test('keeps identical section titles from separate worksheets distinct', () {
    final report = MonthlyRosterParseReport(
      sections: [
        for (var sheet = 0; sheet < 2; sheet++)
          MonthlyRosterSection(
            title: 'GEN November 2026',
            headerRowIndex: 1,
            startDate: DateTime(2026, 11, 1),
            endDate: DateTime(2026, 11, 30),
            sourceSpreadsheetId: '',
            sourceSheetId: sheet,
            sourceSheetTitle: 'Sheet $sheet',
            assignments: [
              MonthlyRosterAssignment(
                sectionTitle: 'GEN November 2026',
                rowLabel: 'GEN',
                rowIndex: 2,
                workerName: 'Somchai Example',
                date: DateTime(2026, 11, 1),
                sourceCell: 'B3',
                spreadsheetId: '',
                sheetId: sheet,
                sheetTitle: 'Sheet $sheet',
              ),
            ],
          ),
      ],
      warnings: const [],
    );
    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      sourceFingerprint: 'sha256:two-sheets',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-1',
    );
    final firstId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      session.assignments[0].source,
    );
    final secondId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      session.assignments[1].source,
    );

    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        firstId: GridRosterAssignmentDecision(
          include: true,
          shiftTemplateId: _genTemplate.id,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
        secondId: GridRosterAssignmentDecision(
          include: false,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-two-sheets',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    expect(firstId, isNot(secondId));
    expect(result.preparedProvenance.sections, hasLength(2));
    expect(result.includedAssignmentCount, 1);
    expect(result.excludedAssignmentCount, 1);
  });

  test('requires a decision for every source assignment', () {
    final session = _session(builder);
    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [],
        decisions: const {},
        importRunId: 'run-2',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('preserves existing months and rejects duplicate canonical assignment', () {
    final session = _session(builder);
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final first = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: true,
          shiftTemplateId: _genTemplate.id,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-3',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: first.schedule,
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            shiftTemplateId: _genTemplate.id,
            employeeId: _employee.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-4',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );
  });

  test('valid section converts when malformed sibling is explicitly excluded', () {
    final validSection = MonthlyRosterSection(
      title: 'PORTABLE November–December 2026',
      headerRowIndex: 1,
      startDate: DateTime(2026, 11, 16),
      endDate: DateTime(2026, 12, 15),
      assignments: [
        MonthlyRosterAssignment(
          sectionTitle: 'PORTABLE November–December 2026',
          rowLabel: 'GEN',
          rowIndex: 2,
          workerName: 'Somchai Example',
          date: DateTime(2026, 11, 16),
          sourceCell: 'B3',
        ),
      ],
    );
    final blockedSection = MonthlyRosterSection(
      title: 'X-OPD November 2026',
      headerRowIndex: 5,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      dateAnomalies: const [
        MonthlyRosterDateAnomaly(
          code: 'duplicate_day',
          message: 'Duplicate day 30; missing days remain unresolved.',
          columnIndex: 18,
          displayedDay: 30,
        ),
      ],
      assignments: [
        MonthlyRosterAssignment(
          sectionTitle: 'X-OPD November 2026',
          rowLabel: 'GEN',
          rowIndex: 6,
          workerName: 'Somchai Example',
          date: DateTime(2026, 11, 1),
          sourceCell: 'B7',
        ),
      ],
    );
    final session = builder.build(
      report: MonthlyRosterParseReport(
        sections: [validSection, blockedSection],
        warnings: const [],
        sourceFingerprint: 'sha256:mixed-valid-and-blocked',
      ),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      sourceFingerprint: 'sha256:mixed-valid-and-blocked',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-1',
    );
    final validReview = session.sections.singleWhere(
      (item) => item.assessment.section.title.startsWith('PORTABLE'),
    );
    final blockedReview = session.sections.singleWhere(
      (item) => item.assessment.section.title.startsWith('X-OPD'),
    );
    expect(validReview.assessment.readiness, MonthlyRosterSectionReadiness.ready);
    expect(validReview.assignments.single.sectionBlocked, isFalse);
    expect(blockedReview.assessment.readiness, MonthlyRosterSectionReadiness.blockedDate);
    expect(blockedReview.assignments.single.sectionBlocked, isTrue);

    final validSourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      validReview.assignments.single.source,
    );
    final blockedSourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      blockedReview.assignments.single.source,
    );
    final result = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        validSourceId: GridRosterAssignmentDecision(
          include: true,
          employeeId: _employee.id,
          shiftTemplateId: _genTemplate.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
        blockedSourceId: GridRosterAssignmentDecision(
          include: false,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-mixed-sections',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );

    expect(result.includedAssignmentCount, 1);
    expect(result.excludedAssignmentCount, 1);
    expect(result.schedule.months, hasLength(1));
    expect(result.preparedProvenance.sections, hasLength(2));
    expect(
      result.preparedProvenance.diagnostics.map((item) => item.code),
      contains('SECTION_BLOCKED'),
    );
  });

  test('blocked section can only be explicitly excluded', () {
    final session = _session(builder, blocked: true);
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            shiftTemplateId: _genTemplate.id,
            employeeId: _employee.id,
            reviewerId: 'reviewer-1',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'run-5',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );

    final excluded = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'November 2026'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        sourceId: GridRosterAssignmentDecision(
          include: false,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'run-6',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );
    expect(excluded.includedAssignmentCount, 0);
    expect(excluded.excludedAssignmentCount, 1);
    expect(excluded.schedule.months, isEmpty);
  });
  test('image OCR accepts Thai Buddhist short-year evidence with reviewer-drawn cells', () {
    final observations = [
      RosterSourceObservation(
        id: 'image-date-1',
        text: '01/11/69',
        bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'image-date-2',
        text: '02/11/69',
        bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'image-person',
        text: 'Somchai Example',
        bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
      ),
      RosterSourceObservation(
        id: 'image-shift',
        text: 'GEN',
        bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.65, bottom: 0.41),
      ),
    ];
    final imageProvenance = RosterImageProvenance(
      sourceFileName: 'roster.png',
      originalFingerprint: 'sha256:original',
      croppedFingerprint: 'sha256:source-1',
      originalWidth: 1000,
      originalHeight: 500,
      croppedWidth: 500,
      croppedHeight: 250,
      cropRectInOriginalImage: null,
    );
    final session = _session(
      builder,
      sourceObservations: observations,
      imageProvenance: imageProvenance,
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final layout = GridRosterOcrLayoutReview(
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: observations.first.coordinateSpace,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'reviewer-layout',
      reviewedAtUtc: createdAt,
      sourceObservationIds: observations.map((item) => item.id).toList(),
    );
    final decisions = {
      sourceId: GridRosterAssignmentDecision(
        include: true,
        shiftTemplateId: _genTemplate.id,
        employeeId: _employee.id,
        reviewerId: 'reviewer-1',
        reviewedAtUtc: createdAt,
      ),
    };
    final mapping = GridRosterOcrCellMapping(
      sourceAssignmentId: sourceId,
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: observations.first.coordinateSpace,
      dateObservationId: 'image-date-1',
      employeeObservationId: 'image-person',
      shiftObservationId: 'image-shift',
      reviewerId: 'reviewer-1',
      reviewedAtUtc: createdAt,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'Image OCR'),
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: decisions,
        importRunId: 'run-image-without-cell',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
        ocrLayoutReview: layout,
        ocrCellMappings: {sourceId: mapping},
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );

    final confirmedMapping = GridRosterOcrCellMapping(
      sourceAssignmentId: sourceId,
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: observations.first.coordinateSpace,
      dateObservationId: 'image-date-1',
      employeeObservationId: 'image-person',
      shiftObservationId: 'image-shift',
      reviewerId: 'reviewer-1',
      reviewedAtUtc: createdAt,
      dateCellBounds: RosterSourceBounds(
        left: 0.08,
        top: 0.08,
        right: 0.32,
        bottom: 0.18,
      ),
      employeeCellBounds: RosterSourceBounds(
        left: 0.08,
        top: 0.32,
        right: 0.32,
        bottom: 0.44,
      ),
      shiftCellBounds: RosterSourceBounds(
        left: 0.58,
        top: 0.32,
        right: 0.68,
        bottom: 0.44,
      ),
    );
    final outOfCellMapping = GridRosterOcrCellMapping(
      sourceAssignmentId: sourceId,
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: observations.first.coordinateSpace,
      dateObservationId: 'image-date-1',
      employeeObservationId: 'image-person',
      shiftObservationId: 'image-shift',
      reviewerId: 'reviewer-1',
      reviewedAtUtc: createdAt,
      dateCellBounds: RosterSourceBounds(
        left: 0.15,
        top: 0.12,
        right: 0.20,
        bottom: 0.14,
      ),
      employeeCellBounds: RosterSourceBounds(
        left: 0.08,
        top: 0.32,
        right: 0.32,
        bottom: 0.44,
      ),
      shiftCellBounds: RosterSourceBounds(
        left: 0.58,
        top: 0.32,
        right: 0.68,
        bottom: 0.44,
      ),
    );
    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-1', name: 'Image OCR'),
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: decisions,
        importRunId: 'run-image-wrong-cell',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
        ocrLayoutReview: layout,
        ocrCellMappings: {sourceId: outOfCellMapping},
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );

    final converted = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-1', name: 'Image OCR'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: decisions,
      importRunId: 'run-image-with-cell',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
      ocrLayoutReview: layout,
      ocrCellMappings: {sourceId: confirmedMapping},
    );

    expect(
      converted.preparedProvenance.assignments.single.ocrCellMapping!.shiftCellBounds!.left,
      0.58,
    );
    expect(
      converted.preparedProvenance.assignments.single.sourceLocationKind,
      RosterSourceLocationKind.ocrTextSequence,
    );
    expect(
      converted.preparedProvenance.assignments.single.sourceBounds,
      isNull,
      reason: 'Unknown crop transforms must not relabel cropped coordinates as original-image geometry.',
    );
  });

  test('PDF OCR conversion requires and preserves reviewer-drawn page cells', () {
    const coordinateSpace = 'pdf_page_0_normalized_top_left';
    final pageObservations = [
      RosterSourceObservation(
        id: 'pdf-date',
        text: '01/12/2569',
        bounds: RosterSourceBounds(
          left: 0.34,
          top: 0.08,
          right: 0.46,
          bottom: 0.15,
        ),
        pageIndex: 0,
        coordinateSpace: coordinateSpace,
      ),
      RosterSourceObservation(
        id: 'pdf-employee',
        text: 'Somchai Example',
        bounds: RosterSourceBounds(
          left: 0.10,
          top: 0.30,
          right: 0.28,
          bottom: 0.37,
        ),
        pageIndex: 0,
        coordinateSpace: coordinateSpace,
      ),
      RosterSourceObservation(
        id: 'pdf-shift',
        text: 'GEN',
        bounds: RosterSourceBounds(
          left: 0.56,
          top: 0.30,
          right: 0.65,
          bottom: 0.37,
        ),
        pageIndex: 0,
        coordinateSpace: coordinateSpace,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'PDF page 1',
          headerRowIndex: 0,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 1),
          rowLabels: const ['GEN'],
          dateColumns: [
            MonthlyRosterDateColumn(
              columnIndex: 1,
              displayedDay: 1,
              date: DateTime(2026, 12, 1),
              rowIndex: 0,
            ),
          ],
          rosterRows: const [
            MonthlyRosterRow(rowIndex: 1, label: 'GEN'),
          ],
          sourcePageIndex: 0,
          sourcePageFingerprint: 'sha256:pdf-page-0',
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'PDF page 1',
              rowLabel: 'GEN',
              rowIndex: 1,
              columnIndex: 1,
              workerName: 'Somchai Example',
              date: DateTime(2026, 12, 1),
              sourceCell: 'OCR-TEXT:R2C2',
              sourceLocation: RosterSourceLocation.ocrTextSequence(
                reference: 'OCR-TEXT:R2C2',
                rowIndex: 1,
                columnIndex: 1,
                pageIndex: 0,
              ),
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:pdf-source',
      sourceObservations: pageObservations,
    );
    final session = builder.build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      sourceFingerprint: 'sha256:pdf-source',
      targetScheduleId: 'schedule-pdf',
      targetScheduleRevision: 'revision-1',
    );
    final section = session.sections.single.assessment.section;
    final sectionId = GridRosterCanonicalConverter.sectionIdFor(
      session.sourceFingerprint,
      section,
    );
    final source = session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      session.sourceFingerprint,
      source,
    );
    final layout = GridRosterOcrLayoutReview(
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: coordinateSpace,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'layout-reviewer',
      reviewedAtUtc: createdAt,
      sourceObservationIds: pageObservations.map((item) => item.id).toList(),
    );
    final decision = {
      sourceId: GridRosterAssignmentDecision(
        include: true,
        shiftTemplateId: _genTemplate.id,
        employeeId: _employee.id,
        reviewerId: 'assignment-reviewer',
        reviewedAtUtc: createdAt,
      ),
    };
    final mappingWithoutBounds = GridRosterOcrCellMapping(
      sourceAssignmentId: sourceId,
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: coordinateSpace,
      dateObservationId: 'pdf-date',
      employeeObservationId: 'pdf-employee',
      shiftObservationId: 'pdf-shift',
      reviewerId: 'assignment-reviewer',
      reviewedAtUtc: createdAt,
    );

    expect(
      () => converter.convert(
        session: session,
        targetSchedule: Schedule(id: 'schedule-pdf', name: 'PDF roster'),
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: decision,
        importRunId: 'pdf-without-semantic-bounds',
        parserVersion: 'grid-parser/1',
        createdAtUtc: createdAt,
        sectionOcrLayoutReviews: {sectionId: layout},
        ocrCellMappings: {sourceId: mappingWithoutBounds},
      ),
      throwsA(isA<GridRosterCanonicalConversionException>()),
    );

    final mapping = GridRosterOcrCellMapping(
      sourceAssignmentId: sourceId,
      sourceFingerprint: session.sourceFingerprint,
      coordinateSpace: coordinateSpace,
      dateObservationId: 'pdf-date',
      employeeObservationId: 'pdf-employee',
      shiftObservationId: 'pdf-shift',
      reviewerId: 'assignment-reviewer',
      reviewedAtUtc: createdAt,
      dateCellBounds: RosterSourceBounds(
        left: 0.30,
        top: 0.06,
        right: 0.50,
        bottom: 0.18,
      ),
      employeeCellBounds: RosterSourceBounds(
        left: 0.08,
        top: 0.27,
        right: 0.32,
        bottom: 0.40,
      ),
      shiftCellBounds: RosterSourceBounds(
        left: 0.53,
        top: 0.27,
        right: 0.70,
        bottom: 0.40,
      ),
    );
    final converted = converter.convert(
      session: session,
      targetSchedule: Schedule(id: 'schedule-pdf', name: 'PDF roster'),
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: decision,
      importRunId: 'pdf-with-semantic-bounds',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
      sectionOcrLayoutReviews: {sectionId: layout},
      ocrCellMappings: {sourceId: mapping},
    );

    final assignment = converted.preparedProvenance.assignments.single;
    expect(assignment.sourcePageIndex, 0);
    expect(assignment.sourceLocationKind, RosterSourceLocationKind.pdfTextGeometry);
    expect(assignment.sourceBounds!.left, mapping.shiftCellBounds!.left);
    expect(assignment.sourceBounds!.top, mapping.shiftCellBounds!.top);
    expect(assignment.ocrCellMapping!.dateCellBounds!.left, 0.30);

    const provenanceCodec = GridRosterImportProvenanceJsonCodec();
    final recovered = provenanceCodec.decode(
      provenanceCodec.encode(converted.preparedProvenance),
    );
    final recoveredAssignment = recovered.assignments.single;
    expect(recoveredAssignment.sourcePageIndex, 0);
    expect(
      recoveredAssignment.sourceLocationKind,
      RosterSourceLocationKind.pdfTextGeometry,
    );
    expect(
      recoveredAssignment.sourceBounds!.left,
      mapping.shiftCellBounds!.left,
    );
    expect(
      recoveredAssignment.ocrCellMapping!.dateCellBounds!.left,
      mapping.dateCellBounds!.left,
    );
    expect(recovered.sourceObservations.every((item) => item.textRedacted), isTrue);
  });
}

GridRosterReviewSession _session(
  GridRosterReviewSessionBuilder builder, {
  bool blocked = false,
  String rowLabel = 'GEN',
  List<ShiftTemplate> shiftTemplates = const [],
  List<RosterSourceObservation> sourceObservations = const [],
  RosterImageProvenance? imageProvenance,
  List<RosterRegionCandidate> regionCandidates = const [],
  RosterRegionCandidate? acceptedRegion,
  bool contextIsolation = false,
  Set<String> contextEmployeeIds = const {'another-employee'},
  Set<String> contextShiftTemplateIds = const {'template-gen'},
}) {
  final report = MonthlyRosterParseReport(
    sections: [
      MonthlyRosterSection(
        title: 'GEN November 2026',
        headerRowIndex: 1,
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
        sourceRegionId: acceptedRegion?.id,
        sourceRegionStartRow: acceptedRegion?.startRow,
        sourceRegionEndRow: acceptedRegion?.endRow,
        sourceRegionStartColumn: acceptedRegion?.startColumn,
        sourceRegionEndColumn: acceptedRegion?.endColumn,
        dateAnomalies: blocked
            ? const [
                MonthlyRosterDateAnomaly(
                  code: 'duplicate_day',
                  message: 'Duplicate displayed day.',
                  columnIndex: 18,
                  displayedDay: 30,
                ),
              ]
            : const [],
        assignments: [
          MonthlyRosterAssignment(
            sectionTitle: 'GEN November 2026',
            rowLabel: rowLabel,
            rowIndex: 2,
            workerName: 'Somchai Example',
            date: DateTime(2026, 11, 1),
            sourceCell: 'B3',
          ),
        ],
      ),
    ],
    warnings: const [],
    sourceObservations: sourceObservations,
    imageProvenance: imageProvenance,
    regionCandidates: regionCandidates,
  );
  final contextId = GridRosterSectionContext.idFor(report.sections.single);
  return builder.build(
    report: report,
    employees: [_employee],
    shiftTemplates: shiftTemplates,
    sourceFingerprint: 'sha256:source-1',
    targetScheduleId: 'schedule-1',
    targetScheduleRevision: 'revision-1',
    sectionContexts: contextIsolation
        ? {
            contextId: GridRosterSectionContext.forSection(
              section: report.sections.single,
              sourceRevisionFingerprint: 'sha256:source-1',
              employeeIds: contextEmployeeIds,
              shiftTemplates: shiftTemplates.where(
                (template) => contextShiftTemplateIds.contains(template.id),
              ),
              calendarSystem: GridRosterCalendarSystem.gregorian,
              timeZone: 'Asia/Bangkok',
            ),
          }
        : const {},
  );
}

const _genTemplate = ShiftTemplate(
  id: 'template-gen',
  code: 'GEN',
  name: 'GEN clinic',
  shortName: 'GEN',
  startTime: Duration(hours: 7, minutes: 30),
  endTime: Duration(hours: 12),
  color: 0xff123456,
  workingHours: 4.5,
);
const _department = Department(id: 'd1', code: 'D1', name: 'Department');
const _employee = Employee(
  id: 'employee-1',
  employeeCode: '001',
  firstName: 'Somchai',
  lastName: 'Example',
  nickname: 'Chai',
  department: _department,
  position: 'Staff',
);

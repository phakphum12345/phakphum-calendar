import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_writer.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_revision_source.dart';
import 'package:phakphum_calendar/features/schedule/data/schedule_json_codec.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('keeps PDF page evidence isolated through review, commit and journal read-back', () async {
    const sourceFingerprint = 'sha256:two-page-pdf';
    final pages = [
      for (var pageIndex = 0; pageIndex < 2; pageIndex++)
        PdfRosterPageOcrInput(
          pageIndex: pageIndex,
          width: 1200,
          height: 1600,
          pageFingerprint: 'sha256:rendered-page-$pageIndex',
          recognizedText: pageIndex == 0
              ? 'Employee | 01/12/2569 | 02/12/2569\nA Person | N | OFF'
              : 'Employee | 03/12/2569 | 04/12/2569\nB Person | D | E',
          extractionMethod: pageIndex == 0
              ? PdfRosterPageExtractionMethod.pdfTextLayer
              : PdfRosterPageExtractionMethod.ocrFallback,
          sourceObservations: [
            RosterSourceObservation(
              id: 'page-$pageIndex-observation',
              text: pageIndex == 0 ? '01/12/2569' : '03/12/2569',
              bounds: RosterSourceBounds(
                left: 0.1,
                top: 0.1,
                right: 0.3,
                bottom: 0.2,
              ),
              pageIndex: pageIndex,
              coordinateSpace: 'pdf_page_${pageIndex}_normalized_top_left',
            ),
          ],
        ),
    ];

    final store = _MemoryStore();
    final repository = _MemoryScheduleRepository();
    final journal = GridRosterBundleJournal(store: store);
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: journal,
    );

    final report = workflow.scanRecognizedPdfPages(
      recognizedTextSourceFileName: 'two-page-roster.pdf',
      sourceFingerprint: sourceFingerprint,
      pages: pages,
    );

    expect(report.sourceFingerprint, sourceFingerprint);
    expect(report.sourceSheetCount, 2);
    expect(
      report.warnings,
      contains(contains('หน้า 1: อ่านข้อความและพิกัดจาก PDF text layer')),
    );
    expect(
      report.warnings,
      contains(contains('หน้า 2: ใช้ OCR fallback จากภาพ PDF')),
    );
    expect(report.sourceObservations.map((item) => item.pageIndex), [0, 1]);
    expect(
      report.sourceObservations.map((item) => item.coordinateSpace),
      ['pdf_page_0_normalized_top_left', 'pdf_page_1_normalized_top_left'],
    );
    expect(report.sourceObservations.map((item) => item.id), [
      'pdf-page-1:page-0-observation',
      'pdf-page-2:page-1-observation',
    ]);
    expect(report.sections, hasLength(2));
    expect(report.sections.map((section) => section.sourcePageIndex), [0, 1]);
    expect(
      report.sections.map((section) => section.sourcePageFingerprint),
      ['sha256:rendered-page-0', 'sha256:rendered-page-1'],
    );
    expect(report.assignments, hasLength(4));
    expect(report.assignments.map((item) => item.sourceLocation?.pageIndex), [
      0,
      0,
      1,
      1,
    ]);

    final reviewResult = await workflow.prepareReview(
      report: report,
      targetScheduleId: 'pdf-page-isolation-e2e',
      targetScheduleName: 'PDF page isolation E2E',
      employees: const [],
      shiftTemplates: const [],
    );
    expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
    final context =
        (reviewResult as Success<GridRosterImportReviewContext>).value;
    final reviewedAtUtc = DateTime.utc(2026, 12, 17);
    final decisions = <String, GridRosterAssignmentDecision>{
      for (final review in context.session.assignments)
        GridRosterCanonicalConverter.assignmentId(
          context.session.sourceFingerprint,
          review.source,
        ): GridRosterAssignmentDecision(
          include: false,
          reviewerId: 'pdf-page-reviewer',
          reviewedAtUtc: reviewedAtUtc,
        ),
    };

    final conversionResult = workflow.convert(
      context: context,
      employees: const [],
      shiftTemplates: const [],
      decisions: decisions,
      importRunId: 'pdf-page-isolation-run',
      parserVersion: 'pdf-page-isolation-e2e/1',
      createdAtUtc: reviewedAtUtc,
    );
    expect(
      conversionResult,
      isA<Success<GridRosterCanonicalConversionResult>>(),
    );
    final conversion =
        (conversionResult as Success<GridRosterCanonicalConversionResult>)
            .value;
    expect(conversion.includedAssignmentCount, 0);
    expect(conversion.excludedAssignmentCount, 4);

    final committed = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(committed, isA<Success<Schedule>>());

    final recovered = await journal.recover('pdf-page-isolation-e2e');
    expect(recovered, isNotNull);
    expect(
      recovered!.provenance.lifecycle,
      GridRosterImportLifecycle.committed,
    );
    expect(recovered.provenance.sourceFingerprint, sourceFingerprint);
    expect(recovered.provenance.sourceObservations.map((item) => item.pageIndex), [
      0,
      1,
    ]);
    expect(
      recovered.provenance.sourceObservations.map((item) => item.coordinateSpace),
      ['pdf_page_0_normalized_top_left', 'pdf_page_1_normalized_top_left'],
    );
    expect(
      recovered.provenance.sections.map((section) => section.sourcePageIndex),
      [0, 1],
    );
    expect(
      recovered.provenance.sections.map(
        (section) => section.sourcePageFingerprint,
      ),
      ['sha256:rendered-page-0', 'sha256:rendered-page-1'],
    );
    expect(recovered.provenance.assignments, hasLength(4));
    expect(
      recovered.provenance.assignments.map((item) => item.sourcePageIndex),
      [0, 0, 1, 1],
    );
    expect(
      recovered.provenance.assignments.every(
        (item) => item.reviewDecision == GridRosterReviewDecision.exclude,
      ),
      isTrue,
    );
    expect(
      const ScheduleJsonCodec().encode(recovered.schedule),
      const ScheduleJsonCodec().encode(repository.value!),
    );
  });

  test('commits a reviewer-confirmed PDF assignment and recovers it from the journal', () async {
    const coordinateSpace = 'pdf_page_0_normalized_top_left';
    final store = _MemoryStore();
    final repository = _MemoryScheduleRepository();
    final journal = GridRosterBundleJournal(store: store);
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: journal,
    );
    final report = workflow.scanRecognizedPdfPages(
      recognizedTextSourceFileName: 'positive-roster.pdf',
      sourceFingerprint: 'sha256:positive-pdf-source',
      pages: [
        PdfRosterPageOcrInput(
          pageIndex: 0,
          width: 1200,
          height: 1600,
          pageFingerprint: 'sha256:positive-pdf-page-0',
          recognizedText:
              'Employee | 01/12/2569 | 02/12/2569\nA Person | N | OFF',
          sourceObservations: [
            RosterSourceObservation(
              id: 'date',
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
              id: 'employee',
              text: 'A Person',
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
              id: 'shift',
              text: 'N',
              bounds: RosterSourceBounds(
                left: 0.56,
                top: 0.30,
                right: 0.65,
                bottom: 0.37,
              ),
              pageIndex: 0,
              coordinateSpace: coordinateSpace,
            ),
          ],
        ),
      ],
    );
    expect(report.assignments, hasLength(2));
    expect(report.assignments.first.date, DateTime(2026, 12, 1));
    expect(report.assignments.first.workerName, 'A Person');
    expect(report.assignments.first.rowLabel, 'N');
    expect(report.assignments.first.sourceLocation?.pageIndex, 0);

    const department = Department(
      id: 'department-1',
      code: 'D1',
      name: 'Department',
    );
    const employee = Employee(
      id: 'employee-1',
      employeeCode: '001',
      firstName: 'A',
      lastName: 'Person',
      nickname: 'A',
      department: department,
      position: 'Staff',
    );
    const nightTemplate = ShiftTemplate(
      id: 'template-night',
      code: 'N',
      name: 'Night',
      shortName: 'N',
      startTime: Duration(hours: 8),
      endTime: Duration(hours: 16),
      color: 0xff123456,
      workingHours: 8,
    );
    final reviewResult = await workflow.prepareReview(
      report: report,
      targetScheduleId: 'positive-pdf-schedule',
      targetScheduleName: 'Positive PDF schedule',
      employees: const [employee],
      shiftTemplates: const [nightTemplate],
    );
    expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
    final context =
        (reviewResult as Success<GridRosterImportReviewContext>).value;
    final reviewedAtUtc = DateTime.utc(2026, 12, 17);
    final section = context.session.sections.single.assessment.section;
    final sectionId = GridRosterCanonicalConverter.sectionIdFor(
      context.session.sourceFingerprint,
      section,
    );
    final sourceIds = context.session.assignments
        .map((review) => GridRosterCanonicalConverter.assignmentId(
              context.session.sourceFingerprint,
              review.source,
            ))
        .toList(growable: false);
    final firstSourceId = sourceIds.first;
    final pageObservations = context.session.sourceObservations;
    final layoutReview = GridRosterOcrLayoutReview(
      sourceFingerprint: context.session.sourceFingerprint,
      coordinateSpace: coordinateSpace,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'layout-reviewer',
      reviewedAtUtc: reviewedAtUtc,
      sourceObservationIds: pageObservations.map((item) => item.id).toList(),
    );
    final decisions = <String, GridRosterAssignmentDecision>{
      firstSourceId: GridRosterAssignmentDecision(
        include: true,
        employeeId: employee.id,
        shiftTemplateId: nightTemplate.id,
        reviewerId: 'assignment-reviewer',
        reviewedAtUtc: reviewedAtUtc,
      ),
      for (final id in sourceIds.skip(1))
        id: GridRosterAssignmentDecision(
          include: false,
          reviewerId: 'assignment-reviewer',
          reviewedAtUtc: reviewedAtUtc,
        ),
    };
    final mapping = GridRosterOcrCellMapping(
      sourceAssignmentId: firstSourceId,
      sourceFingerprint: context.session.sourceFingerprint,
      coordinateSpace: coordinateSpace,
      dateObservationIds: const ['pdf-page-1:date'],
      employeeObservationIds: const ['pdf-page-1:employee'],
      shiftObservationIds: const ['pdf-page-1:shift'],
      reviewerId: 'assignment-reviewer',
      reviewedAtUtc: reviewedAtUtc,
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

    final conversionResult = workflow.convert(
      context: context,
      employees: const [employee],
      shiftTemplates: const [nightTemplate],
      decisions: decisions,
      importRunId: 'positive-pdf-import-run',
      parserVersion: 'pdf-positive-e2e/1',
      createdAtUtc: reviewedAtUtc,
      sectionOcrLayoutReviews: {sectionId: layoutReview},
      ocrCellMappings: {firstSourceId: mapping},
    );
    expect(
      conversionResult,
      isA<Success<GridRosterCanonicalConversionResult>>(),
    );
    final conversion =
        (conversionResult as Success<GridRosterCanonicalConversionResult>).value;
    expect(conversion.includedAssignmentCount, 1);
    expect(conversion.excludedAssignmentCount, 1);
    final committed = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(committed, isA<Success<Schedule>>());
    final saved = (committed as Success<Schedule>).value;
    final savedDay = saved
        .month(DateTime(2026, 12, 1))!
        .day(DateTime(2026, 12, 1))!;
    expect(savedDay.assignments, hasLength(1));
    expect(savedDay.assignments.single.employee.id, employee.id);
    expect(savedDay.assignments.single.shift.code, nightTemplate.code);

    final recovered = await journal.recover('positive-pdf-schedule');
    expect(recovered, isNotNull);
    expect(recovered!.provenance.lifecycle, GridRosterImportLifecycle.committed);
    expect(recovered.provenance.assignments, hasLength(2));
    final included = recovered.provenance.assignments.singleWhere(
      (item) => item.reviewDecision == GridRosterReviewDecision.include,
    );
    expect(included.sourcePageIndex, 0);
    expect(
      recovered.provenance.sections.single.sourcePageFingerprint,
      'sha256:positive-pdf-page-0',
    );
    expect(included.ocrCellMapping!.dateObservationIds, ['pdf-page-1:date']);
    expect(included.ocrCellMapping!.coordinateSpace, coordinateSpace);
    expect(
      const ScheduleJsonCodec().encode(recovered.schedule),
      const ScheduleJsonCodec().encode(repository.value!),
    );
  });

  test('rejects PDF observations attributed to a different page', () {
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _MemoryScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    expect(
      () => workflow.scanRecognizedPdfPages(
        recognizedTextSourceFileName: 'mismatched.pdf',
        sourceFingerprint: 'sha256:mismatched',
        pages: [
          PdfRosterPageOcrInput(
            pageIndex: 0,
            width: 100,
            height: 100,
            pageFingerprint: 'sha256:page-zero',
            recognizedText:
                'Employee | 01/12/2569 | 02/12/2569\nA Person | N | OFF',
            sourceObservations: [
              RosterSourceObservation(
                id: 'wrong-page-observation',
                text: '01/12/2569',
                bounds: RosterSourceBounds(
                  left: 0.1,
                  top: 0.1,
                  right: 0.3,
                  bottom: 0.2,
                ),
                pageIndex: 1,
              ),
            ],
          ),
        ],
      ),
      throwsArgumentError,
    );
  });
}

class _MemoryStore implements ScheduleKeyValueStore, ScheduleKeyEnumerator {
  final values = <String, String>{};

  @override
  Future<Set<String>> getKeys() async => values.keys.toSet();

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

class _MemoryScheduleRepository
    implements
        ScheduleRepository,
        ScheduleRevisionSource,
        ConditionalScheduleWriter {
  Schedule? _value;
  int _generation = 0;

  Schedule? get value => _value;

  @override
  String? currentRevisionFor(String scheduleId) =>
      _value == null ? 'absent:$scheduleId' : 'v$_generation';

  @override
  String? revisionForSnapshot(Schedule schedule) =>
      _value != null && _value!.id == schedule.id ? 'v$_generation' : null;

  @override
  String? revisionForAbsentSchedule(String scheduleId) =>
      _value == null ? 'absent:$scheduleId' : null;

  @override
  Future<Result<Schedule?>> findById(String id) async => Success(_value);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(
    String scheduleId,
    DateTime month,
  ) async =>
      Success(_value?.month(month));

  @override
  Future<Result<Schedule>> saveIfRevision(
    Schedule schedule,
    String expectedRevision,
  ) async {
    if (currentRevisionFor(schedule.id) != expectedRevision) {
      return const ValidationFailure('conditional revision conflict');
    }
    return save(schedule);
  }

  @override
  Future<Result<Schedule>> save(Schedule schedule) async {
    _value = schedule;
    _generation++;
    return Success(schedule);
  }

  @override
  Future<Result<void>> delete(String id) async {
    _value = null;
    _generation++;
    return const Success(null);
  }
}

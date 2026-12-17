import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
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

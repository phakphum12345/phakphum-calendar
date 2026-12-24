import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/excel_import/application/xlsx_embedded_media_ocr_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/xlsx_embedded_media_asset.dart';
import 'package:excel_ce/excel_ce.dart' as excel;
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';

import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_revision_source.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_writer.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/schedule/data/schedule_json_codec.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/sheet_cell.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/spreadsheet_snapshot.dart';
import 'package:phakphum_calendar/features/shift_parser/data/backend_grid_roster_import_journal_gateway.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/workflow/application/canonical_schedule_event_mapper.dart';
import 'package:phakphum_calendar/features/workflow/application/workflow_preview_builder.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/excel_import/domain/excel_cell.dart';
import 'package:phakphum_calendar/features/excel_import/domain/excel_row.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/excel_import/domain/workbook_info.dart';
import 'package:phakphum_calendar/features/excel_import/domain/worksheet_info.dart';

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

class _MemoryScheduleRepository implements ScheduleRepository, ScheduleRevisionSource, ConditionalScheduleWriter {
  Schedule? _value;
  int _generation = 0;
  bool failNextSave = false;
  bool changeBeforeConditionalSave = false;
  bool returnWrongReadbackAfterSave = false;
  bool _hasSaved = false;

  Schedule? get value => _value;
  set value(Schedule? next) { _value = next; _generation++; }

  @override
  String? currentRevisionFor(String scheduleId) => _value == null ? 'absent:$scheduleId' : 'v$_generation';

  @override
  String? revisionForSnapshot(Schedule schedule) =>
      _value != null && _value!.id == schedule.id ? 'v$_generation' : null;

  @override
  String? revisionForAbsentSchedule(String scheduleId) =>
      _value == null ? 'absent:$scheduleId' : null;

  @override
  Future<Result<Schedule?>> findById(String id) async {
    if (returnWrongReadbackAfterSave && _hasSaved && _value != null) {
      return Success(
        Schedule(id: _value!.id, name: 'Incorrect persisted read-back'),
      );
    }
    return Success(_value);
  }

  @override
  Future<Result<Schedule>> saveIfRevision(
    Schedule schedule,
    String expectedRevision,
  ) async {
    if (changeBeforeConditionalSave) {
      changeBeforeConditionalSave = false;
      value = Schedule(id: schedule.id, name: 'Concurrent writer');
    }
    if (currentRevisionFor(schedule.id) != expectedRevision) {
      return const ValidationFailure('conditional revision conflict');
    }
    return save(schedule);
  }

  @override
  Future<Result<ScheduleMonth?>> loadMonth(String scheduleId, DateTime month) async =>
      Success(value?.month(month));

  @override
  Future<Result<Schedule>> save(Schedule schedule) async {
    if (failNextSave) {
      failNextSave = false;
      return const PersistenceFailure('simulated schedule repository failure');
    }
    value = schedule;
    _hasSaved = true;
    return Success(schedule);
  }

  @override
  Future<Result<void>> delete(String id) async {
    value = null;
    return const Success(null);
  }
}

class _UnversionedScheduleRepository implements ScheduleRepository {
  Schedule? value;
  int saveCount = 0;

  @override
  Future<Result<Schedule?>> findById(String id) async => Success(value);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(String scheduleId, DateTime month) async =>
      Success(value?.month(month));

  @override
  Future<Result<Schedule>> save(Schedule schedule) async {
    saveCount++;
    value = schedule;
    return Success(schedule);
  }

  @override
  Future<Result<void>> delete(String id) async {
    value = null;
    return const Success(null);
  }
}

class _MemoryRemoteJournalGateway
    implements
        GridRosterImportJournalGateway,
        GridRosterImportJournalCandidateGateway {
  final calls = <String>[];
  bool failCommitted = false;
  GridRosterBundleJournalSnapshot? recoverySnapshot;
  List<GridRosterBundleJournalSnapshot> recoverySnapshots = [];
  List<String> discoveredIds = const [];

  @override
  Future<List<String>> discoverScheduleIds() async => discoveredIds;

  @override
  Future<void> appendPrepared({
    required String scheduleId,
    required GridRosterImportProvenance provenance,
  }) async {
    calls.add('prepared');
  }

  @override
  Future<void> appendCommitted({
    required Schedule schedule,
    required GridRosterImportProvenance provenance,
  }) async {
    calls.add('committed');
    if (failCommitted) throw StateError('simulated remote journal failure');
  }

  @override
  Future<GridRosterBundleJournalSnapshot?> recover(String scheduleId) async =>
      recoverySnapshot ??
      (recoverySnapshots.isEmpty ? null : recoverySnapshots.last);

  @override
  Future<List<GridRosterBundleJournalSnapshot>> recoverCandidates(
    String scheduleId,
  ) async =>
      recoverySnapshots.isNotEmpty
          ? List.unmodifiable(recoverySnapshots)
          : recoverySnapshot == null
              ? const []
              : [recoverySnapshot!];
}

GridRosterBundleJournalSnapshot _committedSnapshot({
  required GridRosterCanonicalConversionResult conversion,
  required GridRosterImportWorkflow workflow,
  required int generation,
  required DateTime journaledAtUtc,
  Schedule? scheduleOverride,
}) {
  final schedule = scheduleOverride ?? conversion.schedule;
  final provenance = conversion.committedProvenance(
    acceptedScheduleFingerprint: workflow.scheduleFingerprint(schedule),
  );
  return GridRosterBundleJournalSnapshot(
    schedule: schedule,
    provenance: provenance,
    generation: generation,
    journaledAtUtc: journaledAtUtc,
  );
}

void main() {
  late _MemoryStore store;
  late _MemoryScheduleRepository repository;
  late GridRosterImportWorkflow workflow;
  final createdAt = DateTime.utc(2026, 11, 24, 12);

  setUp(() {
    store = _MemoryStore();
    repository = _MemoryScheduleRepository();
    workflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
    );
  });

  Future<GridRosterImportReviewContext> prepareContext() async {
    final result = await workflow.prepareReview(
      report: _report(),
      targetScheduleId: 'schedule-1',
      targetScheduleName: 'November roster',
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
    );
    expect(result, isA<Success<GridRosterImportReviewContext>>());
    return (result as Success<GridRosterImportReviewContext>).value;
  }

  GridRosterCanonicalConversionResult convertContext(
    GridRosterImportReviewContext context, {
    String runId = 'workflow-run-1',
    GridRosterImportWorkflow? usingWorkflow,
  }) {
    final source = context.session.assignments.single.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      context.session.sourceFingerprint,
      source,
    );
    final result = (usingWorkflow ?? workflow).convert(
      context: context,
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
      importRunId: runId,
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );
    expect(result, isA<Success<GridRosterCanonicalConversionResult>>());
    return (result as Success<GridRosterCanonicalConversionResult>).value;
  }

  test('discovers a sorted union of local and account-owned remote journal IDs', () async {
    final localSchedule = Schedule(id: 'local-schedule', name: 'Local roster');
    final prepared = GridRosterImportProvenance(
      importRunId: 'local-run',
      sourceFingerprint: 'sha256:source-local',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
      targetScheduleId: localSchedule.id,
      targetScheduleRevision: 'absent:local-schedule',
      lifecycle: GridRosterImportLifecycle.prepared,
      sections: const [],
      assignments: const [],
      diagnostics: const [],
    );
    final committed = GridRosterImportProvenance(
      importRunId: prepared.importRunId,
      sourceFingerprint: prepared.sourceFingerprint,
      parserVersion: prepared.parserVersion,
      createdAtUtc: prepared.createdAtUtc,
      targetScheduleId: prepared.targetScheduleId,
      targetScheduleRevision: prepared.targetScheduleRevision,
      lifecycle: GridRosterImportLifecycle.committed,
      acceptedScheduleFingerprint: 'sha256:accepted-local',
      sections: const [],
      assignments: const [],
      diagnostics: const [],
    );
    await GridRosterBundleJournal(store: store).commit(
      schedule: localSchedule,
      preparedProvenance: prepared,
      committedProvenance: committed,
      currentTargetRevision: 'absent:local-schedule',
    );
    final remote = _MemoryRemoteJournalGateway()
      ..discoveredIds = const ['remote-schedule', 'local-schedule'];
    final discoveryWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );

    expect(
      await discoveryWorkflow.discoverRecoveryScheduleIds(),
      ['local-schedule', 'remote-schedule'],
    );
  });

  test(
    'routes every Google Sheets tab through human review and canonical journal commit',
    () async {
      final report = workflow.scanGoogleSheets(snapshot: _googleSheetsSnapshot());
      expect(report.sourceSheetCount, 2);
      expect(report.sections, hasLength(2));
      expect(report.assignments, hasLength(2));
      expect(report.assignments.map((item) => item.sourceUrl).every((url) => url != null), isTrue);
      expect(report.assignments.first.spreadsheetId, 'google-sheet-e2e');
      expect(report.assignments.first.sourceCell, 'B3');
      expect(report.assignments.first.sourceLocation?.kind, RosterSourceLocationKind.originalGridCell);
      expect(report.sourceFingerprint, startsWith('sha256:'));

      const dayShift = ShiftTemplate(
        id: 'day-template',
        code: 'GEN',
        name: 'Day',
        shortName: 'D',
        startTime: Duration(hours: 8),
        endTime: Duration(hours: 16),
        color: 0xFF1565C0,
        workingHours: 8,
      );
      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'sheets-schedule',
        targetScheduleName: 'Google Sheets roster',
        employees: [_employee],
        shiftTemplates: const [dayShift],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      expect(context.session.requiresHumanReview, isTrue);
      expect(context.session.canCommit, isFalse);
      expect(context.session.assignments, hasLength(2));

      final decisions = <String, GridRosterAssignmentDecision>{
        for (final item in context.session.assignments)
          GridRosterCanonicalConverter.assignmentId(
            context.session.sourceFingerprint,
            item.source,
          ): GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            reviewerId: 'sheets-reviewer',
            reviewedAtUtc: createdAt,
          ),
      };
      final conversion = workflow.convert(
        context: context,
        employees: [_employee],
        shiftTemplates: const [dayShift],
        decisions: decisions,
        importRunId: 'google-sheets-e2e-run',
        parserVersion: 'google-sheets-grid/1',
        createdAtUtc: createdAt,
      );
      expect(conversion, isA<Success<GridRosterCanonicalConversionResult>>());
      final converted =
          (conversion as Success<GridRosterCanonicalConversionResult>).value;
      final committed = await workflow.commit(context: context, conversion: converted);
      expect(committed, isA<Success<Schedule>>());
      expect(repository.value, isNotNull);

      // The Google Sheets import must reach the same pure Calendar preview
      // boundary as other canonical Schedule sources. Preview is not a
      // provider write and must retain every explicitly reviewed assignment.
      final desiredEvents = const CanonicalScheduleEventMapper().map(
        repository.value!,
      );
      expect(desiredEvents, hasLength(2));
      final preview = const WorkflowPreviewBuilder().buildCandidates(
        desired: desiredEvents,
        existing: const [],
      );
      expect(preview.diff.toAdd, desiredEvents);
      expect(preview.diff.toUpdate, isEmpty);
      expect(preview.diff.toDelete, isEmpty);
      expect(preview.simulation.summary.canSynchronize, isTrue);

      final recovered = await GridRosterBundleJournal(store: store)
          .recover('sheets-schedule');
      expect(recovered, isNotNull);
      expect(recovered!.provenance.sourceFingerprint, report.sourceFingerprint);
      expect(recovered.provenance.assignments, hasLength(2));
      expect(
        recovered.provenance.assignments.map((item) => item.sourceCellReference).toSet(),
        {'B3'},
      );
      expect(
        recovered.provenance.assignments.every((item) => item.sourceLocationKind == RosterSourceLocationKind.originalGridCell),
        isTrue,
      );
      expect(
        recovered.provenance.assignments.every((item) => item.reviewerId == 'sheets-reviewer'),
        isTrue,
      );
    },
  );


  test('scans PDF OCR pages independently and keeps page identities separate', () {
    final report = workflow.scanRecognizedPdfPages(
      recognizedTextSourceFileName: 'multi-page-roster.pdf',
      sourceFingerprint: 'sha256:pdf-source',
      pages: [
        PdfRosterPageOcrInput(
          pageIndex: 0,
          width: 1200,
          height: 1600,
          pageFingerprint: 'sha256:pdf-page-0',
          recognizedText: 'Employee | 01/12/2569 | 02/12/2569\nA Person | N | OFF',
          sourceObservations: [
            RosterSourceObservation(
              id: 'word-1',
              text: '01/12/2569',
              bounds: RosterSourceBounds(
                left: 0.1,
                top: 0.1,
                right: 0.3,
                bottom: 0.2,
              ),
            ),
          ],
        ),
        PdfRosterPageOcrInput(
          pageIndex: 1,
          width: 1200,
          height: 1600,
          pageFingerprint: 'sha256:pdf-page-1',
          recognizedText: 'Employee | 03/12/2569 | 04/12/2569\nB Person | D | E',
          sourceObservations: [
            RosterSourceObservation(
              id: 'word-1',
              text: '03/12/2569',
              bounds: RosterSourceBounds(
                left: 0.1,
                top: 0.1,
                right: 0.3,
                bottom: 0.2,
              ),
            ),
          ],
        ),
      ],
    );

    expect(report.sourceFingerprint, 'sha256:pdf-source');
    expect(report.sourceSheetCount, 2);
    expect(report.sections, hasLength(2));
    expect(report.sections.map((item) => item.sourcePageIndex), [0, 1]);
    expect(
      report.sections.map((item) => item.sourcePageFingerprint),
      ['sha256:pdf-page-0', 'sha256:pdf-page-1'],
    );
    expect(report.assignments, hasLength(4));
    expect(report.assignments.map((item) => item.sourceLocation?.pageIndex), [
      0, 0, 1, 1,
    ]);
    expect(report.assignments.map((item) => item.sheetId), [0, 0, 1, 1]);
    expect(report.sourceObservations.map((item) => item.pageIndex), [0, 1]);
    expect(report.sourceObservations.map((item) => item.id), [
      'pdf-page-1:word-1',
      'pdf-page-2:word-1',
    ]);
  });


  test('routes non-employee-row PDF pages through shared section discovery', () {
    final report = workflow.scanRecognizedPdfPages(
      recognizedTextSourceFileName: 'shared-layout.pdf',
      sourceFingerprint: 'sha256:shared-pdf',
      pages: [
        PdfRosterPageOcrInput(
          pageIndex: 0,
          width: 1200,
          height: 1600,
          pageFingerprint: 'sha256:shared-page-0',
          recognizedText: '''เวรใหญ่ ประจำเดือน กรกฎาคม พ.ศ. 2569
เวร | พ | พฤ | ศ
วันที่ | 1 | 2 | 3
เวรเช้า | Employee A | Employee B | Employee C

GEN คลินิคพิเศษ ประจำเดือน กรกฎาคม พ.ศ. 2569
เวร | พ | พฤ | ศ
วันที่ | 1 | 2 | 3
เวรดึก | Employee D | Employee E | Employee F''',
        ),
        PdfRosterPageOcrInput(
          pageIndex: 1,
          width: 1200,
          height: 1600,
          pageFingerprint: 'sha256:shared-page-1',
          recognizedText: '''| เวรเช้า
ประจำเดือน สิงหาคม พ.ศ. 2569
1 | Employee G
2 | Employee H
3 | Employee I
4 | Employee J
5 | Employee K
6 | Employee L
7 | Employee M''',
        ),
      ],
    );

    expect(report.sections, hasLength(3));
    expect(report.sections.map((section) => section.sourcePageIndex), [0, 0, 1]);
    expect(report.sections.map((section) => section.sourcePageFingerprint), [
      'sha256:shared-page-0',
      'sha256:shared-page-0',
      'sha256:shared-page-1',
    ]);
    expect(report.sections.last.orientation, RosterGridOrientation.datesDownRows);
    expect(report.assignments, hasLength(13));
    expect(report.assignments.take(6).every((item) => item.sourceLocation?.pageIndex == 0), isTrue);
    expect(report.assignments.skip(6).every((item) => item.sourceLocation?.pageIndex == 1), isTrue);
    expect(report.assignments.map((item) => item.sourceLocation?.rowIndex), [
      3, 3, 3, 8, 8, 8, 2, 3, 4, 5, 6, 7, 8,
    ]);
    final filtered = report.filtered(query: 'Employee A');
    expect(filtered.sections.single.sourcePageIndex, 0);
    expect(filtered.sections.single.sourcePageFingerprint, 'sha256:shared-page-0');
  });

  test('rejects missing or non-contiguous PDF page indexes', () {
    expect(
      () => workflow.scanRecognizedPdfPages(
        recognizedTextSourceFileName: 'multi-page-roster.pdf',
        sourceFingerprint: 'sha256:pdf-source',
        pages: [
          const PdfRosterPageOcrInput(
            pageIndex: 1,
            width: 1200,
            height: 1600,
            pageFingerprint: 'sha256:pdf-page-1',
            recognizedText: 'empty',
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('keeps explicitly labelled employee-row OCR from reversing worker and shift roles', () {
    final report = workflow.scanRecognizedImage(
      sourceFileName: 'employee-rows.png',
      sourceFingerprint: 'sha256:employee-rows',
      recognizedText: '''ตารางเวรประจำเดือน พฤศจิกายน พ.ศ. 2569
พนักงาน | 01/11/2569 | 02/11/2569
Somchai Example | D | N
''',
    );

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(2));
    expect(report.assignments.first.workerName, 'Somchai Example');
    expect(report.assignments.first.rowLabel, 'D');
    expect(report.assignments.first.sourceCell, 'OCR-TEXT:R3C2');
    expect(report.warnings.join(' '), contains('ตัวอ่าน OCR สำรอง'));
  });

  test('uses shared context discovery for multiple image OCR sections', () {
    final report = workflow.scanRecognizedImage(
      sourceFileName: 'multi-context-roster.png',
      sourceFingerprint: 'sha256:multi-context-image',
      recognizedText: '''เวรใหญ่ ประจำเดือน กรกฎาคม พ.ศ. 2569
เวร | พ | พฤ | ศ
วันที่ | 1 | 2 | 3
เวรเช้า | Employee A | Employee B | Employee C

GEN คลินิคพิเศษ ประจำเดือน กรกฎาคม พ.ศ. 2569
เวร | พ | พฤ | ศ
วันที่ | 1 | 2 | 3
เวรดึก | Employee D | Employee E | Employee F
''',
    );

    expect(report.sourceFingerprint, 'sha256:multi-context-image');
    expect(report.sections, hasLength(2));
    expect(report.sections.first.title, contains('เวรใหญ่'));
    expect(report.sections.last.title, contains('คลินิคพิเศษ'));
    expect(report.assignments, hasLength(6));
    expect(report.assignments.last.workerName, 'Employee F');
    expect(report.assignments.last.sourceLocation?.kind,
        RosterSourceLocationKind.ocrTextSequence);
  });

  test(
    'routes corrected image OCR through human review and canonical journal commit',
    () async {
      final report = workflow.scanRecognizedImage(
        recognizedText: '''
      พนักงาน | 01/11/2569 | 02/11/2569
      Somchai Example | D |
      ''',
        sourceFingerprint: 'sha256:cropped-image-fixture',
        sourceFileName: 'roster-photo.png',
        imageProvenance: RosterImageProvenance(
          sourceFileName: 'roster-photo.png',
          originalFingerprint: 'sha256:original-image-fixture',
          croppedFingerprint: 'sha256:cropped-image-fixture',
          originalWidth: 1600,
          originalHeight: 1200,
          croppedWidth: 800,
          croppedHeight: 600,
          cropRectInOriginalImage: const RosterImagePixelRect(
            left: 200,
            top: 100,
            right: 1000,
            bottom: 700,
          ),
        ),
        sourceObservations: [
          RosterSourceObservation(
            id: 'ocr-date-1',
            text: '01/11/2569',
            bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
            confidence: 98,
          ),
          RosterSourceObservation(
            id: 'ocr-date-2',
            text: '02/11/2569',
            bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
            confidence: 98,
          ),
          RosterSourceObservation(
            id: 'ocr-employee',
            text: 'Somchai Example',
            bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
            confidence: 98,
          ),
          RosterSourceObservation(
            id: 'ocr-shift',
            text: 'D',
            bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.65, bottom: 0.41),
            confidence: 98,
          ),
        ],
      );

      expect(report.sourceFingerprint, 'sha256:cropped-image-fixture');
      expect(report.sourceObservations, hasLength(4));
      expect(
        report.imageProvenance?.originalFingerprint,
        'sha256:original-image-fixture',
      );
      expect(report.imageProvenance?.cropRectInOriginalImage?.left, 200);
      expect(report.sections.single.title, 'roster-photo.png');
      expect(report.assignments.single.sourceCell, 'OCR-TEXT:R2C2');
      expect(report.assignments.single.sourceLocation?.kind, RosterSourceLocationKind.ocrTextSequence);
      expect(report.assignments.single.date, DateTime(2026, 11, 1));
      expect(report.warnings.join(' '), contains('ข้อมูลมาจาก OCR'));

      const dayShift = ShiftTemplate(
        id: 'day-template',
        code: 'D',
        name: 'Day',
        shortName: 'D',
        startTime: Duration(hours: 8),
        endTime: Duration(hours: 16),
        color: 0xFF1565C0,
        workingHours: 8,
      );
      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'image-schedule',
        targetScheduleName: 'Image roster',
        employees: [_employee],
        shiftTemplates: const [dayShift],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      expect(context.session.requiresHumanReview, isTrue);
      expect(context.session.canCommit, isFalse);
      expect(context.session.assignments.single.source.sourceCell, 'OCR-TEXT:R2C2');
      expect(
        context.session.imageProvenance?.croppedFingerprint,
        'sha256:cropped-image-fixture',
      );
      expect(context.session.imageProvenance?.hasOriginalImageTransform, isTrue);
      expect(context.session.sourceObservations.map((item) => item.id), ['ocr-date-1', 'ocr-date-2', 'ocr-employee', 'ocr-shift']);

      final source = context.session.assignments.single.source;
      final sourceId = GridRosterCanonicalConverter.assignmentId(
        context.session.sourceFingerprint,
        source,
      );
      final conversion = workflow.convert(
        context: context,
        employees: [_employee],
        shiftTemplates: const [dayShift],
        decisions: {
          sourceId: GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            reviewerId: 'image-reviewer',
            reviewedAtUtc: createdAt,
          ),
        },
        importRunId: 'image-ocr-import-run',
        parserVersion: 'image-grid/1',
        createdAtUtc: createdAt,
        ocrLayoutReview: GridRosterOcrLayoutReview(
          sourceFingerprint: context.session.sourceFingerprint,
          coordinateSpace: context.session.sourceObservations.first.coordinateSpace,
          orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
          dateHeaderIndex: 0,
          employeeHeaderIndex: 0,
          reviewerId: 'image-reviewer',
          reviewedAtUtc: createdAt,
          sourceObservationIds: context.session.sourceObservations
              .map((item) => item.id)
              .toList(),
        ),
        ocrCellMappings: {
          sourceId: GridRosterOcrCellMapping(
            sourceAssignmentId: sourceId,
            sourceFingerprint: context.session.sourceFingerprint,
            coordinateSpace: context.session.sourceObservations.first.coordinateSpace,
            dateObservationId: 'ocr-date-1',
            employeeObservationId: 'ocr-employee',
            shiftObservationId: 'ocr-shift',
            reviewerId: 'image-reviewer',
            reviewedAtUtc: createdAt,
            dateCellBounds: RosterSourceBounds(
              left: 0.05,
              top: 0.05,
              right: 0.35,
              bottom: 0.20,
            ),
            employeeCellBounds: RosterSourceBounds(
              left: 0.05,
              top: 0.30,
              right: 0.35,
              bottom: 0.45,
            ),
            shiftCellBounds: RosterSourceBounds(
              left: 0.55,
              top: 0.30,
              right: 0.85,
              bottom: 0.45,
            ),
          ),
        },
      );
      expect(conversion, isA<Success<GridRosterCanonicalConversionResult>>());

      final committed = await workflow.commit(
        context: context,
        conversion:
            (conversion as Success<GridRosterCanonicalConversionResult>).value,
      );
      expect(committed, isA<Success<Schedule>>());
      final assignment = repository.value!
          .month(DateTime(2026, 11, 1))!
          .day(DateTime(2026, 11, 1))!
          .assignments
          .single;
      expect(assignment.employee.id, _employee.id);
      expect(assignment.shift.id, 'day-template');

      final journal = await GridRosterBundleJournal(store: store)
          .recover('image-schedule');
      expect(journal, isNotNull);
      final committedJournal = journal!;
      expect(
        committedJournal.provenance.sourceFingerprint,
        'sha256:cropped-image-fixture',
      );
      expect(
        committedJournal.provenance.lifecycle,
        GridRosterImportLifecycle.committed,
      );
      expect(
        committedJournal.provenance.imageProvenance?.originalFingerprint,
        'sha256:original-image-fixture',
      );
      expect(
        committedJournal.provenance.imageProvenance?.croppedFingerprint,
        'sha256:cropped-image-fixture',
      );
      expect(committedJournal.provenance.imageProvenance?.cropRectInOriginalImage?.left, 200);
      expect(
        committedJournal.provenance.imageProvenance?.toMap()['cropTransformStatus'],
        'known',
      );
      expect(
        committedJournal.provenance.sourceObservations.first.coordinateSpace,
        'cropped_image_normalized_top_left',
      );
      expect(committedJournal.provenance.sourceObservations.first.text, '[redacted]');
      expect(committedJournal.provenance.sourceObservations.first.textRedacted, isTrue);
      expect(committedJournal.provenance.sourceObservations.first.bounds.left, 0.10);
      expect(
        committedJournal.provenance.assignments.single.sourceCellReference,
        'OCR-TEXT:R2C2',
      );
      expect(
        committedJournal.provenance.assignments.single.sourceLocationKind,
        RosterSourceLocationKind.imageBoundingBox,
      );
      expect(
        committedJournal.provenance.assignments.single.sourceBounds,
        isNotNull,
      );
      expect(
        committedJournal.provenance.assignments.single.sourceBounds!.left,
        closeTo(0.4, 0.000001),
      );
      final committedAssignment =
          committedJournal.provenance.assignments.single;
      final shiftCellBounds =
          committedAssignment.ocrCellMapping!.shiftCellBounds!;
      final assignmentBounds = committedAssignment.sourceBounds!;
      final originalBounds = committedJournal.provenance.imageProvenance!
          .mapCroppedBoundsToOriginalImage(shiftCellBounds);
      expect(assignmentBounds.left, closeTo(originalBounds.left, 0.000001));
      expect(assignmentBounds.top, closeTo(originalBounds.top, 0.000001));
      expect(assignmentBounds.right, closeTo(originalBounds.right, 0.000001));
      expect(assignmentBounds.bottom, closeTo(originalBounds.bottom, 0.000001));
      expect(
        committedJournal.provenance.assignments.single.reviewerId,
        'image-reviewer',
      );
      expect(
        committedJournal.provenance.assignments.single.reviewDecision,
        GridRosterReviewDecision.include,
      );
    },
  );

  test('scans a local workbook through review and canonical commit end-to-end', () async {
    final workbook = WorkbookInfo(
      file: ImportFile(
        name: 'roster.xlsx',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      ),
      worksheets: const [
        WorksheetInfo(name: 'GEN', rowCount: 3, columnCount: 8),
      ],
    );
    final report = workflow.scanWorkbook(
      workbook: workbook,
      readWorksheet: (_) => _validRows(),
    );
    expect(report.sourceFingerprint, startsWith('sha256:'));
    expect(report.assignments, hasLength(7));

    final reviewResult = await workflow.prepareReview(
      report: report,
      targetScheduleId: 'schedule-1',
      targetScheduleName: 'November roster',
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
    );
    expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
    final context =
        (reviewResult as Success<GridRosterImportReviewContext>).value;
    final decisions = {
      for (final review in context.session.assignments)
        GridRosterCanonicalConverter.assignmentId(
          context.session.sourceFingerprint,
          review.source,
        ): GridRosterAssignmentDecision(
          include: true,
          shiftTemplateId: _genTemplate.id,
          employeeId: _employee.id,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: createdAt,
        ),
    };
    final conversion = workflow.convert(
      context: context,
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: decisions,
      importRunId: 'end-to-end-grid-run',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );
    expect(conversion, isA<Success<GridRosterCanonicalConversionResult>>());
    final committed = await workflow.commit(
      context: context,
      conversion:
          (conversion as Success<GridRosterCanonicalConversionResult>).value,
    );

    expect(committed, isA<Success<Schedule>>());
    expect(repository.value?.months, hasLength(1));
    expect(repository.value!.month(DateTime(2026, 11, 1))!.days, hasLength(30));
    expect(
      repository.value!.month(DateTime(2026, 11, 1))!
          .day(DateTime(2026, 11, 7))!
          .assignments,
      hasLength(1),
    );
  });

  test('runs review, conversion, journal commit and canonical repository save', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);

    final saved = await workflow.commit(
      context: context,
      conversion: conversion,
    );

    expect(saved, isA<Success<Schedule>>());
    expect(repository.value?.id, 'schedule-1');
    expect(
      repository.value!.month(DateTime(2026, 11, 1))!
          .day(DateTime(2026, 11, 1))!
          .assignments,
      hasLength(1),
    );
    expect(await workflow.recover('schedule-1'), isA<Success<Schedule?>>());
  });


  test('prepares a durable source revision diff against the last committed import', () async {
    MonthlyRosterParseReport revisionReport(String fingerprint) {
      final assignment = MonthlyRosterAssignment(
        sectionTitle: 'GEN November 2026',
        rowLabel: 'GEN',
        rowIndex: 2,
        workerName: 'Somchai Example',
        date: DateTime(2026, 11, 1),
        sourceCell: 'B3',
        sheetId: 0,
        sheetTitle: 'November',
      );
      return MonthlyRosterParseReport(
        sections: [
          MonthlyRosterSection(
            title: 'GEN November 2026',
            headerRowIndex: 1,
            startDate: DateTime(2026, 11, 1),
            endDate: DateTime(2026, 11, 30),
            assignments: [assignment],
            sourceSheetId: 0,
            sourceSheetTitle: 'November',
          ),
        ],
        warnings: const [],
        sourceFingerprint: fingerprint,
      );
    }

    final firstContextResult = await workflow.prepareReview(
      report: revisionReport('sha256:revision-one'),
      targetScheduleId: 'revision-schedule',
      targetScheduleName: 'Revision roster',
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
    );
    expect(firstContextResult, isA<Success<GridRosterImportReviewContext>>());
    final firstContext =
        (firstContextResult as Success<GridRosterImportReviewContext>).value;
    final firstConversion = workflow.convert(
      context: firstContext,
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {
        GridRosterCanonicalConverter.assignmentId(
          firstContext.session.sourceFingerprint,
          firstContext.session.assignments.single.source,
        ): GridRosterAssignmentDecision(
          include: true,
          employeeId: _employee.id,
          shiftTemplateId: _genTemplate.id,
          reviewerId: 'reviewer',
          reviewedAtUtc: createdAt,
        ),
      },
      importRunId: 'revision-run-one',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );
    expect(firstConversion, isA<Success<GridRosterCanonicalConversionResult>>());
    final committed = await workflow.commit(
      context: firstContext,
      conversion:
          (firstConversion as Success<GridRosterCanonicalConversionResult>).value,
    );
    expect(committed, isA<Success<Schedule>>());

    final secondContextResult = await workflow.prepareReview(
      report: revisionReport('sha256:revision-two'),
      targetScheduleId: 'revision-schedule',
      targetScheduleName: 'Revision roster',
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
    );
    expect(secondContextResult, isA<Success<GridRosterImportReviewContext>>());
    final secondContext =
        (secondContextResult as Success<GridRosterImportReviewContext>).value;

    expect(secondContext.revisionDiff, isNotNull);
    expect(secondContext.revisionDiff!.previousImportRunId, 'revision-run-one');
    expect(secondContext.revisionDiff!.matchedNeedsReviewCount, 1);
    expect(secondContext.revisionDiff!.addedCount, 0);
    expect(secondContext.revisionDiff!.removedCount, 0);
    expect(secondContext.revisionDiff!.ambiguousCount, 0);
    expect(secondContext.revisionDiff!.canCommit, isFalse);
    expect(
      secondContext.revisionDiff!.changes.single.canOfferPriorDecision,
      isFalse,
    );
    final oldDecisionId = GridRosterCanonicalConverter.assignmentId(
      firstContext.session.sourceFingerprint,
      firstContext.session.assignments.single.source,
    );
    final newDecisionId = GridRosterCanonicalConverter.assignmentId(
      secondContext.session.sourceFingerprint,
      secondContext.session.assignments.single.source,
    );
    expect(newDecisionId, isNot(oldDecisionId));
    final decision = GridRosterAssignmentDecision(
      include: true,
      employeeId: _employee.id,
      shiftTemplateId: _genTemplate.id,
      reviewerId: 'reviewer',
      reviewedAtUtc: createdAt,
    );
    final staleConversion = workflow.convert(
      context: secondContext,
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {oldDecisionId: decision},
      importRunId: 'revision-run-two',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );
    expect(staleConversion, isA<ValidationFailure<GridRosterCanonicalConversionResult>>());
    final journal = GridRosterBundleJournal(store: store);
    final beforeNewReview = await journal.recover('revision-schedule');
    expect(beforeNewReview, isNotNull);
    expect(beforeNewReview!.provenance.importRunId, 'revision-run-one');
    expect(beforeNewReview.provenance.sourceFingerprint, 'sha256:revision-one');
    // Explicitly exclude the unchanged source assignment in this revision.
    // The converter preserves existing canonical assignments and rejects
    // duplicate included assignments rather than silently replacing them.
    final secondDecision = GridRosterAssignmentDecision(
      include: false,
      reviewerId: 'reviewer',
      reviewedAtUtc: createdAt,
    );
    final secondConversion = workflow.convert(
      context: secondContext,
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
      decisions: {newDecisionId: secondDecision},
      importRunId: 'revision-run-two',
      parserVersion: 'grid-parser/1',
      createdAtUtc: createdAt,
    );
    expect(secondConversion, isA<Success<GridRosterCanonicalConversionResult>>());
    final secondCommit = await workflow.commit(
      context: secondContext,
      conversion:
          (secondConversion as Success<GridRosterCanonicalConversionResult>).value,
    );
    expect(secondCommit, isA<Success<Schedule>>());
    final afterNewReview = await journal.recover('revision-schedule');
    expect(afterNewReview, isNotNull);
    expect(afterNewReview!.provenance.importRunId, 'revision-run-two');
    expect(afterNewReview.provenance.sourceFingerprint, 'sha256:revision-two');

  });

  test('commit verifies the exact persisted Schedule before reporting success', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.returnWrongReadbackAfterSave = true;

    final result = await workflow.commit(
      context: context,
      conversion: conversion,
    );

    expect(result, isA<PersistenceFailure<Schedule>>());
    // Compare the canonical aggregate, not object identity after conversion.
    expect(
      const ScheduleJsonCodec().encode(repository.value!),
      const ScheduleJsonCodec().encode(conversion.schedule),
    );
    expect(
      await GridRosterBundleJournal(store: store).recover('schedule-1'),
      isNotNull,
      reason: 'The committed journal must remain available for recovery.',
    );
  });

  test('recovery replays committed journal after canonical save failure', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.failNextSave = true;

    final commit = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(commit, isA<PersistenceFailure<Schedule>>());
    expect(repository.value, isNull);

    final inspection = await workflow.inspectRecovery('schedule-1');
    expect(inspection, isA<Success<GridRosterRecoveryAssessment>>());
    final assessment =
        (inspection as Success<GridRosterRecoveryAssessment>).value;
    expect(assessment.disposition, GridRosterRecoveryDisposition.ready);
    expect(repository.value, isNull);

    final recovered = await workflow.recoverAssessment(assessment);
    expect(recovered, isA<Success<Schedule?>>());
    expect(repository.value?.id, 'schedule-1');
    expect(
      repository.value!.month(DateTime(2026, 11, 1))!
          .day(DateTime(2026, 11, 1))!
          .assignments,
      hasLength(1),
    );
  });

  test('recovery verifies the exact persisted Schedule before reporting success', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.failNextSave = true;
    final commit = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(commit, isA<PersistenceFailure<Schedule>>());

    final inspection = await workflow.inspectRecovery('schedule-1');
    expect(inspection, isA<Success<GridRosterRecoveryAssessment>>());
    final assessment =
        (inspection as Success<GridRosterRecoveryAssessment>).value;
    expect(assessment.disposition, GridRosterRecoveryDisposition.ready);
    repository.returnWrongReadbackAfterSave = true;

    final recovered = await workflow.recoverAssessment(assessment);

    expect(recovered, isA<PersistenceFailure<Schedule?>>());
    expect(
      const ScheduleJsonCodec().encode(repository.value!),
      const ScheduleJsonCodec().encode(conversion.schedule),
    );
  });

  test('recovery refuses to overwrite a newer canonical Schedule', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.failNextSave = true;

    final commit = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(commit, isA<PersistenceFailure<Schedule>>());
    final newerSchedule = Schedule(
      id: 'schedule-1',
      name: 'Edited by another workflow',
    );
    repository.value = newerSchedule;

    final inspection = await workflow.inspectRecovery('schedule-1');
    expect(inspection, isA<Success<GridRosterRecoveryAssessment>>());
    final assessment =
        (inspection as Success<GridRosterRecoveryAssessment>).value;
    expect(assessment.disposition, GridRosterRecoveryDisposition.conflict);

    final recovered = await workflow.recoverAssessment(assessment);
    expect(recovered, isA<ValidationFailure<Schedule?>>());
    expect(repository.value, same(newerSchedule));
  });

  test('recover never replays a ready journal without an explicit reviewed assessment', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.failNextSave = true;

    final commit = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(commit, isA<PersistenceFailure<Schedule>>());
    expect(repository.value, isNull);

    final result = await workflow.recover('schedule-1');

    expect(result, isA<ValidationFailure<Schedule?>>());
    expect(repository.value, isNull);
  });

  test('recovery is idempotent when canonical Schedule already matches journal', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    final committed = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(committed, isA<Success<Schedule>>());
    final accepted = repository.value;

    final recovered = await workflow.recover('schedule-1');

    expect(recovered, isA<Success<Schedule?>>());
    expect(repository.value, same(accepted));
  });

  test('persists PREPARED remotely before COMMITTED and canonical save', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    final remote = _MemoryRemoteJournalGateway();
    final remoteWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );

    final result = await remoteWorkflow.commit(
      context: context,
      conversion: conversion,
    );

    expect(result, isA<Success<Schedule>>());
    expect(remote.calls, ['prepared', 'committed']);
    expect(repository.value?.id, 'schedule-1');
  });

  test('does not save canonical Schedule when remote COMMITTED stage fails', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    final remote = _MemoryRemoteJournalGateway()..failCommitted = true;
    final remoteWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );

    final result = await remoteWorkflow.commit(
      context: context,
      conversion: conversion,
    );

    expect(result, isA<PersistenceFailure<Schedule>>());
    expect(remote.calls, ['prepared', 'committed']);
    expect(repository.value, isNull);
    expect(await GridRosterBundleJournal(store: store).recover('schedule-1'),
        isNotNull);
  });

  test('recovers a committed remote journal when the local device has no journal', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    final acceptedFingerprint = workflow.scheduleFingerprint(conversion.schedule);
    final committedProvenance = conversion.committedProvenance(
      acceptedScheduleFingerprint: acceptedFingerprint,
    );
    final remote = _MemoryRemoteJournalGateway()
      ..recoverySnapshot = GridRosterBundleJournalSnapshot(
        schedule: conversion.schedule,
        provenance: committedProvenance,
        generation: 0,
      );
    final remoteWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );

    final inspection = await remoteWorkflow.inspectRecovery('schedule-1');
    expect(inspection, isA<Success<GridRosterRecoveryAssessment>>());
    final assessment =
        (inspection as Success<GridRosterRecoveryAssessment>).value;
    expect(assessment.disposition, GridRosterRecoveryDisposition.ready);

    final recovered = await remoteWorkflow.recoverAssessment(assessment);
    expect(recovered, isA<Success<Schedule?>>());
    expect(repository.value?.id, 'schedule-1');
    expect(
      const ScheduleJsonCodec().encode(repository.value!),
      const ScheduleJsonCodec().encode(conversion.schedule),
    );
  });

  test('review fails closed when repository cannot provide an authoritative revision', () async {
    final unversioned = _UnversionedScheduleRepository();
    final unversionedWorkflow = GridRosterImportWorkflow(
      scheduleRepository: unversioned,
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    final result = await unversionedWorkflow.prepareReview(
      report: _report(),
      targetScheduleId: 'schedule-1',
      targetScheduleName: 'November roster',
      employees: [_employee],
      shiftTemplates: const [],
    );

    expect(result, isA<PersistenceFailure<GridRosterImportReviewContext>>());
    expect(unversioned.saveCount, 0);
  });

  test('blocks a committed recovery candidate with a mismatched Schedule fingerprint', () async {
    final context = await prepareContext();
    final conversion = convertContext(context, runId: 'tampered-fingerprint');
    final invalidProvenance = conversion.committedProvenance(
      acceptedScheduleFingerprint: "sha256:${List.filled(64, '0').join()}",
    );
    final invalidSnapshot = GridRosterBundleJournalSnapshot(
      schedule: conversion.schedule,
      provenance: invalidProvenance,
      generation: 1,
      journaledAtUtc: createdAt,
    );
    final remote = _MemoryRemoteJournalGateway()
      ..recoverySnapshots = [invalidSnapshot];
    final recoveryWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );

    final result = await recoveryWorkflow.inspectRecovery('schedule-1');

    expect(result, isA<ValidationFailure<GridRosterRecoveryAssessment>>());
    expect(repository.value, isNull);
  });

  test('selects the remote journal candidate matching the live Schedule over a newer loser', () async {
    final context = await prepareContext();
    final conversion = convertContext(context, runId: 'applied-winner');
    final committed = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(committed, isA<Success<Schedule>>());

    final localSnapshot = await GridRosterBundleJournal(
      store: store,
    ).recover('schedule-1');
    expect(localSnapshot, isNotNull);
    final losingSchedule = Schedule(
      id: 'schedule-1',
      name: 'Later losing candidate',
    );
    final losingProvenance = conversion.committedProvenance(
      acceptedScheduleFingerprint: workflow.scheduleFingerprint(losingSchedule),
    );
    final losingSnapshot = GridRosterBundleJournalSnapshot(
      schedule: losingSchedule,
      provenance: GridRosterImportProvenance(
        importRunId: 'later-losing-run',
        sourceFingerprint: losingProvenance.sourceFingerprint,
        parserVersion: losingProvenance.parserVersion,
        createdAtUtc: losingProvenance.createdAtUtc.add(
          const Duration(seconds: 1),
        ),
        targetScheduleId: losingProvenance.targetScheduleId,
        targetScheduleRevision: losingProvenance.targetScheduleRevision,
        lifecycle: GridRosterImportLifecycle.committed,
        acceptedScheduleFingerprint:
            losingProvenance.acceptedScheduleFingerprint,
        sourceRevisionId: losingProvenance.sourceRevisionId,
        imageProvenance: losingProvenance.imageProvenance,
        ocrLayoutReview: losingProvenance.ocrLayoutReview,
        sectionOcrLayoutReviews: losingProvenance.sectionOcrLayoutReviews,
        regionCandidates: losingProvenance.regionCandidates,
        sourceObservations: losingProvenance.sourceObservations,
        sections: losingProvenance.sections,
        assignments: losingProvenance.assignments,
        diagnostics: losingProvenance.diagnostics,
      ),
      generation: localSnapshot!.generation + 1,
      journaledAtUtc: localSnapshot.provenance.createdAtUtc.add(
        const Duration(seconds: 1),
      ),
    );
    final remote = _MemoryRemoteJournalGateway()
      ..recoverySnapshots = [localSnapshot, losingSnapshot];
    final reader = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );

    final result = await reader.inspectRecovery('schedule-1');

    expect(result, isA<Success<GridRosterRecoveryAssessment>>());
    final assessment = (result as Success<GridRosterRecoveryAssessment>).value;
    expect(
      assessment.disposition,
      GridRosterRecoveryDisposition.alreadyApplied,
    );
    expect(assessment.importRunId, localSnapshot.provenance.importRunId);
  });

  test('recovery confirmation selects its exact run among remote candidates', () async {
    final context = await prepareContext();
    final winnerConversion = convertContext(
      context,
      runId: 'recovery-winner',
    );
    final loserConversion = convertContext(
      context,
      runId: 'recovery-loser',
    );
    final winnerSnapshot = _committedSnapshot(
      conversion: winnerConversion,
      workflow: workflow,
      generation: 1,
      journaledAtUtc: createdAt,
    );
    final losingSchedule = Schedule(
      id: 'schedule-1',
      name: 'Newer unselected candidate',
    );
    final losingSnapshot = _committedSnapshot(
      conversion: loserConversion,
      workflow: workflow,
      generation: 2,
      journaledAtUtc: createdAt.add(const Duration(seconds: 1)),
      scheduleOverride: losingSchedule,
    );
    final remote = _MemoryRemoteJournalGateway()
      ..recoverySnapshots = [winnerSnapshot, losingSnapshot];
    final recoveryWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
      remoteJournalGateway: remote,
    );
    final assessment = GridRosterRecoveryAssessment(
      scheduleId: 'schedule-1',
      disposition: GridRosterRecoveryDisposition.ready,
      currentSchedule: null,
      candidateSchedule: winnerSnapshot.schedule,
      expectedRevision: context.targetScheduleRevision,
      importRunId: winnerSnapshot.provenance.importRunId,
      acceptedScheduleFingerprint:
          winnerSnapshot.provenance.acceptedScheduleFingerprint,
      message: 'Reviewed candidate selected before confirmation.',
    );

    final result = await recoveryWorkflow.recoverAssessment(assessment);

    expect(result, isA<Success<Schedule?>>());
    expect(repository.value?.name, winnerSnapshot.schedule.name);
    expect(
      (result as Success<Schedule?>).value?.name,
      winnerSnapshot.schedule.name,
    );
  });

  test('serializes concurrent commits across workflow instances for one Schedule', () async {
    final context = await prepareContext();
    final secondWorkflow = GridRosterImportWorkflow(
      scheduleRepository: repository,
      journal: GridRosterBundleJournal(store: store),
    );
    final firstConversion = convertContext(
      context,
      runId: 'parallel-import-a',
    );
    final secondConversion = convertContext(
      context,
      runId: 'parallel-import-b',
      usingWorkflow: secondWorkflow,
    );

    final results = await Future.wait([
      workflow.commit(context: context, conversion: firstConversion),
      secondWorkflow.commit(context: context, conversion: secondConversion),
    ]);

    expect(
      results.whereType<Success<Schedule>>(),
      hasLength(1),
    );
    expect(
      results.whereType<Failure<Schedule>>(),
      hasLength(1),
    );
    final recovered = await GridRosterBundleJournal(store: store).recover('schedule-1');
    expect(recovered, isNotNull);
    expect(
      const ScheduleJsonCodec().encode(recovered!.schedule),
      const ScheduleJsonCodec().encode(repository.value!),
    );
    expect(
      recovered.provenance.acceptedScheduleFingerprint,
      workflow.scheduleFingerprint(repository.value!),
    );
  });

  test('Grid commit fails closed when another writer wins after the final read', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.changeBeforeConditionalSave = true;

    final result = await workflow.commit(context: context, conversion: conversion);

    expect(result, isA<ValidationFailure<Schedule>>());
    expect(repository.value?.name, 'Concurrent writer');
    expect(store.values, isNotEmpty);
  });

  test('review revision rejects an A to B to A Schedule change (ABA)', () async {
    final original = Schedule(id: 'schedule-1', name: 'Original A');
    repository.value = original;
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.value = Schedule(id: 'schedule-1', name: 'Temporary B');
    repository.value = original;
    final result = await workflow.commit(context: context, conversion: conversion);
    expect(result, isA<ValidationFailure<Schedule>>());
    expect(repository.value, same(original));
    expect(store.values, isEmpty);
  });

  test('re-imported source invalidates decisions from the previous review session', () async {
    final oldContext = await prepareContext();
    final oldConversion = convertContext(oldContext);
    final originalReport = _report();
    final refreshedReport = MonthlyRosterParseReport(
      sections: originalReport.sections,
      warnings: originalReport.warnings,
      sourceSheetCount: originalReport.sourceSheetCount,
      sourceFingerprint: 'sha256:source-refreshed',
    );
    final refreshedResult = await workflow.prepareReview(
      report: refreshedReport,
      targetScheduleId: 'schedule-1',
      targetScheduleName: 'November roster',
      employees: [_employee],
      shiftTemplates: const [],
    );
    expect(refreshedResult, isA<Success<GridRosterImportReviewContext>>());
    final refreshedContext =
        (refreshedResult as Success<GridRosterImportReviewContext>).value;

    final result = await workflow.commit(
      context: refreshedContext,
      conversion: oldConversion,
    );

    expect(result, isA<ValidationFailure<Schedule>>());
    expect(repository.value, isNull);
    expect(store.values, isEmpty);
  });

  test('commit rejects a Schedule changed after the review snapshot', () async {
    final context = await prepareContext();
    final conversion = convertContext(context);
    repository.value = Schedule(id: 'schedule-1', name: 'Changed elsewhere');

    final result = await workflow.commit(
      context: context,
      conversion: conversion,
    );
    expect(result, isA<ValidationFailure<Schedule>>());
    expect(store.values, isEmpty);
  });



  test(
    'runs XLSX bytes through reader, Grid review, canonical commit and journal read-back',
    () async {
      final sourceWorkbook = excel.Excel.createExcel();
      sourceWorkbook.rename('Sheet1', 'Roster source');
      final sourceSheet = sourceWorkbook['Roster source'];
      sourceSheet.appendRow([
        excel.TextCellValue(''),
        excel.TextCellValue('เวรเช้า'),
      ]);
      sourceSheet.appendRow([
        excel.TextCellValue('ประจำเดือน พฤศจิกายน พ.ศ. 2569'),
      ]);
      for (var day = 1; day <= 7; day++) {
        sourceSheet.appendRow([
          excel.IntCellValue(day),
          excel.TextCellValue('บุคลากร $day'),
        ]);
      }

      final sourceFile = ImportFile(
        name: 'source-workbook-e2e.xlsx',
        bytes: Uint8List.fromList(sourceWorkbook.encode()!),
      );
      final reader = ExcelReaderService();
      final workbook = reader.openWorkbook(sourceFile);
      final report = workflow.scanWorkbook(
        workbook: workbook,
        readWorksheet: reader.readWorksheetForImport,
      );

      expect(report.sourceSheetCount, 1);
      expect(report.sections, hasLength(1));
      expect(report.assignments, hasLength(7));
      expect(report.sourceFingerprint, startsWith('sha256:'));
      expect(
        report.assignments.map((item) => item.sourceCell).toSet(),
        {'B3', 'B4', 'B5', 'B6', 'B7', 'B8', 'B9'},
      );

      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'xlsx-source-e2e',
        targetScheduleName: 'XLSX source E2E',
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      expect(context.session.requiresHumanReview, isTrue);
      expect(context.session.canCommit, isFalse);

      final decisions = <String, GridRosterAssignmentDecision>{
        for (final item in context.session.assignments)
          GridRosterCanonicalConverter.assignmentId(
            context.session.sourceFingerprint,
            item.source,
          ): GridRosterAssignmentDecision(
            include: true,
            // No catalog template is selected: the source label is arbitrary.
            // The reviewer supplies the time evidence directly below.
            employeeId: _employee.id,
            reviewerId: 'xlsx-source-reviewer',
            reviewedAtUtc: createdAt,
            // The source label is intentionally not a GEN alias. The reviewer
            // confirms times explicitly instead of forcing a template match.
            startTime: const Duration(hours: 7, minutes: 30),
            endTime: const Duration(hours: 12),
          ),
      };
      final conversionResult = workflow.convert(
        context: context,
        employees: [_employee],
        shiftTemplates: const [_genTemplate],
        decisions: decisions,
        importRunId: 'xlsx-source-e2e-run',
        parserVersion: 'xlsx-grid-e2e/1',
        createdAtUtc: createdAt,
      );
      expect(
        conversionResult,
        isA<Success<GridRosterCanonicalConversionResult>>(),
      );
      final conversion =
          (conversionResult as Success<GridRosterCanonicalConversionResult>)
              .value;
      final committed = await workflow.commit(
        context: context,
        conversion: conversion,
      );

      expect(committed, isA<Success<Schedule>>());
      expect(repository.value, isNotNull);
      final recovered = await GridRosterBundleJournal(store: store)
          .recover('xlsx-source-e2e');
      expect(recovered, isNotNull);
      expect(
        recovered!.provenance.sourceFingerprint,
        report.sourceFingerprint,
      );
      expect(
        recovered.provenance.lifecycle,
        GridRosterImportLifecycle.committed,
      );
      expect(recovered.provenance.assignments, hasLength(7));
      expect(
        recovered.provenance.assignments
            .map((item) => item.sourceCellReference)
            .toSet(),
        {'B3', 'B4', 'B5', 'B6', 'B7', 'B8', 'B9'},
      );
      expect(
        const ScheduleJsonCodec().encode(recovered.schedule),
        const ScheduleJsonCodec().encode(repository.value!),
      );
    },
  );

  test('explicit embedded-media OCR retains hash lineage in review without assignments', () async {
    final asset = XlsxEmbeddedMediaAsset(
      workbookFingerprint: 'sha256:source-1',
      mediaPartName: 'xl/media/embedded.png',
      sha256: 'sha256:embedded-media',
      mimeType: 'image/png',
      width: 100,
      height: 50,
      sources: const [
        XlsxEmbeddedMediaSource(
          worksheetName: 'November',
          drawingPartName: 'xl/drawings/drawing1.xml',
          anchorType: 'twoCellAnchor',
          relationshipId: 'rIdEmbedded',
          fromRowIndex: 1,
          fromColumnIndex: 2,
          toRowIndex: 12,
          toColumnIndex: 9,
        ),
      ],
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    final sourceReport = MonthlyRosterParseReport(
      sections: _report().sections,
      warnings: const [],
      sourceFingerprint: 'sha256:source-1',
      embeddedMediaAssets: [asset],
      embeddedMediaEvidence: [
        XlsxEmbeddedMediaEvidence.fromAsset(asset),
      ],
    );
    final enriched = await workflow.recognizeEmbeddedWorkbookMedia(
      report: sourceReport,
      service: XlsxEmbeddedMediaOcrService(
        recognizer: (bytes) async {
          expect(bytes, [1, 2, 3]);
          return RosterOcrResult(
            text: 'P1 เช้า',
            observations: [
              RosterOcrObservation(
                id: 'provider-word-1',
                text: 'P1',
                bounds: RosterSourceBounds(
                  left: 0.1,
                  top: 0.2,
                  right: 0.3,
                  bottom: 0.4,
                ),
                confidence: 98,
              ),
            ],
          );
        },
      ),
    );

    expect(enriched.assignments, hasLength(sourceReport.assignments.length));
    expect(enriched.sections, hasLength(sourceReport.sections.length));
    expect(enriched.embeddedMediaAssets.single, same(asset));
    expect(enriched.sourceObservations, hasLength(1));
    expect(enriched.sourceObservations.single.text, 'P1');
    expect(
      enriched.sourceObservations.single.coordinateSpace,
      'xlsx_embedded_image_normalized_top_left',
    );
    expect(enriched.embeddedMediaEvidence, hasLength(1));
    expect(
      enriched.embeddedMediaEvidence.single.workbookFingerprint,
      'sha256:source-1',
    );
    expect(
      enriched.embeddedMediaEvidence.single.sha256,
      'sha256:embedded-media',
    );
    expect(
      enriched.embeddedMediaEvidence.single.ocrObservationIds,
      enriched.sourceObservations.map((item) => item.id),
    );

    final review = await workflow.prepareReview(
      report: enriched,
      targetScheduleId: 'schedule-1',
      targetScheduleName: 'November roster',
      employees: [_employee],
      shiftTemplates: const [_genTemplate],
    );
    expect(review, isA<Success<GridRosterImportReviewContext>>());
    final session =
        (review as Success<GridRosterImportReviewContext>).value.session;
    expect(session.embeddedMediaAssets.single, same(asset));
    expect(session.embeddedMediaEvidence.single.sha256, 'sha256:embedded-media');
    expect(session.sourceObservations.single.id, enriched.sourceObservations.single.id);
    expect(session.assignments, hasLength(sourceReport.assignments.length));
  });

  test('rejects embedded-media OCR from a stale workbook fingerprint', () async {
    final asset = XlsxEmbeddedMediaAsset(
      workbookFingerprint: 'sha256:old-workbook',
      mediaPartName: 'xl/media/old.png',
      sha256: 'sha256:old-media',
      mimeType: 'image/png',
      width: 10,
      height: 10,
      sources: const [
        XlsxEmbeddedMediaSource(
          worksheetName: 'Roster',
          drawingPartName: 'xl/drawings/drawing1.xml',
          anchorType: 'oneCellAnchor',
          relationshipId: 'rIdOld',
        ),
      ],
      bytes: Uint8List.fromList([1]),
    );
    final report = MonthlyRosterParseReport(
      sections: _report().sections,
      warnings: const [],
      sourceFingerprint: 'sha256:source-1',
      embeddedMediaAssets: [asset],
    );

    await expectLater(
      workflow.recognizeEmbeddedWorkbookMedia(
        report: report,
        service: XlsxEmbeddedMediaOcrService(
          recognizer: (_) async => RosterOcrResult(
            text: '',
            observations: const [],
          ),
        ),
      ),
      throwsStateError,
    );
  });

}

SpreadsheetSnapshot _googleSheetsSnapshot() {
  return SpreadsheetSnapshot(
    spreadsheetId: 'google-sheet-e2e',
    title: 'E2E roster',
    locale: 'th_TH',
    timeZone: 'Asia/Bangkok',
    sheets: [
      _googleSheetsSheet(
        id: 41,
        title: 'เวรหลัก',
        shiftLabel: 'GEN',
        startDay: 1,
      ),
      _googleSheetsSheet(
        id: 73,
        title: 'คลินิก',
        shiftLabel: 'GEN',
        startDay: 8,
      ),
    ],
  );
}

SpreadsheetSheetSnapshot _googleSheetsSheet({
  required int id,
  required String title,
  required String shiftLabel,
  required int startDay,
}) {
  final endDay = startDay + 6;
  return SpreadsheetSheetSnapshot(
    sheetId: id,
    title: title,
    rowCount: 3,
    columnCount: 8,
    mergedRanges: const [],
    cells: [
      SheetCell(
        sheetId: id,
        rowIndex: 0,
        columnIndex: 0,
        a1: 'A1',
        formattedValue:
            '$shiftLabel ประจำเดือน $startDay พฤศจิกายน พ.ศ. 2569 - $endDay พฤศจิกายน พ.ศ. 2569',
      ),
      SheetCell(
        sheetId: id,
        rowIndex: 1,
        columnIndex: 0,
        a1: 'A2',
        formattedValue: 'วันที่',
      ),
      for (var day = startDay; day <= endDay; day++)
        SheetCell(
          sheetId: id,
          rowIndex: 1,
          columnIndex: day - startDay + 1,
          a1: '${_googleSheetsColumnName(day - startDay + 1)}2',
          formattedValue: '$day',
        ),
      SheetCell(
        sheetId: id,
        rowIndex: 2,
        columnIndex: 0,
        a1: 'A3',
        formattedValue: shiftLabel,
      ),
      SheetCell(
        sheetId: id,
        rowIndex: 2,
        columnIndex: 1,
        a1: 'B3',
        formattedValue: 'Somchai Example',
      ),
      for (var column = 2; column < 8; column++)
        SheetCell(
          sheetId: id,
          rowIndex: 2,
          columnIndex: column,
          a1: '${_googleSheetsColumnName(column)}3',
        ),
    ],
  );
}

String _googleSheetsColumnName(int zeroBasedColumn) {
  var value = zeroBasedColumn + 1;
  var result = '';
  while (value > 0) {
    final remainder = (value - 1) % 26;
    result = String.fromCharCode(65 + remainder) + result;
    value = (value - 1) ~/ 26;
  }
  return result;
}

MonthlyRosterParseReport _report() {
  return MonthlyRosterParseReport(
    sections: [
      MonthlyRosterSection(
        title: 'GEN November 2026',
        headerRowIndex: 1,
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
        assignments: [
          MonthlyRosterAssignment(
            sectionTitle: 'GEN November 2026',
            rowLabel: 'GEN',
            rowIndex: 2,
            workerName: 'Somchai Example',
            date: DateTime(2026, 11, 1),
            sourceCell: 'B3',
          ),
        ],
      ),
    ],
    warnings: const [],
    sourceFingerprint: 'sha256:source-1',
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


List<ExcelRow> _validRows() {
  return [
    ExcelRow(
      index: 0,
      cells: const [
        ExcelCell(
          rowIndex: 0,
          columnIndex: 0,
          value: 'GEN คลินิก 1 พฤศจิกายน 2569 - 7 พฤศจิกายน 2569',
        ),
      ],
    ),
    ExcelRow(
      index: 1,
      cells: [
        const ExcelCell(rowIndex: 1, columnIndex: 0, value: 'วันที่'),
        for (var day = 1; day <= 7; day++)
          ExcelCell(rowIndex: 1, columnIndex: day, value: day),
      ],
    ),
    ExcelRow(
      index: 2,
      cells: [
        const ExcelCell(rowIndex: 2, columnIndex: 0, value: 'GEN'),
        for (var day = 1; day <= 7; day++)
          ExcelCell(
            rowIndex: 2,
            columnIndex: day,
            value: 'Somchai Example',
          ),
      ],
    ),
  ];
}

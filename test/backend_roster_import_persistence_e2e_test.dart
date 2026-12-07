import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/schedule/data/backend_schedule_repository.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart'
    show ScheduleKeyEnumerator, ScheduleKeyValueStore;
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/data/backend_grid_roster_import_journal_gateway.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/workflow/application/canonical_schedule_event_mapper.dart';
import 'package:phakphum_calendar/features/workflow/application/workflow_preview_builder.dart';

void main() {
  test(
    'six-month multi-section XLSX import preserves section and assignment provenance through backend round-trip',
    () async {
      const scheduleId = 'e2e-six-month-multi-section-roster';
      final requests = <http.Request>[];
      final journalRecords = <Map<String, dynamic>>[];
      Map<String, dynamic>? storedSchedule;
      var revision = 'absent:$scheduleId';
      var generation = 0;
      var requestSequence = 0;

      String nextRequestId() =>
          'e2e-request-${(++requestSequence).toString().padLeft(4, '0')}';

      final httpClient = MockClient((request) async {
        requests.add(request);
        expect(request.headers['authorization'], 'Bearer e2e-google-token');
        expect(
          RegExp(r'^[A-Za-z0-9._-]{8,128}$').hasMatch(
            request.headers['x-request-id'] ?? '',
          ),
          isTrue,
        );

        final path = request.url.path;
        if (request.method == 'GET' && path == '/api/v1/schedules/$scheduleId') {
          return _jsonResponse(
            {
              'data': storedSchedule,
              'revision': revision,
              'state': storedSchedule == null ? 'absent' : 'live',
            },
            request,
          );
        }

        if (request.method == 'GET' &&
            path == '/api/v1/schedules/$scheduleId/import-journals') {
          return _jsonResponse({'data': journalRecords}, request);
        }

        if (request.method == 'GET' &&
            path == '/api/v1/schedules/import-journals') {
          return _jsonResponse({
            'data': journalRecords
                .map((record) => record['schedule_id'])
                .toSet()
                .toList()
              ..sort(),
          }, request);
        }

        if (request.method == 'POST' &&
            path == '/api/v1/schedules/$scheduleId/import-journals') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['lifecycle'] == 'committed') {
            expect(
              journalRecords.any(
                (record) =>
                    record['import_run_id'] == body['import_run_id'] &&
                    record['lifecycle'] == 'prepared',
              ),
              isTrue,
              reason: 'The committed journal must follow its PREPARED record.',
            );
          }
          final record = <String, dynamic>{
            'schedule_id': scheduleId,
            'import_run_id': body['import_run_id'],
            'lifecycle': body['lifecycle'],
            'base_revision': body['base_revision'],
            'source_fingerprint': body['source_fingerprint'],
            'accepted_schedule_fingerprint':
                body['accepted_schedule_fingerprint'],
            'schedule': body['schedule'],
            'provenance': body['provenance'],
            'created_at': DateTime.utc(
              2026,
              12,
              5,
              12,
              0,
              journalRecords.length,
            ).toIso8601String(),
          };
          journalRecords.add(record);
          return _jsonResponse({'data': record}, request, statusCode: 201);
        }

        if (request.method == 'PUT' &&
            path == '/api/v1/schedules/$scheduleId') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['expected_revision'], revision);
          storedSchedule = Map<String, dynamic>.from(body['schedule'] as Map);
          generation++;
          final fingerprint = sha256.convert(
            utf8.encode(jsonEncode(storedSchedule)),
          );
          revision = 'v$generation:$fingerprint';
          return _jsonResponse({
            'data': storedSchedule,
            'revision': revision,
            'state': 'live',
          }, request, statusCode: 201);
        }

        return _jsonResponse(
          {
            'error': {
              'code': 'not_found',
              'message': 'Unexpected E2E request: ${request.method} $path',
            },
          },
          request,
          statusCode: 404,
        );
      });

      final scheduleRepository = BackendScheduleRepository(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'e2e-google-token',
        httpClient: httpClient,
        requestIdProvider: nextRequestId,
      );
      final remoteJournal = BackendGridRosterImportJournalGateway(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'e2e-google-token',
        httpClient: httpClient,
        requestIdProvider: nextRequestId,
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: scheduleRepository,
        journal: GridRosterBundleJournal(
          store: _MemoryJournalStore(),
        ),
        remoteJournalGateway: remoteJournal,
      );

      final dates = List<DateTime>.generate(
        181,
        (index) => DateTime(2026, 11, 1).add(Duration(days: index)),
      );
      final workbook = Excel.createExcel();
      workbook.rename('Sheet1', 'หลายแผนก');
      final sheet = workbook['หลายแผนก'];

      void appendSection({
        required String title,
        required String? firstWorker,
        required String? lastWorker,
      }) {
        sheet.appendRow([TextCellValue(title)]);
        sheet.appendRow([
          TextCellValue('วันที่'),
          for (final date in dates) IntCellValue(date.day),
        ]);
        sheet.appendRow([
          TextCellValue('D'),
          for (var index = 0; index < dates.length; index++)
            TextCellValue(
              index == 0
                  ? firstWorker ?? ''
                  : index == dates.length - 1
                      ? lastWorker ?? ''
                      : '',
            ),
        ]);
      }

      appendSection(
        title: 'เวรใหญ่ อายุรกรรม ประจำเดือน 1 พฤศจิกายน พ.ศ. 2569 - 30 เมษายน พ.ศ. 2570',
        firstWorker: 'Anan Test',
        lastWorker: 'Mali Dee',
      );
      sheet.appendRow([TextCellValue('')]);
      appendSection(
        title: 'เวรใหญ่ กุมารเวช ประจำเดือน 1 พฤศจิกายน พ.ศ. 2569 - 30 เมษายน พ.ศ. 2570',
        firstWorker: 'Kanya Jai',
        lastWorker: null,
      );
      final file = ImportFile(
        name: 'two-departments-six-months-e2e.xlsx',
        bytes: Uint8List.fromList(workbook.encode()!),
      );
      final reader = ExcelReaderService();
      final workbookInfo = reader.openWorkbook(file);
      final report = workflow.scanWorkbook(
        workbook: workbookInfo,
        readWorksheet: reader.readWorksheetForImport,
      );

      expect(report.sourceSheetCount, 1);
      expect(report.sections, hasLength(2));
      expect(report.sections.map((section) => section.dateColumns.length), [
        181,
        181,
      ]);
      expect(report.sections.map((section) => section.startDate), [
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 1),
      ]);
      expect(report.sections.map((section) => section.endDate), [
        DateTime(2027, 4, 30),
        DateTime(2027, 4, 30),
      ]);
      expect(report.assignments, hasLength(3));
      expect(report.sourceFingerprint, startsWith('sha256:'));

      const employees = [
        Employee(
          id: 'employee-anan',
          employeeCode: 'E001',
          firstName: 'Anan',
          lastName: 'Test',
          nickname: '',
          department: Department(id: 'gen', code: 'GEN', name: 'General'),
          position: 'Staff',
        ),
        Employee(
          id: 'employee-mali',
          employeeCode: 'E002',
          firstName: 'Mali',
          lastName: 'Dee',
          nickname: '',
          department: Department(
            id: 'medicine',
            code: 'MED',
            name: 'Medicine',
          ),
          position: 'Staff',
        ),
        Employee(
          id: 'employee-kanya',
          employeeCode: 'E003',
          firstName: 'Kanya',
          lastName: 'Jai',
          nickname: '',
          department: Department(
            id: 'pediatrics',
            code: 'PED',
            name: 'Pediatrics',
          ),
          position: 'Staff',
        ),
      ];
      const shift = ShiftTemplate(
        id: 'day-shift',
        code: 'D',
        name: 'เวรเช้า',
        shortName: 'เช้า',
        startTime: Duration(hours: 8),
        endTime: Duration(hours: 16),
        color: 0xFF1565C0,
        workingHours: 8,
      );

      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: scheduleId,
        targetScheduleName: 'November roster',
        employees: employees,
        shiftTemplates: const [shift],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      expect(context.targetExisted, isFalse);
      expect(context.targetScheduleRevision, 'absent:$scheduleId');
      expect(context.session.assignments, hasLength(3));

      final employeeIdsByName = {
        'Anan Test': 'employee-anan',
        'Mali Dee': 'employee-mali',
        'Kanya Jai': 'employee-kanya',
      };
      final decisions = {
        for (final assignment in context.session.assignments)
          GridRosterCanonicalConverter.assignmentId(
            context.session.sourceFingerprint,
            assignment.source,
          ): GridRosterAssignmentDecision(
            include: true,
            employeeId: employeeIdsByName[assignment.source.workerName]!,
            reviewerId: 'e2e-reviewer',
            reviewedAtUtc: DateTime.utc(2026, 12, 5, 12),
          ),
      };
      final conversion = workflow.convert(
        context: context,
        employees: employees,
        shiftTemplates: const [shift],
        decisions: decisions,
        importRunId: 'e2e-grid-import-20261205',
        parserVersion: 'grid-parser/e2e',
        createdAtUtc: DateTime.utc(2026, 12, 5, 12),
      );
      expect(conversion, isA<Success<GridRosterCanonicalConversionResult>>());

      final commit = await workflow.commit(
        context: context,
        conversion:
            (conversion as Success<GridRosterCanonicalConversionResult>).value,
      );
      expect(commit, isA<Success<Schedule>>());
      expect(journalRecords.map((record) => record['lifecycle']), [
        'prepared',
        'committed',
      ]);
      final committedJournal = journalRecords.last;
      expect(committedJournal['import_run_id'], 'e2e-grid-import-20261205');
      final provenanceEnvelope =
          committedJournal['provenance'] as Map<String, dynamic>;
      final provenance =
          provenanceEnvelope['provenance'] as Map<String, dynamic>;
      final provenanceSections = provenance['sections'] as List<dynamic>;
      final provenanceAssignments =
          provenance['assignments'] as List<dynamic>;
      expect(provenance['lifecycle'], 'committed');
      expect(provenanceSections, hasLength(2));
      expect(
        provenanceSections.map((item) => (item as Map)['startDate']),
        ['2026-11-01', '2026-11-01'],
      );
      expect(
        provenanceSections.map((item) => (item as Map)['endDate']),
        ['2027-04-30', '2027-04-30'],
      );
      expect(provenanceAssignments, hasLength(3));
      expect(
        provenanceAssignments
            .map((item) => (item as Map)['canonicalEmployeeId'])
            .toSet(),
        {'employee-anan', 'employee-mali', 'employee-kanya'},
      );
      expect(
        provenanceAssignments.every(
          (item) =>
              (item as Map)['sourceCellReference'] is String &&
              (item)['sourceCellReference'].toString().isNotEmpty &&
              (item)['reviewDecision'] == 'include' &&
              (item)['reviewerId'] == 'e2e-reviewer',
        ),
        isTrue,
      );

      final reloaded = await scheduleRepository.findById(scheduleId);
      expect(reloaded, isA<Success<Schedule?>>());
      final persisted = (reloaded as Success<Schedule?>).value!;
      expect(persisted, isNotNull);
      final assignments = persisted.months
          .expand((month) => month.days)
          .expand((day) => day.assignments)
          .toList();
      expect(assignments, hasLength(3));
      expect(
        assignments.map((assignment) => assignment.employee.id).toSet(),
        {'employee-anan', 'employee-mali', 'employee-kanya'},
      );
      final persistedAssignmentDates = persisted.months
          .expand((month) => month.days)
          .where((day) => day.assignments.isNotEmpty)
          .map((day) => day.date)
          .toSet();
      expect(
        persistedAssignmentDates,
        {DateTime(2026, 11, 1), DateTime(2027, 4, 30)},
      );
      expect(
        persisted.months.map((month) => month.month).toSet(),
        {DateTime(2026, 11, 1), DateTime(2027, 4, 1)},
      );

      final recoveredIds = await workflow.discoverRecoveryScheduleIds();
      expect(recoveredIds, [scheduleId]);
      final recovery = await workflow.inspectRecovery(scheduleId);
      expect(recovery, isA<Success<GridRosterRecoveryAssessment>>());
      expect(
        (recovery as Success<GridRosterRecoveryAssessment>).value.disposition,
        GridRosterRecoveryDisposition.alreadyApplied,
      );

      final candidates = const CanonicalScheduleEventMapper().map(persisted);
      expect(candidates, hasLength(3));
      final preview = const WorkflowPreviewBuilder().buildCandidates(
        desired: candidates,
        existing: const [],
      );
      expect(preview.diff.toAdd, hasLength(3));
      expect(preview.diff.toUpdate, isEmpty);
      expect(preview.diff.toDelete, isEmpty);
      expect(preview.simulation.summary.canSynchronize, isTrue);

      expect(
        requests.any((request) =>
            request.method == 'PUT' &&
            request.url.path == '/api/v1/schedules/$scheduleId'),
        isTrue,
      );
      expect(
        requests.any((request) =>
            request.method == 'POST' &&
            request.url.path.endsWith('/import-journals')),
        isTrue,
      );
      expect(
        requests.every(
          (request) =>
              request.headers['authorization'] == 'Bearer e2e-google-token',
        ),
        isTrue,
      );
      httpClient.close();
    },
  );
}

http.Response _jsonResponse(
  Map<String, dynamic> payload,
  http.Request request, {
  int statusCode = 200,
}) {
  return http.Response(
    jsonEncode(payload),
    statusCode,
    headers: {
      'content-type': 'application/json',
      'x-request-id': request.headers['x-request-id']!,
    },
  );
}

class _MemoryJournalStore implements ScheduleKeyValueStore, ScheduleKeyEnumerator {
  final Map<String, String> values = {};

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

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/core/di/app_dependencies.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_writer.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_revision_source.dart';
import 'package:phakphum_calendar/features/calendar_engine/infrastructure/google_calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_operation.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_repository.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_entry.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/sheet_cell.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/spreadsheet_snapshot.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';

class _MemoryStore implements ScheduleKeyValueStore {
  final values = <String, String>{};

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
    implements ScheduleRepository, ScheduleRevisionSource, ConditionalScheduleWriter {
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
  Future<Result<Schedule?>> findById(String id) async =>
      Success(_value?.id == id ? _value : null);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(
    String scheduleId,
    DateTime month,
  ) async => Success(_value?.id == scheduleId ? _value?.month(month) : null);

  @override
  Future<Result<Schedule>> save(Schedule schedule) async {
    _value = schedule;
    _generation++;
    return Success(schedule);
  }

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
  Future<Result<void>> delete(String id) async {
    if (_value?.id == id) {
      _value = null;
      _generation++;
    }
    return const Success(null);
  }
}

class _MemorySyncHistoryRepository implements SyncHistoryRepository {
  final saved = <SyncHistoryEntry>[];

  @override
  Future<void> save(SyncHistoryEntry entry) async {
    final index = saved.indexWhere((item) => item.id == entry.id);
    if (index < 0) {
      saved.add(entry);
    } else {
      saved[index] = entry;
    }
  }

  @override
  Future<SyncHistoryEntry?> findById(String id) async {
    for (final entry in saved.reversed) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  @override
  Future<List<SyncHistoryEntry>> list({int limit = 100}) async =>
      saved.reversed.take(limit).toList(growable: false);
}

class _MemoryFailedSyncRepository implements FailedSyncRepository {
  final values = <String, List<FailedSyncOperation>>{};

  @override
  Future<void> clearHistory(String historyId) async {
    values.remove(historyId);
  }

  @override
  Future<List<FailedSyncOperation>> listForHistory(String historyId) async =>
      List.unmodifiable(values[historyId] ?? const []);

  @override
  Future<void> replaceForHistory(
    String historyId,
    List<FailedSyncOperation> operations,
  ) async {
    if (operations.isEmpty) {
      values.remove(historyId);
    } else {
      values[historyId] = List.of(operations);
    }
  }
}

class _FakeGoogleCalendarApi {
  final events = <String, Map<String, Object?>>{};
  int insertCount = 0;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (request.method == 'GET' && path.endsWith('/events')) {
      return _jsonResponse({'items': events.values.toList(growable: false)});
    }
    if (request.method == 'POST' && path.endsWith('/events')) {
      insertCount++;
      final body = Map<String, Object?>.from(
        jsonDecode(request.body) as Map,
      );
      final id = body['id'] as String?;
      if (id == null || id.isEmpty) {
        return _jsonResponse({'error': 'missing deterministic event id'}, 400);
      }
      if (events.containsKey(id)) {
        return _jsonResponse({'error': 'duplicate event id'}, 409);
      }
      final created = <String, Object?>{
        ...body,
        'id': id,
        'etag': '"provider-etag-$insertCount"',
      };
      events[id] = created;
      return _jsonResponse(created);
    }
    final eventPrefix = RegExp(r'/events/([^/]+)$').firstMatch(path);
    if (request.method == 'GET' && eventPrefix != null) {
      final id = Uri.decodeComponent(eventPrefix.group(1)!);
      final event = events[id];
      return event == null
          ? _jsonResponse({'error': 'not found'}, 404)
          : _jsonResponse(event);
    }
    return _jsonResponse(
      {'error': 'unsupported fake Calendar request ${request.method} $path'},
      404,
    );
  }

  http.Response _jsonResponse(
    Object body, [
    int statusCode = 200,
  ]) => http.Response(
    jsonEncode(body),
    statusCode,
    headers: {'content-type': 'application/json'},
  );
}

const _employee = Employee(
  id: 'employee-somchai',
  employeeCode: '001',
  firstName: 'Somchai',
  lastName: 'Example',
  nickname: 'Somchai',
  department: Department(id: 'er', code: 'ER', name: 'Emergency'),
  position: 'Nurse',
);

const _dayShift = ShiftTemplate(
  id: 'gen-day',
  code: 'GEN',
  name: 'เวรทั่วไป',
  shortName: 'GEN',
  startTime: Duration(hours: 8),
  endTime: Duration(hours: 16),
  color: 0xFF1565C0,
  workingHours: 8,
);

void main() {
  test(
    'Google Sheets import reaches confirmed Calendar provider writes and stable read-back',
    () async {
      final store = _MemoryStore();
      final repository = _MemoryScheduleRepository();
      final journal = GridRosterBundleJournal(store: store);
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: repository,
        journal: journal,
      );
      final report = workflow.scanGoogleSheets(
        snapshot: _googleSheetsSnapshot(),
      );
      expect(report.sourceSheetCount, 2);
      expect(report.assignments, hasLength(2));
      expect(report.assignments.map((item) => item.sourceCell), ['B3', 'B3']);

      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'google-sheets-sync-e2e',
        targetScheduleName: 'Google Sheets E2E',
        employees: const [_employee],
        shiftTemplates: const [_dayShift],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      expect(context.session.requiresHumanReview, isTrue);
      expect(context.session.canCommit, isFalse);

      final decisions = <String, GridRosterAssignmentDecision>{
        for (final assignment in context.session.assignments)
          GridRosterCanonicalConverter.assignmentId(
            context.session.sourceFingerprint,
            assignment.source,
          ): GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            reviewerId: 'e2e-reviewer',
            reviewedAtUtc: DateTime.utc(2026, 12, 7, 8),
          ),
      };
      final conversion = workflow.convert(
        context: context,
        employees: const [_employee],
        shiftTemplates: const [_dayShift],
        decisions: decisions,
        importRunId: 'google-sheets-calendar-sync-run',
        parserVersion: 'google-sheets-grid/1',
        createdAtUtc: DateTime.utc(2026, 12, 7, 8),
      );
      expect(
        conversion,
        isA<Success<GridRosterCanonicalConversionResult>>(),
      );
      final converted =
          (conversion as Success<GridRosterCanonicalConversionResult>).value;
      final committed = await workflow.commit(
        context: context,
        conversion: converted,
      );
      expect(committed, isA<Success<Schedule>>());
      final schedule = repository.value!;
      expect(
        schedule.months.expand((month) => month.days)
            .expand((day) => day.assignments),
        hasLength(2),
      );

      final recovered = await journal.recover(schedule.id);
      expect(recovered, isNotNull);
      expect(recovered!.provenance.lifecycle, GridRosterImportLifecycle.committed);
      expect(recovered.provenance.assignments, hasLength(2));

      final provider = _FakeGoogleCalendarApi();
      final gateway = GoogleCalendarSyncGateway(MockClient(provider.handle));
      final history = _MemorySyncHistoryRepository();
      final dependencies = AppDependencies(
        scheduleRules: const [],
        syncHistoryRepository: history,
        failedSyncRepository: _MemoryFailedSyncRepository(),
      );
      final controller =
          dependencies.createShiftCalendarWorkflowController(gateway);
      addTearDown(controller.dispose);

      await controller.prepareSchedule(schedule);
      expect(controller.requiresConfirmation, isTrue);
      expect(controller.schedulePreparation!.plan.inserts, hasLength(2));
      expect(provider.insertCount, 0, reason: 'Preparation must not write to Calendar.');

      // Calling synchronize is the explicit confirmation boundary.
      await controller.synchronize();

      final result = controller.lastResult!;
      expect(result.hasFailures, isFalse);
      expect(result.historyEntry.inserted, 2);
      expect(result.operations, hasLength(2));
      expect(result.operations.every((operation) => operation.success), isTrue);
      expect(
        result.operations.map((operation) => operation.providerEventId)
            .whereType<String>()
            .toSet(),
        hasLength(2),
      );
      expect(provider.events, hasLength(2));
      expect(provider.events.keys.toSet(), hasLength(2));
      expect(
        provider.events.values.every(
          (event) => event['extendedProperties'] != null && event['etag'] != null,
        ),
        isTrue,
      );

      // A fresh provider read must recognize the exact same sync IDs and plan
      // no duplicate inserts on the next synchronization preparation.
      await controller.prepareSchedule(schedule);
      expect(controller.schedulePreparation!.plan.operationCount, 0);
      expect(provider.insertCount, 2);
      expect(history.saved.last.status, SyncHistoryStatus.success);
    },
  );
  test(
    'Image OCR import reaches confirmed Calendar provider writes and stable read-back',
    () async {
      final store = _MemoryStore();
      final repository = _MemoryScheduleRepository();
      final journal = GridRosterBundleJournal(store: store);
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: repository,
        journal: journal,
      );
      final report = workflow.scanRecognizedImage(
        recognizedText: '''
Employee | 01/11/2569 | 02/11/2569
Somchai Example | GEN | GEN
''',
        sourceFingerprint: 'sha256:image-ocr-calendar-e2e',
        sourceFileName: 'November roster crop.png',
      );
      expect(report.assignments, hasLength(2));
      expect(
        report.assignments.every(
          (assignment) =>
              assignment.sourceLocation?.kind ==
              RosterSourceLocationKind.ocrTextSequence,
        ),
        isTrue,
      );

      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'image-ocr-calendar-sync-e2e',
        targetScheduleName: 'Image OCR Calendar E2E',
        employees: const [_employee],
        shiftTemplates: const [_dayShift],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      expect(context.session.requiresHumanReview, isTrue);
      expect(context.session.canCommit, isFalse);

      final decisions = <String, GridRosterAssignmentDecision>{
        for (final assignment in context.session.assignments)
          GridRosterCanonicalConverter.assignmentId(
            context.session.sourceFingerprint,
            assignment.source,
          ): GridRosterAssignmentDecision(
            include: true,
            employeeId: _employee.id,
            reviewerId: 'e2e-reviewer',
            reviewedAtUtc: DateTime.utc(2026, 12, 7, 8),
          ),
      };
      final conversion = workflow.convert(
        context: context,
        employees: const [_employee],
        shiftTemplates: const [_dayShift],
        decisions: decisions,
        importRunId: 'image-ocr-calendar-sync-run',
        parserVersion: 'image-ocr-grid/1',
        createdAtUtc: DateTime.utc(2026, 12, 7, 8),
      );
      expect(conversion, isA<Success<GridRosterCanonicalConversionResult>>());
      final converted =
          (conversion as Success<GridRosterCanonicalConversionResult>).value;
      final committed = await workflow.commit(
        context: context,
        conversion: converted,
      );
      expect(committed, isA<Success<Schedule>>());
      final schedule = repository.value!;
      expect(
        schedule.months.expand((month) => month.days)
            .expand((day) => day.assignments),
        hasLength(2),
      );

      final recovered = await journal.recover(schedule.id);
      expect(recovered, isNotNull);
      expect(recovered!.provenance.lifecycle, GridRosterImportLifecycle.committed);
      expect(recovered.provenance.assignments, hasLength(2));

      final provider = _FakeGoogleCalendarApi();
      final gateway = GoogleCalendarSyncGateway(MockClient(provider.handle));
      final history = _MemorySyncHistoryRepository();
      final dependencies = AppDependencies(
        scheduleRules: const [],
        syncHistoryRepository: history,
        failedSyncRepository: _MemoryFailedSyncRepository(),
      );
      final controller =
          dependencies.createShiftCalendarWorkflowController(gateway);
      addTearDown(controller.dispose);

      await controller.prepareSchedule(schedule);
      expect(controller.requiresConfirmation, isTrue);
      expect(controller.schedulePreparation!.plan.inserts, hasLength(2));
      expect(provider.insertCount, 0, reason: 'Preparation must not write to Calendar.');

      await controller.synchronize();

      final result = controller.lastResult!;
      expect(result.hasFailures, isFalse);
      expect(result.historyEntry.inserted, 2);
      expect(result.operations, hasLength(2));
      expect(result.operations.every((operation) => operation.success), isTrue);
      expect(
        result.operations.map((operation) => operation.providerEventId)
            .whereType<String>()
            .toSet(),
        hasLength(2),
      );
      expect(provider.events, hasLength(2));
      expect(
        provider.events.values.every(
          (event) => event['extendedProperties'] != null && event['etag'] != null,
        ),
        isTrue,
      );

      await controller.prepareSchedule(schedule);
      expect(controller.schedulePreparation!.plan.operationCount, 0);
      expect(provider.insertCount, 2);
      expect(history.saved.last.status, SyncHistoryStatus.success);
    },
  );
}

SpreadsheetSnapshot _googleSheetsSnapshot() {
  return SpreadsheetSnapshot(
    spreadsheetId: 'google-sheet-sync-e2e',
    title: 'Google Sheets E2E',
    locale: 'th_TH',
    timeZone: 'Asia/Bangkok',
    sheets: [
      _googleSheetsSheet(id: 41, title: 'เวรหลัก', startDay: 1),
      _googleSheetsSheet(id: 73, title: 'คลินิก', startDay: 8),
    ],
  );
}

SpreadsheetSheetSnapshot _googleSheetsSheet({
  required int id,
  required String title,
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
            'GEN ประจำเดือน $startDay พฤศจิกายน พ.ศ. 2569 - $endDay พฤศจิกายน พ.ศ. 2569',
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
          a1: '${_columnName(day - startDay + 1)}2',
          formattedValue: '$day',
        ),
      SheetCell(
        sheetId: id,
        rowIndex: 2,
        columnIndex: 0,
        a1: 'A3',
        formattedValue: 'GEN',
      ),
      SheetCell(
        sheetId: id,
        rowIndex: 2,
        columnIndex: 1,
        a1: 'B3',
        formattedValue: 'Somchai Example',
      ),
    ],
  );
}

String _columnName(int zeroBasedColumn) {
  var value = zeroBasedColumn + 1;
  var result = '';
  while (value > 0) {
    final remainder = (value - 1) % 26;
    result = String.fromCharCode(65 + remainder) + result;
    value = (value - 1) ~/ 26;
  }
  return result;
}

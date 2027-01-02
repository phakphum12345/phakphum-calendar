import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel_ce/excel_ce.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_writer.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_revision_source.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/schedule/data/schedule_json_codec.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_workbook_scanner.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test(
    'scans all eight source-derived worksheets without losing blank headers or inventing dates',
    () async {
      final fixture = jsonDecode(
        utf8.decode(gzip.decode(base64.decode(_compressedFixtureChunks.join()))),
      ) as Map<String, dynamic>;
      final sourceSheets = fixture['sheets'] as List<dynamic>;
      expect(sourceSheets, hasLength(8));

      final excelWorkbook = Excel.createExcel();
      final strings = List<String>.from(fixture['strings'] as List<dynamic>);
      for (var sheetIndex = 0; sheetIndex < sourceSheets.length; sheetIndex++) {
        final sourceSheet = sourceSheets[sheetIndex] as Map<String, dynamic>;
        final sheetName = sourceSheet['sheet_name'] as String;
        if (sheetIndex == 0) excelWorkbook.rename('Sheet1', sheetName);
        final sheet = excelWorkbook[sheetName];
        for (final range in sourceSheet['merged_ranges'] as List<dynamic>) {
          final endpoints = (range as String).split(':');
          sheet.merge(
            CellIndex.indexByString(endpoints.first),
            CellIndex.indexByString(endpoints.last),
          );
        }
        for (final rowEntry in sourceSheet['rows'] as List<dynamic>) {
          final row = rowEntry as List<dynamic>;
          final rowIndex = row[0] as int;
          for (final cellEntry in row[1] as List<dynamic>) {
            final cell = cellEntry as List<dynamic>;
            final columnIndex = cell[0] as int;
            final type = cell[1] as String;
            final value = cell[2];
            sheet.cell(
              CellIndex.indexByColumnRow(
                columnIndex: columnIndex,
                rowIndex: rowIndex,
              ),
            ).value = switch (type) {
              's' => TextCellValue(strings[value as int]),
              'n' => IntCellValue(value as int),
              _ => throw StateError('Unsupported fixture cell type: $type'),
            };
          }
        }
      }

      final service = ExcelReaderService();
      final workbook = service.openWorkbook(
        ImportFile(
          name: 'full-source-derived-roster-structure-redacted.xlsx',
          bytes: Uint8List.fromList(excelWorkbook.encode()!),
        ),
      );
      final report = const GridRosterWorkbookScanner().scan(
        workbook: workbook,
        readWorksheet: service.readWorksheetForImport,
      );

      expect(workbook.worksheets, hasLength(8));
      expect(report.sourceSheetCount, 8);
      expect(report.sheetSummaries, hasLength(8));
      final emptySheet = workbook.worksheets.singleWhere(
        (sheet) => sheet.name == 'ชีต482',
      );
      expect(emptySheet.rowCount, 0);
      expect(emptySheet.columnCount, 0);

      // Verify source fidelity from each fixture cell's own declared type and
      // value. Do not bind this contract to a particular worksheet, coordinate,
      // weekday marker, date number, or roster layout.
      for (final sourceSheet in sourceSheets.cast<Map<String, dynamic>>()) {
        final sheetName = sourceSheet['sheet_name'] as String;
        final sourceWorksheet = workbook.worksheets.singleWhere(
          (sheet) => sheet.name == sheetName,
        );
        final importedRows = service.readWorksheetForImport(sourceWorksheet);
        final sourceRows = sourceSheet['rows'] as List<dynamic>;
        for (final rowEntry in sourceRows) {
          final row = rowEntry as List<dynamic>;
          final rowIndex = row[0] as int;
          for (final cellEntry in row[1] as List<dynamic>) {
            final cell = cellEntry as List<dynamic>;
            final columnIndex = cell[0] as int;
            final type = cell[1] as String;
            final rawValue = cell[2];
            final expectedValue = switch (type) {
              's' => strings[rawValue as int],
              'n' => rawValue as int,
              _ => throw StateError('Unsupported fixture cell type: $type'),
            };
            expect(
              importedRows[rowIndex].cells[columnIndex].value,
              expectedValue,
              reason:
                  'Source cell fidelity failed at '
                  '$sheetName!R${rowIndex + 1}C${columnIndex + 1}.',
            );
          }
        }
      }

      final xOpd = report.sections.firstWhere(
        (section) =>
            section.sourceSheetTitle == '16 พย 69-15 ธค 69' &&
            section.title.contains('X-OPD'),
      );
      expect(xOpd.startDate, DateTime(2026, 11, 1));
      expect(xOpd.endDate, DateTime(2026, 11, 30));
      expect(xOpd.dateColumns, hasLength(30));
      expect(xOpd.dateAnomalies, isEmpty);

      expect(report.assignments, isNotEmpty);
      expect(
        report.assignments.every(
          (assignment) =>
              assignment.sourceCell.isNotEmpty &&
              assignment.sourceLocation?.kind ==
                  RosterSourceLocationKind.originalGridCell,
        ),
        isTrue,
      );
      final sourceText = report.sections
          .expand((section) => section.sourceCells)
          .map((cell) => cell.text ?? '')
          .join(' ');
      expect(sourceText, contains('X-OPD'));
      expect(sourceText, contains('PORTABLE'));
      expect(sourceText, contains('US คลินิคพิเศษ ภปร. 4'));
      expect(
        report.sections.map((section) => section.sourceSheetTitle).toSet(),
        containsAll(
          workbook.worksheets
              .map((sheet) => sheet.name)
              .where((name) => name != 'ชีต482'),
        ),
      );
      final usClinic = report.sections.firstWhere(
        (section) =>
            section.sourceSheetTitle == '16 ธค 69 - 15 มค 70' &&
            section.title.contains('US คลินิคพิเศษ ภปร. 4'),
      );
      // The worksheet contains multiple independent sections. Its tab title
      // is December–January, but the US Clinic block has its own explicit
      // July–August period in B56 and must not inherit the tab period.
      expect(usClinic.startDate, DateTime(2026, 7, 16));
      expect(usClinic.endDate, DateTime(2026, 8, 15));

      final decemberJanuarySections = report.sections
          .where(
            (section) =>
                section.sourceSheetTitle == '16 ธค 69 - 15 มค 70' &&
                (section.title.contains('MRI') ||
                    section.title.contains('GEN') ||
                    section.title.contains('CT')),
          )
          .toList(growable: false);
      // The scanner emits five section records for these three named blocks;
      // validate every matching record rather than assuming one record per label.
      expect(decemberJanuarySections, hasLength(5));
      for (final section in decemberJanuarySections) {
        // The MRI block includes a separately dated first-half December
        // section (1–15 December); the remaining blocks use the worksheet's
        // 16 December–15 January period. Respect each explicit heading.
        final isFirstHalfDecember = section.title.contains('1ธันวาคม 2569') ||
            section.title.contains('1 ธันวาคม 2569');
        expect(
          section.startDate,
          isFirstHalfDecember
              ? DateTime(2026, 12, 1)
              : DateTime(2026, 12, 16),
          reason: section.title,
        );
        expect(
          section.endDate,
          isFirstHalfDecember
              ? DateTime(2026, 12, 15)
              : DateTime(2027, 1, 15),
          reason: section.title,
        );
      }

      expect(usClinic.hasBlockingDateAnomalies, isTrue);
      expect(
        usClinic.dateAnomalies.any((anomaly) => anomaly.code == 'missing_dates'),
        isTrue,
      );

      // The source has no day-23 header in column I. Keep the three staff
      // values in their original I-column coordinates and never shift them
      // into the next date column.
      final unmappedColumnIAnomalies = usClinic.dateAnomalies.where(
        (anomaly) =>
            anomaly.code == 'unmapped_assignment_column' &&
            anomaly.columnIndex == 8,
      );
      expect(
        unmappedColumnIAnomalies.map((anomaly) => anomaly.rowIndex).toSet(),
        containsAll({58, 59, 60}),
      );
      expect(
        usClinic.sourceCells
            .where((cell) => const {'I59', 'I60', 'I61'}.contains(cell.a1))
            .map((cell) => cell.a1)
            .toSet(),
        {'I59', 'I60', 'I61'},
      );
      expect(
        report.assignments.where(
          (assignment) =>
              assignment.sheetTitle == '16 ธค 69 - 15 มค 70' &&
              const {'I59', 'I60', 'I61'}.contains(assignment.sourceCell),
        ),
        isEmpty,
        reason: 'Assignments under a blank date header must not be shifted.',
      );

      // Exercise the same workflow used by the app: review snapshot, explicit
      // per-assignment decisions, canonical conversion, conditional save and
      // journal read-back. Only one independently valid X-OPD assignment is
      // included; the blocked US Clinic section remains excluded.
      final store = _MemoryStore();
      final journal = GridRosterBundleJournal(store: store);
      final repository = _MemoryScheduleRepository();
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: repository,
        journal: journal,
      );
      final reviewResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'full-source-workbook-e2e',
        targetScheduleName: 'Full source workbook E2E',
        employees: const [],
        shiftTemplates: const [],
      );
      expect(reviewResult, isA<Success<GridRosterImportReviewContext>>());
      final context =
          (reviewResult as Success<GridRosterImportReviewContext>).value;
      final blockedReview = context.session.assignments.firstWhere(
        (review) =>
            review.sectionBlocked &&
            review.source.sheetTitle == '16 ธค 69 - 15 มค 70' &&
            review.source.sectionTitle.contains('US คลินิคพิเศษ ภปร. 4'),
      );
      final validReview = context.session.assignments.firstWhere(
        (review) =>
            !review.sectionBlocked &&
            review.source.sheetTitle == '16 พย 69-15 ธค 69' &&
            review.source.sectionTitle.contains('X-OPD'),
      );
      final reviewedAtUtc = DateTime.utc(2026, 12, 17);
      final decisions = <String, GridRosterAssignmentDecision>{
        for (final review in context.session.assignments)
          GridRosterCanonicalConverter.assignmentId(
            context.session.sourceFingerprint,
            review.source,
          ): GridRosterAssignmentDecision(
            include: false,
            reviewerId: 'source-workbook-reviewer',
            reviewedAtUtc: reviewedAtUtc,
          ),
      };
      final blockedId = GridRosterCanonicalConverter.assignmentId(
        context.session.sourceFingerprint,
        blockedReview.source,
      );
      decisions[blockedId] = GridRosterAssignmentDecision(
        include: true,
        employeeId: 'source-workbook-employee',
        reviewerId: 'source-workbook-reviewer',
        reviewedAtUtc: reviewedAtUtc,
        startTime: const Duration(hours: 7),
        endTime: const Duration(hours: 8),
      );
      expect(
        () => workflow.canonicalConverter.convert(
          session: context.session,
          targetSchedule: context.targetSchedule,
          employees: const [],
          shiftTemplates: const [],
          decisions: decisions,
          importRunId: 'full-source-blocked-run',
          parserVersion: 'full-source-workbook/1',
          createdAtUtc: reviewedAtUtc,
        ),
        throwsA(isA<GridRosterCanonicalConversionException>()),
      );

      decisions[blockedId] = GridRosterAssignmentDecision(
        include: false,
        reviewerId: 'source-workbook-reviewer',
        reviewedAtUtc: reviewedAtUtc,
      );
      final validId = GridRosterCanonicalConverter.assignmentId(
        context.session.sourceFingerprint,
        validReview.source,
      );
      final employee = Employee(
        id: 'source-workbook-employee',
        employeeCode: 'SOURCE-001',
        firstName: validReview.source.workerName,
        lastName: '',
        nickname: validReview.source.workerName,
        department: const Department(
          id: 'source-department',
          code: 'SOURCE',
          name: 'Source fixture',
        ),
        position: 'Staff',
      );
      decisions[validId] = GridRosterAssignmentDecision(
        include: true,
        employeeId: employee.id,
        reviewerId: 'source-workbook-reviewer',
        reviewedAtUtc: reviewedAtUtc,
        startTime: const Duration(hours: 7),
        endTime: const Duration(hours: 8),
      );
      final conversionResult = workflow.convert(
        context: context,
        employees: [employee],
        shiftTemplates: const [],
        decisions: decisions,
        importRunId: 'full-source-workbook-accepted-run',
        parserVersion: 'full-source-workbook/1',
        createdAtUtc: reviewedAtUtc,
      );
      expect(
        conversionResult,
        isA<Success<GridRosterCanonicalConversionResult>>(),
      );
      final conversion =
          (conversionResult as Success<GridRosterCanonicalConversionResult>)
              .value;
      expect(conversion.includedAssignmentCount, 1);
      final committed = await workflow.commit(
        context: context,
        conversion: conversion,
      );
      expect(committed, isA<Success<Schedule>>());
      final recovered = await journal.recover('full-source-workbook-e2e');
      expect(recovered, isNotNull);
      expect(
        recovered!.provenance.lifecycle,
        GridRosterImportLifecycle.committed,
      );
      expect(
        recovered.provenance.assignments,
        hasLength(context.session.assignments.length),
        reason: 'The committed journal retains evidence for every reviewed source assignment.',
      );
      final includedProvenance = recovered.provenance.assignments
          .where(
            (assignment) =>
                assignment.reviewDecision == GridRosterReviewDecision.include,
          )
          .toList(growable: false);
      expect(includedProvenance, hasLength(1));
      expect(
        includedProvenance.single.sourceCellReference,
        validReview.source.sourceCell,
      );
      final canonicalAssignmentCount = recovered.schedule.months
          .expand((month) => month.days)
          .fold<int>(
            0,
            (count, day) => count + day.assignments.length,
          );
      expect(canonicalAssignmentCount, 1);
      expect(
        const ScheduleJsonCodec().encode(recovered.schedule),
        const ScheduleJsonCodec().encode(repository.value!),
      );
    },
  );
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

const List<String> _compressedFixtureChunks = [
  'H4sIAAAAAAAC/+2dXYssx3nHv8qwVxacPUzXe+3dSJaCIY6EJAcTsQjjHJRAtAJJJhdGkAMHIuvCN4mSyAYRHUXYUTB2FClpfZv5',
  'KOmu7ql/TU3XTM90d/XM7nOzp05PT73866nnqa7q+s0vrz748P2/vXvng6ubt67W5W/X5Zfr8k/r8uN1+T/r7/9hXf7zuvy/dfmH',
  'dfnZolCLdfn5uvyPdfl7d8e36/LpuvxmXT6vP64+e1x98njBpLKL60Uhq0v/ti7/u/pwXf7O3fhsXX6xfePVo6vXXn39zdWLf/5y',
  'lXRFVrd+WafLj93fP7i/nzd/q9Jd4vfu79fNDVXWLvG7TWH/ui6/W39ff/21YuHy/GT9/a+a2954c/XKK2//tP6MxZ+9xneuiJ0r',
  'VY7lb6rcm5a3+URXeHxB7NxSZ1OJ+7+Vhps8gv/y7f+Krf/+6LUfNn/jurlL2+W89Oaiub1JxN/YXN350suvb/7t+Ep9cfsb7vbd',
  'e7tu3GqK73BnSl+52/7R9+Tm/u6PqoqkPkK2QX0WRS3jJ/VN9f8/W2zuqjNY6MfL5bWp/uzJIcogvG3x49d/1GT4K2em37hh9NQN',
  'ko8PDKz+o+oHi2Lv3e3Q48vDd71Q1b6ucyGiJrmGlP++Lr+vBmv1VdZee7Xu4sVPr1/dWNEFNdTVum7H6sfOU1R+6J8eF1Xyz17+',
  'i+rvT95YuGtfuQw+c3+fuYy/dU2o8v7PRpO6eY8XtRnM4ip/8viNx63lb9nnKV0xSwOqmu8OouriS3/5xmZEw/IWzHXW4Yp2lNxV',
  '/qaiX7i2fNlZS73cuN/II9bGvzXaTxa+o7bX+yvVDIhES/c3rW6RGwKo+2LMmu9Wc28lebGvES80I3LcwXim/TG6z2nGzLr8l3VZ',
  'ugzbwXq9qUL199cHmtN1Y9icr10JVaj9r46eG8UrzT04BoTxUQZI0pNON0D61nsxsOJ9PPmnzni/StWiLaZnYAofCpqp5Hgztrii',
  'XWrtNCZ0gt0fvrAz9RyjcovBtQs6sRE0ftA62ir5YoRmnKxxT+/7sWto4zS+q/7/x1OqfX3UtFft6ZoDxj+qK+6qxr6WjNkQ347F',
  'YtHTcTzdmOTzA7PU/UZVlzmekzhcqWYodt3nn3A6Pw4f4aq/HQ+m8Ty6eX4b7lt6telAk/Y1eaoQN0pfHKr4BJO6jvKu+7hGtb8t',
  '3WNh3LlcV/HXi+kr38dfdM1kO/3FQbsZz10crtMPGhtNTsPbuLd3mj68Xzuy7xpJg2o5hQvooe/wik/gAjrKu+7p0NT+5iQtfFxH',
  'MGcDek4eDjwf73n+ncgZ9Hpm3/vEzot9T/RjrQnlqOdE84HD9V6cXvGxxs7Mizp9hk93FZPhdH+txxtBvarVdHLi1nDet++WqWw0',
  'bwvOckVyf7uSJjVu/Jq7GbePrj74mydPPqx36X/ZJN+++9m7T65urjYbNc8Xyl5v1uCeLdw4ev+9v3/75+/94u7DqxtlHl39/L2/',
  '+8W7d5srnD+6evfJ++88+eu33//Z3TtP3BsAK2FuVqL+7kqKm5WUVepFvrxZvcKX7qK9WanCXeT1RV4nZVElpbvK6lvZ0iVVnVTu',
  'Xlnf6/JSrEqq+nl0JaqkaDKob5Xu1vpj9ymvKsKtu1SXxNyNdUGunELXKe2yqYoU7qKoavyKEPXF6kZWq1YpULfrreWjt94qKhGv',
  'Hi1vb28fVenN/wv3f/aovqf+P3Of1inurtcpUaW4S8kqJVxKVSnpUrpKKZcyVUq7lK1SxudifS7F0mdTFD6fgvmMCu5zKoTPqpA+',
  'r0IhM43MDDKzPjO29JmxwmfGGJrHfWZM+MyY9Jkxhcw0MjPIzPrM+LLN7NbJtRG0WDaK3lVJ1UhaJ3WjaZ00jah10jaqVkm2bGSt',
  'k0Wja51kjbB1slW2Tm6krdMbbev0Rtw6vVG3Tm/krdMbfas0X7YC11VpBb5rTaIplLcC37WiNWXKVuC7VrSmRN0KfNeK1pRnW4Hv',
  'WmVYW1zRSlynWatxneatyHVatCrXaelkFpC58Gbovq+RbG2qSQukW/No0kWQZkFaBukgz9YEqvSt6zJfDT5jNRSqIWashkY15IzV',
  'MKiG8k6tuQ/JoBZBJYL8u2tvkLRBO4K6F0F5BTvc7iIoswgKLULNgmILe6RmQblMJLRUh3T1Dq8RbxnqbaG3Jr2n17tYQnBDgmcQ',
  'vIDglgTPIHgwLV2S4BkEx7TVTTpJ8KkFxwSWMRI8g+CYqrsHKBJ8asFVx9ICax6SCzwpsDmfFAo8KjB6VMhhFLbLKHSzFIVprVun',
  'mMsoGGZ7jGZ7GYyCdS5CNuuVDBMTPudCD0O85hSvcxiF7DIK3nyG0MLnXO9iCGNcklFkMArEa07xOofgXfGaN/GaI17zActQA2Qf',
  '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',
  '9qPbj/4frcDxp+H4AQA=',
];

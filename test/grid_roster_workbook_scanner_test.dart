import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel_ce/excel_ce.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/excel_cell.dart';
import 'package:phakphum_calendar/features/excel_import/domain/excel_row.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/excel_import/domain/workbook_info.dart';
import 'package:phakphum_calendar/features/excel_import/domain/worksheet_info.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_workbook_scanner.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/a1_notation.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/normalized_cell.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';
import 'package:phakphum_calendar/services/local_roster_file_service.dart';
import 'package:phakphum_calendar/models/shift.dart' show SheetSnapshot;
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  const scanner = GridRosterWorkbookScanner();


  test('reports hidden and unknown worksheet metadata without dropping sheets', () {
    final workbook = WorkbookInfo(
      file: ImportFile(
        name: 'visibility.xlsx',
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
      worksheets: const [
        WorksheetInfo(
          name: 'HiddenRoster',
          rowCount: 2,
          columnCount: 2,
          visibility: WorksheetVisibility.veryHidden,
          hiddenRowIndexes: [1],
          hiddenColumnIndexes: [0],
        ),
        WorksheetInfo(
          name: 'UnknownMetadata',
          rowCount: 0,
          columnCount: 0,
          visibility: WorksheetVisibility.unknown,
        ),
      ],
    );

    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: (_) => const [],
    );

    expect(report.sourceSheetCount, 2);
    expect(report.sheetSummaries, hasLength(2));
    expect(
      report.sheetSummaries.first.visibility,
      WorksheetVisibility.veryHidden,
    );
    expect(report.sheetSummaries.first.hidden, isTrue);
    expect(report.sheetSummaries.first.hiddenRowIndexes, [1]);
    expect(report.sheetSummaries.first.hiddenColumnIndexes, [0]);
    expect(report.sheetSummaries.last.visibility, WorksheetVisibility.unknown);
    expect(report.warnings, contains(contains('ถูกซ่อน')));
    expect(report.warnings, contains(contains('ไม่สามารถยืนยันสถานะการซ่อน')));
    expect(report.warnings, contains(contains('แถวซ่อนอยู่')));
    expect(report.warnings, contains(contains('คอลัมน์ซ่อนอยู่')));
  });

  test('scans worksheets independently and preserves per-sheet evidence', () {
    final workbook = WorkbookInfo(
      file: ImportFile(
        name: 'roster.xlsx',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
      ),
      worksheets: const [
        WorksheetInfo(
          name: 'GEN',
          rowCount: 3,
          columnCount: 8,
          mergedRanges: [
            WorksheetMergedRangeInfo(
              rangeA1: 'A1:B1',
              startRowIndex: 0,
              startColumnIndex: 0,
              endRowIndex: 0,
              endColumnIndex: 1,
            ),
          ],
        ),
        WorksheetInfo(
          name: 'Broken',
          rowCount: 3,
          columnCount: 8,
          mergedRanges: [
            WorksheetMergedRangeInfo(
              rangeA1: 'C2:D3',
              startRowIndex: 1,
              startColumnIndex: 2,
              endRowIndex: 2,
              endColumnIndex: 3,
            ),
          ],
        ),
      ],
    );

    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: (worksheet) {
        if (worksheet.name == 'Broken') {
          throw StateError('simulated sheet read error');
        }
        return _validRows();
      },
    );

    expect(report.sourceSheetCount, 2);
    expect(report.sourceFingerprint, startsWith('sha256:'));
    expect(report.sections, hasLength(1));
    expect(report.sections.single.sourceSheetId, 0);
    expect(report.sections.single.sourceSheetTitle, 'GEN');
    expect(report.regionCandidates, hasLength(1));
    expect(report.regionCandidates.single.sheetId, 0);
    expect(report.assignments, hasLength(7));
    expect(report.sheetSummaries, hasLength(2));
    expect(report.sheetSummaries.first.assignmentCount, 7);
    expect(
      report.sheetSummaries.first.mergedRanges.map((range) => range.rangeA1),
      ['A1:B1'],
    );
    expect(report.sheetSummaries.last.warningCount, 1);
    // Sheet metadata remains reviewable even when the row reader fails.
    expect(
      report.sheetSummaries.last.mergedRanges.map((range) => range.rangeA1),
      ['C2:D3'],
    );
    expect(report.warnings, hasLength(1));
    expect(report.assignments.first.spreadsheetId, isEmpty);
    expect(report.assignments.first.sourceUrl, isNull);
    expect(
      report.assignments.first.sourceLocation?.kind,
      RosterSourceLocationKind.originalGridCell,
    );
  });

  test('aggregates source regions from every successfully read XLSX worksheet', () {
    final workbook = WorkbookInfo(
      file: ImportFile(
        name: 'multi-sheet.xlsx',
        bytes: Uint8List.fromList([4, 3, 2, 1]),
      ),
      worksheets: const [
        WorksheetInfo(name: 'GEN', rowCount: 3, columnCount: 8),
        WorksheetInfo(name: 'Clinic', rowCount: 3, columnCount: 8),
      ],
    );

    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: (_) => _validRows(),
    );

    expect(report.sections, hasLength(2));
    expect(report.assignments, hasLength(14));
    expect(report.regionCandidates, hasLength(2));
    expect(report.regionCandidates.map((region) => region.sheetId).toSet(), {
      0,
      1,
    });
  });

  test('scans vertical date axes through the Grid XLSX import path', () {
    final workbook = WorkbookInfo(
      file: ImportFile(
        name: 'vertical.xlsx',
        bytes: Uint8List.fromList([9, 8, 7, 6]),
      ),
      worksheets: const [
        WorksheetInfo(name: 'Vertical', rowCount: 9, columnCount: 2),
      ],
    );

    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: (_) => [
        ExcelRow(
          index: 0,
          cells: const [
            ExcelCell(rowIndex: 0, columnIndex: 1, value: 'เวรเช้า'),
          ],
        ),
        ExcelRow(
          index: 1,
          cells: const [
            ExcelCell(
              rowIndex: 1,
              columnIndex: 0,
              value: 'ประจำเดือน พฤศจิกายน พ.ศ. 2569',
            ),
          ],
        ),
        for (var day = 1; day <= 7; day++)
          ExcelRow(
            index: day + 1,
            cells: [
              ExcelCell(
                rowIndex: day + 1,
                columnIndex: 0,
                value: day,
              ),
              ExcelCell(
                rowIndex: day + 1,
                columnIndex: 1,
                value: 'บุคลากร $day',
              ),
            ],
          ),
      ],
    );

    expect(report.sections, hasLength(1));
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(report.assignments, hasLength(7));
    expect(report.assignments.first.sourceCell, 'B3');
    expect(report.assignments.first.rowIndex, 2);
    expect(report.assignments.first.columnIndex, 1);
    expect(
      report.assignments.first.sourceLocation?.kind,
      RosterSourceLocationKind.originalGridCell,
    );
    expect(report.sections.single.sourceCells, isNotEmpty);
  });

  test('reads a real vertical XLSX workbook through ExcelReaderService and Grid scanner', () {
    final excelWorkbook = Excel.createExcel();
    excelWorkbook.rename('Sheet1', 'Vertical');
    final sheet = excelWorkbook['Vertical'];
    sheet.appendRow([TextCellValue(''), TextCellValue('เวรเช้า')]);
    sheet.appendRow([
      TextCellValue('ประจำเดือน พฤศจิกายน พ.ศ. 2569'),
    ]);
    for (var day = 1; day <= 7; day++) {
      sheet.appendRow([
        IntCellValue(day),
        TextCellValue('บุคลากร $day'),
      ]);
    }
    final service = ExcelReaderService();
    final workbook = service.openWorkbook(
      ImportFile(
        name: 'vertical.xlsx',
        bytes: Uint8List.fromList(excelWorkbook.encode()!),
      ),
    );

    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: service.readWorksheetForImport,
    );

    expect(report.sections, hasLength(1));
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(report.assignments, hasLength(7));
    expect(report.assignments.first.sourceCell, 'B3');
    expect(report.sourceFingerprint, startsWith('sha256:'));
  });


  test(
    'reads the source-shaped US Clinic blank date column through ExcelReaderService',
    () {
      final excelWorkbook = Excel.createExcel();
      final sheetNames = [
        '16 พย 69-15 ธค 69',
        '16 ธค 69 - 15 มค 70',
        'ชีต482',
        ' 16 ตค 69 -15 พย 69',
        ' 16 กย - 15 ตุลา 69',
        '16 สค - 15 กย 69',
        '16 กค69-15 สค.69',
        '16 มิย 69 - 15 กค. 69',
      ];
      excelWorkbook.rename('Sheet1', sheetNames.first);
      for (final name in sheetNames.skip(1)) {
        excelWorkbook[name];
      }
      for (final name in sheetNames.where(
        (name) => name != sheetNames[1] && name != 'ชีต482',
      )) {
        excelWorkbook[name]
            .cell(CellIndex.indexByString('A1'))
            .value = TextCellValue('metadata only');
      }

      final sheet = excelWorkbook[sheetNames[1]];
      sheet.cell(CellIndex.indexByString('B1')).value = TextCellValue(
        'ประจำเดือน 16 ธันวาคมคม พ.ศ. 2569 - 15 มกราคม พ.ศ. 2570',
      );
      const sectionTitle =
          'US คลินิคพิเศษ ภปร. 4 ประจำเดือน มิถุนายน-กรกฎาคม พ.ศ. 2569 '
          '( 16 กรกฎาคม 2569 - 15 สิงหาคม 2569 )';
      sheet.merge(
        CellIndex.indexByString('B56'),
        CellIndex.indexByString('AF56'),
        customValue: TextCellValue(sectionTitle),
      );

      const weekdays = ['พ', 'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ'];
      sheet.cell(CellIndex.indexByString('A57')).value =
          TextCellValue('เวร');
      for (var column = 1; column <= 31; column++) {
        sheet.cell(
          CellIndex.indexByColumnRow(
            columnIndex: column,
            rowIndex: 56,
          ),
        ).value = TextCellValue(weekdays[(column - 1) % weekdays.length]);
      }

      sheet.cell(CellIndex.indexByString('A58')).value =
          TextCellValue('วันที่');
      for (var day = 16; day <= 22; day++) {
        sheet.cell(
          CellIndex.indexByColumnRow(
            columnIndex: day - 15,
            rowIndex: 57,
          ),
        ).value = IntCellValue(day);
      }
      for (var day = 24; day <= 31; day++) {
        sheet.cell(
          CellIndex.indexByColumnRow(
            columnIndex: day - 15,
            rowIndex: 57,
          ),
        ).value = IntCellValue(day);
      }
      for (var day = 1; day <= 15; day++) {
        sheet.cell(
          CellIndex.indexByColumnRow(
            columnIndex: day + 16,
            rowIndex: 57,
          ),
        ).value = IntCellValue(day);
      }

      sheet.merge(
        CellIndex.indexByString('A59'),
        CellIndex.indexByString('A61'),
        customValue: TextCellValue('U.S.'),
      );
      for (var row = 59; row <= 61; row++) {
        sheet.cell(CellIndex.indexByString('H$row')).value =
            TextCellValue('STAFF_022_$row');
        sheet.cell(CellIndex.indexByString('I$row')).value =
            TextCellValue('STAFF_023_$row');
        sheet.cell(CellIndex.indexByString('J$row')).value =
            TextCellValue('STAFF_024_$row');
      }

      final service = ExcelReaderService();
      final workbook = service.openWorkbook(
        ImportFile(
          name: 'source-shaped-us-clinic.xlsx',
          bytes: Uint8List.fromList(excelWorkbook.encode()!),
        ),
      );
      final report = scanner.scan(
        workbook: workbook,
        readWorksheet: service.readWorksheetForImport,
      );
      final section = report.sections.singleWhere(
        (item) => item.title.contains('US คลินิคพิเศษ'),
      );

      expect(report.sourceSheetCount, 8);
      expect(report.sheetSummaries, hasLength(8));
      expect(
        report.sheetSummaries.singleWhere(
          (item) => item.title == 'ชีต482',
        ).assignmentCount,
        0,
      );
      expect(section.startDate, DateTime(2026, 7, 16));
      expect(section.endDate, DateTime(2026, 8, 15));
      expect(section.dateColumns, hasLength(30));
      expect(
        section.dateAnomalies.map((anomaly) => anomaly.code),
        contains('missing_dates'),
      );
      final headingMismatch = section.dateAnomalies.singleWhere(
        (anomaly) => anomaly.code == 'heading_month_mismatch',
      );
      expect(headingMismatch.rowIndex, 55);
      expect(headingMismatch.columnIndex, 1);
      expect(section.hasBlockingDateAnomalies, isTrue);
      expect(
        section.sourceCells
            .singleWhere((cell) => cell.a1 == 'I58')
            .rawValue,
        isNull,
      );
      for (final row in [59, 60, 61]) {
        expect(
          section.sourceCells
              .singleWhere((cell) => cell.a1 == 'I$row')
              .rawValue,
          isNotNull,
        );
      }
      expect(
        section.assignments.any(
          (assignment) =>
              ['I59', 'I60', 'I61'].contains(assignment.sourceCell),
        ),
        isFalse,
      );
      expect(
        section.assignments
            .where((assignment) => assignment.date == DateTime(2026, 7, 24))
            .map((assignment) => assignment.sourceCell)
            .toSet(),
        {'J59', 'J60', 'J61'},
      );
      expect(
        report.warnings.any(
          (warning) => warning.contains('ไม่ทับซ้อนกับช่วงวันที่ของชีต'),
        ),
        isTrue,
      );
    },
  );

  test(
    'blocks a conflicting descriptive month pair in a vertical XLSX roster',
    () {
      final excelWorkbook = Excel.createExcel();
      excelWorkbook.rename('Sheet1', 'Vertical Clinic');
      final sheet = excelWorkbook['Vertical Clinic'];
      const title =
          'US Clinic ประจำเดือน มิถุนายน-กรกฎาคม พ.ศ. 2569 '
          '(16 กรกฎาคม 2569 - 15 สิงหาคม 2569)';
      sheet.appendRow([
        TextCellValue('วันที่'),
        TextCellValue('US Clinic'),
      ]);
      sheet.appendRow([TextCellValue(title)]);
      final days = [
        ...List<int>.generate(7, (index) => index + 16),
        ...List<int>.generate(8, (index) => index + 24),
        ...List<int>.generate(15, (index) => index + 1),
      ];
      for (final day in days) {
        sheet.appendRow([
          IntCellValue(day),
          TextCellValue('STAFF_001'),
        ]);
      }

      final service = ExcelReaderService();
      final workbook = service.openWorkbook(
        ImportFile(
          name: 'vertical-month-heading-mismatch.xlsx',
          bytes: Uint8List.fromList(excelWorkbook.encode()!),
        ),
      );
      final report = scanner.scan(
        workbook: workbook,
        readWorksheet: service.readWorksheetForImport,
      );
      final section = report.sections.singleWhere(
        (item) => item.orientation == RosterGridOrientation.datesDownRows,
      );

      expect(section.startDate, DateTime(2026, 7, 16));
      expect(section.endDate, DateTime(2026, 8, 15));
      expect(section.dateColumns, hasLength(30));
      expect(section.assignments, hasLength(30));
      final mismatch = section.dateAnomalies.singleWhere(
        (anomaly) => anomaly.code == 'heading_month_mismatch',
      );
      expect(mismatch.rowIndex, 1);
      expect(mismatch.columnIndex, 0);
      expect(
        section.dateAnomalies.map((anomaly) => anomaly.code),
        contains('missing_dates'),
      );
    },
  );

  test('scans nested merged headers from an actual XLSX workbook', () {
    final excelWorkbook = Excel.createExcel();
    excelWorkbook.rename('Sheet1', 'Vertical');
    final sheet = excelWorkbook['Vertical'];
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue('หน่วยบริการ'),
      TextCellValue(''),
    ]);
    sheet.merge(
      CellIndex.indexByString('B1'),
      CellIndex.indexByString('C1'),
      customValue: TextCellValue('หน่วยบริการ'),
    );
    sheet.appendRow([
      TextCellValue(''),
      TextCellValue('เช้า'),
      TextCellValue('บ่าย'),
    ]);
    sheet.appendRow([
      TextCellValue('ประจำเดือน พฤศจิกายน พ.ศ. 2569'),
    ]);
    for (var day = 1; day <= 7; day++) {
      sheet.appendRow([
        IntCellValue(day),
        TextCellValue('บุคลากรเช้า $day'),
        TextCellValue('บุคลากรบ่าย $day'),
      ]);
    }

    final service = ExcelReaderService();
    final workbook = service.openWorkbook(
      ImportFile(
        name: 'nested-merged-vertical.xlsx',
        bytes: Uint8List.fromList(excelWorkbook.encode()!),
      ),
    );
    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: service.readWorksheetForImport,
    );

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(14));
    expect(
      report.assignments.map((item) => item.rowLabel).toSet(),
      {'หน่วยบริการ / เช้า', 'หน่วยบริการ / บ่าย'},
    );
    expect(report.assignments.first.sourceCell, 'B4');
    expect(report.assignments[1].sourceCell, 'C4');
    expect(report.sections.single.sourceCells.map((cell) => cell.a1),
        containsAll(['B1', 'C1', 'B2', 'C2']));
    expect(
      report.sections.single.sourceCells
          .singleWhere((cell) => cell.a1 == 'C1')
          .text,
      isEmpty,
      reason: 'The XLSX reader must retain the merged child cell as blank.',
    );
    expect(report.warnings, isNot(contains(contains('drawing anchors'))));
  });

  test('does not fabricate GEN afternoon when real XLSX has a blank shift label', () {
    final excelWorkbook = Excel.createExcel();
    excelWorkbook.rename('Sheet1', 'December 2569');
    final sheet = excelWorkbook['December 2569'];
    sheet.appendRow([
      TextCellValue('GEN ประจำเดือน ธันวาคม พ.ศ. 2569'),
    ]);
    sheet.appendRow([
      TextCellValue('วันที่'),
      for (var day = 1; day <= 31; day++) IntCellValue(day),
    ]);
    sheet.appendRow([
      TextCellValue('GEN'),
      TextCellValue('ผู้ปฏิบัติงาน A'),
      for (var day = 2; day <= 31; day++) TextCellValue(''),
    ]);
    sheet.appendRow([
      TextCellValue(''),
      for (var day = 1; day <= 31; day++)
        TextCellValue(day == 9 ? 'ผู้ปฏิบัติงาน B' : ''),
    ]);

    final service = ExcelReaderService();
    final workbook = service.openWorkbook(
      ImportFile(
        name: 'blank-shift-label.xlsx',
        bytes: Uint8List.fromList(excelWorkbook.encode()!),
      ),
    );
    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: service.readWorksheetForImport,
    );

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(1));
    expect(report.assignments.single.rowLabel, 'GEN');
    expect(report.assignments.single.workerName, 'ผู้ปฏิบัติงาน A');
    expect(report.assignments.single.date, DateTime(2026, 12, 1));
    expect(report.assignments.single.sourceCell, 'B3');
    expect(
      report.warnings.any((warning) => warning.contains('ไม่มีป้ายชื่อเวร')),
      isTrue,
    );
    expect(
      report.sections.single.sourceCells.any(
        (cell) => cell.a1 == 'J4' && cell.text == 'ผู้ปฏิบัติงาน B',
      ),
      isTrue,
      reason: 'The populated source cell must remain available for review.',
    );
  });

  test(
    'scans two six-month departments separated by a blank row in a real XLSX workbook',
    () {
      final dates = List<DateTime>.generate(
        181,
        (index) => DateTime(2026, 11, 1).add(Duration(days: index)),
      );
      final excelWorkbook = Excel.createExcel();
      excelWorkbook.rename('Sheet1', 'หลายแผนก');
      final sheet = excelWorkbook['หลายแผนก'];

      void appendSection({
        required String title,
        required String shiftLabel,
        required String? firstWorker,
        required String? lastWorker,
      }) {
        sheet.appendRow([TextCellValue(title)]);
        sheet.appendRow([
          TextCellValue('วันที่'),
          for (final date in dates) IntCellValue(date.day),
        ]);
        sheet.appendRow([
          TextCellValue(shiftLabel),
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
        shiftLabel: 'เวรเช้า',
        firstWorker: 'นาย ก',
        lastWorker: 'นาย ข',
      );
      sheet.appendRow([TextCellValue('')]);
      appendSection(
        title: 'คลินิกพิเศษ กุมารเวช ประจำเดือน 1 พฤศจิกายน พ.ศ. 2569 - 30 เมษายน พ.ศ. 2570',
        shiftLabel: 'คลินิก',
        firstWorker: 'นาง ค',
        lastWorker: null,
      );

      final service = ExcelReaderService();
      final workbook = service.openWorkbook(
        ImportFile(
          name: 'two-departments-six-months.xlsx',
          bytes: Uint8List.fromList(excelWorkbook.encode()!),
        ),
      );
      final report = scanner.scan(
        workbook: workbook,
        readWorksheet: service.readWorksheetForImport,
      );

      expect(report.sourceSheetCount, 1);
      expect(report.sections, hasLength(2));
      expect(report.sections[0].title, contains('อายุรกรรม'));
      expect(report.sections[1].title, contains('กุมารเวช'));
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
      expect(report.assignments.map((item) => item.workerName), [
        'นาย ก',
        'นาย ข',
        'นาง ค',
      ]);
      expect(report.assignments.map((item) => item.sheetTitle).toSet(), {
        'หลายแผนก',
      });
      expect(report.assignments[1].date, DateTime(2027, 4, 30));
      expect(
        report.sections.every((section) => section.sourceCells.isNotEmpty),
        isTrue,
      );
      expect(report.warnings, isNot(contains(contains('drawing anchors'))));
    },
  );

  test('aggregates source regions from every CSV snapshot sheet', () {
    final report = scanner.scanSnapshots(
      snapshots: [
        SheetSnapshot(
          title: 'GEN',
          sheetId: 10,
          rows: [
            ['GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
            ['วันที่', 1, 2, 3],
            ['เวรเช้า', 'นาย ก', 'นาย ข', 'นาย ค'],
          ],
        ),
        SheetSnapshot(
          title: 'Clinic',
          sheetId: 20,
          rows: [
            ['Clinic ประจำเดือน ธันวาคม พ.ศ. 2569'],
            ['วันที่', 1, 2, 3],
            ['คลินิก', 'นาง ง', 'นาง จ', 'นาง ฉ'],
          ],
        ),
      ],
      spreadsheetTitle: 'multi-sheet.csv',
      sourceFingerprint: 'sha256:multi-sheet-snapshot',
    );

    expect(report.regionCandidates, hasLength(2));
    expect(report.regionCandidates.map((region) => region.sheetId).toSet(), {
      10,
      20,
    });
  });

  test('scans CSV snapshots through the Grid parser with a byte fingerprint', () {
    const csv = '\uFEFFเวรประจำเดือน พฤศจิกายน พ.ศ. 2569\n'
        'วันที่,1,2,3,4,5,6,7\n'
        'เวรเช้า,ก,ก,ก,ก,ก,ก,ก\n';
    final document = const LocalRosterFileService().readBytes(
      name: 'roster.csv',
      bytes: utf8.encode(csv),
    );
    final fingerprint = document.sourceFingerprint;
    expect(fingerprint, startsWith('sha256:'));

    final report = scanner.scanSnapshots(
      snapshots: document.snapshots,
      spreadsheetTitle: 'roster.csv',
      sourceFingerprint: fingerprint!,
    );

    expect(report.sourceSheetCount, 1);
    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(7));
    expect(report.sourceFingerprint, fingerprint);
    expect(report.regionCandidates, hasLength(1));
    expect(report.sheetSummaries.single.title, 'ไฟล์ในเครื่อง');
    expect(report.assignments.first.sourceCell, 'SEQUENCE:R3C2');
    expect(
      report.assignments.first.sourceLocation?.kind,
      RosterSourceLocationKind.generatedSequence,
    );
    expect(
      report.sections.single.sourceLocationKind,
      RosterSourceLocationKind.generatedSequence,
    );
    final corrected = const MonthlyRosterSectionParser().correctDateColumns(
      section: report.sections.single,
      correctedDatesByColumn: {1: DateTime(2026, 11, 1)},
    );
    expect(corrected.assignments.first.sourceCell, 'SEQUENCE:R3C2');
    expect(
      corrected.assignments.first.sourceLocation?.kind,
      RosterSourceLocationKind.generatedSequence,
    );
  });


  test('preserves generated sequence provenance when correcting a vertical roster snapshot', () {
    final rows = <List<Object?>>[
      [null, 'เวรเช้า'],
      ['ประจำเดือน พฤศจิกายน พ.ศ. 2569', null],
      [1, 'ก'],
      [2, 'ข'],
      [3, 'ค'],
      [4, 'ง'],
      [5, 'จ'],
      [6, 'ฉ'],
      [7, 'ช'],
    ];
    final cells = <NormalizedCell>[
      for (var rowIndex = 0; rowIndex < rows.length; rowIndex++)
        for (var columnIndex = 0;
            columnIndex < rows[rowIndex].length;
            columnIndex++)
          NormalizedCell(
            sheetId: 0,
            sheetTitle: 'vertical snapshot',
            a1: A1Notation.fromZeroBased(
              rowIndex: rowIndex,
              columnIndex: columnIndex,
            ),
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: rows[rowIndex][columnIndex]?.toString(),
            rawValue: rows[rowIndex][columnIndex],
          ),
    ];
    final input = ShiftParserInput(
      spreadsheetId: '',
      spreadsheetTitle: 'vertical snapshot',
      sheetId: 0,
      sheetTitle: 'vertical snapshot',
      timeZone: null,
      cells: cells,
      sourceLocationKind: RosterSourceLocationKind.generatedSequence,
    );
    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(report.assignments, hasLength(7));
    expect(report.assignments.first.sourceCell, 'SEQUENCE:R3C2');
    expect(
      report.assignments.first.sourceLocation?.kind,
      RosterSourceLocationKind.generatedSequence,
    );

    final corrected = const MonthlyRosterSectionParser().correctDateRows(
      section: report.sections.single,
      correctedDatesByRow: {2: DateTime(2026, 11, 1)},
    );
    expect(corrected.assignments.first.sourceCell, 'SEQUENCE:R3C2');
    expect(
      corrected.assignments.first.sourceLocation?.kind,
      RosterSourceLocationKind.generatedSequence,
    );
  });

  test('source fingerprint is deterministic for the same workbook bytes', () {
    final file = ImportFile(
      name: 'roster.xlsx',
      bytes: Uint8List.fromList([10, 20, 30]),
    );
    const adapter = GridRosterExcelInputAdapter();

    expect(adapter.sourceFingerprint(file), adapter.sourceFingerprint(file));
    expect(adapter.sourceFingerprint(file), startsWith('sha256:'));
  });
  test(
    'scans a sanitized source-derived eight-sheet, multi-period roster structure',
    () {
      // This compressed fixture preserves the source workbook's sheet count,
      // date-range headers, merged-cell geometry and wide-table dimensions.
      // All staff assignments were regenerated and clinic/unit labels
      // generalized; the original workbook is not copied into the repository.
      final encodedFixture = '''
H4sIAAAAAAAC/+1dXYslR3L9K5d+WsH0UPmd2W93RpIZ2JWGkWQbi2FYdgd5wWrBSIsflgUPDFjrB7/4c21YkGShtcyCvZbtq39z
f4qr8utEVUVV3+6uvj291EtPTld2ZlZWnojMOBGRvzj59LMXPzv/6NOTsw9P9rt/3e++2u/+c7/7fL/77/33f7Xf/f1+93/73e/2
u19vhN3sd7/Z7/5tv/ttrPHdfvdyv/v9fvdl97h9dr99cn8jjQ2b040w7a/+eb/7r/bhfvdNrPhqv/uiX/Hk3snjd5+8v33ww7fa
YuyyrfpVV959Hn/+Lv78TfrZ9h4Lv40/v00V2qZj4ZvS2T/td/+z/77788diE9v8m/33v0rV3nt/+/bbz5pGoCy68mM5VVOTml35
sZqq6UjNrvxYT9QUDcqyyePc/Us75jSfeKo8Kas8TramJm+kbBznREXyQirkYfI1yQtpWYbZLon/bb88HhnyNtqUMY6qNYpU83ki
mWq2DGn8qBvto8dvpp8Tc6ub8ph9J0EmVHQjevj+JjWZClOtBlKDbViSyZIy1X7rSfl3asl4VOC/f/dVYzPjNsZ/FH8zmjatKLQi
aL+Of/LXFTPlb/lH7QCnHpX3kL0uyDg3f7J98uYzkZHwTWpk4+43zalvf6RW2L/Mf0gfb3705FFq6FdRGPw+CquXURR9foH4Olx2
/WAjZmtnAaeai2u90Y6+GzPepawQQ8pkSUqV/+KDdx69/0ySB5YsCtpQyH/w7hNSgaxF1fW0+dPTd8vavkNTF0fdvd/2R+SFmijt
W13yd/c7dPzRW++Q6eh+88F7m/j869jwr+PPV7HD7+KrtX3+++bhDx+98+jhs+3mltTeB/ffu5+x1Vv9V/k8t/IC7cixrNv/PPzj
91JhuHRFFA4HDJLpleu7DPKL+B5fsSN0TVEwrBIgYBIUiQRYjYlv04GnJ3+u/JGYtzudf4kEqImZmZ+KbgYihApoegJ6s1nyLcZD
nh2wEnMv9EZC9HIAfk2/y6IyKnbUNvCP+90uNpbBfVq6b3/+7QWvwlWkr/Jt7KFV/v/BfLFFpNitAkRTkRCW2nQsAphJiXwzgDl0
zJtrDvoQjfAPcUF/PTWK3M2Byo0eEtOGd7m95XCg3GyNXoYKRP7hG6PN8RKD21x7dOQjpgkdHrwvtSIfbBZ4hSvP72Uk8RVGenqp
3bOd+RIXrPVFpTE3jLk3WfJF6ntsNpsD5cTLsgK/vGBjO7+Ouj6XkwkXDyohj6tXD0rsY3q2bH9iG1633uk4eH3RcdA7XPAKc694
E9prkXm/aNAL79+Yvk4PkXp2/j34Nb/sto3r/nRz84M/RC5wm1ZWLly4ZpYTCxeP6QdpfU7uuLNKm92RX/+7Ms1zKLrWKJeG/gFz
e/1BLwx9pq/TA4WYnX+VyZW9rAC4zRc4cHNwwRF45oh7Q0LgoGP57KFciblD+xsLmXuOMc4b0P8Xj3lz9UEvhZtbttkcAh1+iJMq
dH7Uy6HnoGGljzxRle7z5qrcxPo87uhfO0Pj/DtNLqVlddZtv8bTeyef/vnz5591jhe/SMVn5z/++PnJ2Unha77c2HBazGivNhE/
Lz75y2c/+eTn55+dnFl37+Qnn/zFzz8+L79R8t7Jx89ffPT8p89e/Pj8o+fRqWOr/dk2stdbo8+2pmM1HqjmbPt25NG2JpxtrYi/
VN0vO/7xgRFt0cTfyq5q9FF4IG1XtLGu6erGtqxsi7Y7c251W9Spga6qiVW7x/GpagcS/Q0eyK6nyHQ+6DqK/QjXlVxspu0yejM8
0O2I347+Ctu2ouxmrZ2B7r0+bO59+KFoJ/HkXvP06dN7bbn8X8T/y3tdne7/Mj7tSir+vivptqRiybQlHUu2LZlYcm3JxpJvSy6W
QlvytZVQWxFNbUaI2o6QtSGhaktC16aEqW0Ji8YcGvNoLNTGZFMbk6I2JiVeT9XGpK6NSVMbkxaNOTTm0ViojakmN/Y0TleZUNGk
GT1vizZNaVd0aU67ok+T2hVDmtW2KJs0rV1RpHntijJNbFfMM9sVy9R25TK3XblMblcus9uVy/R25TK/bVk1eYK7oeQJPs9LInWq
8gSf50lLfZo8wed50lKPLk/weZ601F/IE3yeZ0bm7kSe4q4s8xx3ZZUnuSvrPMtd2cRp1phmUZdh/ftP498/jXNa62nUM6SejfUs
6mFZC/LN2y/0NH6Nipem1ovfKddrP9TT+KlqPVWBJTVWi0zvEVDPop4j9XzCbYOKAUhtUFElQAtRKyoCabJOVVqoAtBXBhUtqehS
RSxp5VExkJWfZQs+iha1opaoKNLkCHwVjdnRZHbyVxaWEU86P8On0LZ+Cu3wKVT6tALfQmP8mozf5PEHpjeT5STm38jam1HoTadp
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
'''.replaceAll(RegExp(r'\s'), '');

      final fixture = jsonDecode(
        utf8.decode(gzip.decode(base64Decode(encodedFixture))),
      ) as Map<String, dynamic>;
      final strings = (fixture['strings'] as List<dynamic>).cast<String>();
      final sheetFixtures = fixture['sheets'] as List<dynamic>;
      final excelWorkbook = Excel.createExcel();
      final sheetNames = sheetFixtures
          .map((item) => (item as Map<String, dynamic>)['sheet_name'] as String)
          .toList();
      excelWorkbook.rename('Sheet1', sheetNames.first);
      for (final name in sheetNames.skip(1)) {
        excelWorkbook[name];
      }

      for (final item in sheetFixtures) {
        final sheetFixture = item as Map<String, dynamic>;
        final sheet = excelWorkbook[sheetFixture['sheet_name'] as String];
        for (final rowFixture in sheetFixture['rows'] as List<dynamic>) {
          final rowIndex = rowFixture[0] as int;
          for (final cellFixture in rowFixture[1] as List<dynamic>) {
            final columnIndex = cellFixture[0] as int;
            final type = cellFixture[1] as String;
            final value = cellFixture[2];
            sheet
                .cell(
                  CellIndex.indexByColumnRow(
                    columnIndex: columnIndex,
                    rowIndex: rowIndex,
                  ),
                )
                .value = type == 's'
                ? TextCellValue(strings[value as int])
                : IntCellValue(value as int);
          }
        }
        for (final range in sheetFixture['merged_ranges'] as List<dynamic>) {
          final coordinates = (range as String).split(':');
          final start = CellIndex.indexByString(coordinates.first);
          final end = CellIndex.indexByString(coordinates.last);
          sheet.merge(start, end, customValue: sheet.cell(start).value);
        }
      }

      final service = ExcelReaderService();
      final workbook = service.openWorkbook(
        ImportFile(
          name: 'source-derived-synthetic-eight-sheet.xlsx',
          bytes: Uint8List.fromList(excelWorkbook.encode()!),
        ),
      );
      final report = scanner.scan(
        workbook: workbook,
        readWorksheet: service.readWorksheetForImport,
      );

      expect(report.sourceSheetCount, 8);
      expect(workbook.worksheets, hasLength(8));
      expect(workbook.worksheets.any((sheet) => sheet.name == 'Period 3'), isTrue);
      expect(workbook.worksheets.any((sheet) => sheet.columnCount >= 56), isTrue);
      expect(report.sheetSummaries, hasLength(8));
      expect(
        report.sheetSummaries
            .map((summary) => summary.mergedRanges.length)
            .reduce((total, count) => total + count),
        greaterThan(100),
      );
      expect(report.sections, isNotEmpty);
      expect(report.assignments, isNotEmpty);
      expect(report.sourceFingerprint, startsWith('sha256:'));
      expect(
        report.assignments.every(
          (assignment) =>
              assignment.sourceLocation?.kind ==
              RosterSourceLocationKind.originalGridCell,
        ),
        isTrue,
      );
      expect(
        report.sections.map((section) => section.sourceSheetId).toSet().length,
        greaterThan(1),
      );
    },
  );

  test('scans redacted source-derived multi-sheet workbook and blocks contradictory US Clinic dates', () {
    final compressedFixture = [
      'H4sIAAAAAAAC/+2d348lx1XH/5XRPhFpvepTv3vfZkOMIhFi2QlCskaWZa9CBBlLawceokhEsoSTB15AQECKSEyUEBQJQoDxfzN/',
      'Creruvt8qvv0nU3Y3UA0L7O19/atrjp96vw+3/7Wgw8/+Oaz956+8ydfv37/weMHz56+/+57Hz19/5354/efPvv6nz19/8HDBx9+',
      '9Ozr11/78MHjtx/c3vzj7c2ntzf/dnvzye3Nf9x+9he3N39ze/Pftzc/v735/oWki9ubH9ze/PPtzU/rFb+8vfnO7c0vbm9+NH19',
      '+u7R6ZtHFy6m8eK1C4mnj/7+9ubfT1/e3vykXvjx7c0P+wtPK3jjy29+5fLJ73/hNKy3PF366TS++aT+/Xn9+4P293T3Ovhp/fuz',
      'dsFp6jr4yXKzv7u9+c/bz6afvyEXdc7v3X723XbZW1+5fP31d4ZBMHYYe4wDxhHjhHHGuEx3dEd3HHUsA8ZYiWAlgpXItJI3/MHM',
      'grUJ1iZYmxSMK9XDwWwOa3My0/DmH070bM8a32K1Dqt1YaaD/atY93LwJZbvsHxX5iXbvxqXZZ7Y9b9OXKlf+WFZy/4rmYmKr+ot',
      '9ldOG/3iG7/b/m7pVj/q1/X5r1y0y9vggNLe44rdBF94c/l3+/P5w/4X9fL9tcutwvzt9kfddtfjVw/2j+tlf7meq+V6+6vlRrEt',
      '8OgyvQXWeSET2b83XTT9//sXy1XTBBf50TC8Vk5/zsywmYCXXXzpzS+2Cb9bBcgvqoD7ThVfn9wh8p5f3v3OhZy9ehaKfrj7qs+d',
      'Vj+tWcJmSwuJcUZ8ni++vfmn25vPTuL1NCWOpS/z919+Ex9CEoXpfFz80WtfXrj0/xGR6qqxlek8f+nyS1UXnDTNXz+CZA0gSpk+',
      '/70v/MHp71ffuqjX/rje5Pv178f15r+s2zzd/18abScSPLqY2Ow3oiS/+uitR9gNpG2AlgrQBCHNJ7E7L7/O4/2NbPi08v2hPn34',
      '+T98a5EwyvEXrj70uxdq3Nm6/7LQH9a9fGquMkNPhryoEks9hVJXjA+mDV50EurXfjjGjl47v/B2EA+ocX77067r0dO1X7zIle+X',
      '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',
      'XFff/h+w4VaHKZsAAA=='
    ].join();
    final fixture = jsonDecode(
      utf8.decode(gzip.decode(base64.decode(compressedFixture))),
    ) as Map<String, dynamic>;
    final excelWorkbook = Excel.createExcel();
    final sourceSheets = fixture['sheets'] as List<dynamic>;

    for (var sheetIndex = 0; sheetIndex < sourceSheets.length; sheetIndex++) {
      final sourceSheet = sourceSheets[sheetIndex] as Map<String, dynamic>;
      final sheetName = sourceSheet['sheet_name'] as String;
      if (sheetIndex == 0) {
        excelWorkbook.rename('Sheet1', sheetName);
      }
      final sheet = excelWorkbook[sheetName];

      for (final range in sourceSheet['merged_ranges'] as List<dynamic>) {
        final endpoints = (range as String).split(':');
        sheet.merge(
          CellIndex.indexByString(endpoints.first),
          CellIndex.indexByString(endpoints.last),
        );
      }

      final strings = List<String>.from(fixture['strings'] as List<dynamic>);
      for (final rowEntry in sourceSheet['rows'] as List<dynamic>) {
        final row = rowEntry as List<dynamic>;
        final rowIndex = row[0] as int;
        for (final cellEntry in row[1] as List<dynamic>) {
          final cell = cellEntry as List<dynamic>;
          final columnIndex = cell[0] as int;
          final type = cell[1] as String;
          final value = cell[2];
          sheet
              .cell(
                CellIndex.indexByColumnRow(
                  columnIndex: columnIndex,
                  rowIndex: rowIndex,
                ),
              )
              .value = switch (type) {
            's' => TextCellValue(strings[value as int]),
            'n' => IntCellValue(value as int),
            _ => throw StateError('Unsupported source fixture cell type: $type'),
          };
        }
      }
    }

    final service = ExcelReaderService();
    final workbook = service.openWorkbook(
      ImportFile(
        name: 'redacted-source-derived-november-december-2569.xlsx',
        bytes: Uint8List.fromList(excelWorkbook.encode()!),
      ),
    );
    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: service.readWorksheetForImport,
    );

    expect(workbook.worksheets, hasLength(2));
    expect(sourceSheets[0]['row_count'], 68);
    expect(sourceSheets[1]['row_count'], 82);
    expect(
      workbook.worksheets.firstWhere(
        (sheet) => sheet.name == '16 พย 69-15 ธค 69',
      ).rowCount,
      67,
    );
    expect(
      workbook.worksheets.firstWhere(
        (sheet) => sheet.name == '16 ธค 69 - 15 มค 70',
      ).rowCount,
      81,
    );
    expect(report.sourceSheetCount, 2);
    expect(report.sections, isNotEmpty);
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
    expect(sourceText, contains('PORTABLE'));
    expect(sourceText, contains('X-OPD'));
    expect(sourceText, contains('US คลินิคพิเศษ ภปร. 4'));

    expect(
      report.sections.any(
        (section) =>
            section.startDate == DateTime(2026, 11, 16) &&
            section.endDate == DateTime(2026, 12, 15),
      ),
      isTrue,
    );
    expect(
      report.sections.any(
        (section) =>
            section.startDate == DateTime(2026, 11, 1) &&
            section.endDate == DateTime(2026, 11, 30),
      ),
      isTrue,
    );

    final portableSection = report.sections.firstWhere(
      (section) =>
          section.sourceSheetTitle == '16 พย 69-15 ธค 69' &&
          section.headerRowIndex == 3,
    );
    expect(portableSection.startDate, DateTime(2026, 11, 16));
    expect(portableSection.endDate, DateTime(2026, 12, 15));
    expect(portableSection.dateColumns, hasLength(30));
    expect(portableSection.dateAnomalies, isEmpty);
    expect(portableSection.assignments, isNotEmpty);

    final usClinic = report.sections.firstWhere(
      (section) =>
          section.sourceSheetTitle == '16 ธค 69 - 15 มค 70' &&
          section.title.contains('US คลินิคพิเศษ ภปร. 4'),
    );
    expect(usClinic.startDate, DateTime(2026, 7, 16));
    expect(usClinic.endDate, DateTime(2026, 8, 15));
    expect(usClinic.dateColumns, hasLength(30));
    expect(usClinic.hasBlockingDateAnomalies, isTrue);
    expect(report.hasBlockingDateAnomalies, isTrue);
    expect(
      usClinic.dateAnomalies.any((anomaly) => anomaly.code == 'missing_dates'),
      isTrue,
    );
    expect(
      usClinic.dateAnomalies.any(
        (anomaly) =>
            anomaly.code == 'unmapped_assignment_column' &&
            anomaly.rowIndex == 58 &&
            anomaly.columnIndex == 8,
      ),
      isTrue,
    );
    expect(
      usClinic.dateAnomalies.any(
        (anomaly) =>
            anomaly.code == 'heading_month_mismatch' &&
            anomaly.rowIndex == 55 &&
            anomaly.columnIndex == 1,
      ),
      isTrue,
    );
    expect(
      usClinic.sourceCells.any(
        (cell) => cell.a1 == 'I59' && (cell.text ?? '').startsWith('STAFF_'),
      ),
      isTrue,
    );
  });



}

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
            value: 'สมชาย ใจดี',
          ),
      ],
    ),
  ];
}

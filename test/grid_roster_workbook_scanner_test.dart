import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';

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
        WorksheetInfo(name: 'GEN', rowCount: 3, columnCount: 8),
        WorksheetInfo(name: 'Broken', rowCount: 3, columnCount: 8),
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
    expect(report.sheetSummaries.last.warningCount, 1);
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
  test('scans a redacted source-derived PORTABLE, X-OPD and US Clinic workbook through the XLSX adapter', () {
    final compressedFixture = [
      'H4sIAAAAAAAC/+1cbaslRxH+K4fzSeHuZar6/X67N2YlYMyym4iwHJawe4lBcxbubvSDCAoBk3xV0CgENYZEIaAx6tl/c36K029T',
      'zzlTsxslbBDul7u9Mz3dNU9XVz1V1XN+un708O2r+5f3fvjm9sH6bH11+eD1+48vH9xrlx9cXr3548sH65P1ox9cXj6+t339rcux',
      'G/nVfvfhfvenlU83yI3/+e1+9874n7Hj1cOf3Lv/8O3t4/WZjyfr+w9/9PZb237FmHGkx1dvbt94tD67u97vfr/ffbTf/W2/e3e/',
      '+8f+yc/3u1/vd//e7z7b7z5Y9Wn+vN99Wnp8sd/9Yr/7fJw43x7vnY53TlfsfFrdWHVB/j7e3O8+KR3f2e/+eNhxFPHWK7dfPb/4',
      'zotjs0w5dv0ot3fvlr+flb8f1r/j7KXxafn719phHLo0PumT/Wa/++f+SX78Fq3KmO/vn7xXu9159fzmzXvDQNBmaBtoW2g7aHto',
      'B2jHPCMvzZikTQO0QRICSQgkoSzJLbMwMoFsBLIRyEYR2gV1uzAag2xMDcPd70Y861rDXZCWQVq2DQf9KVfeZeEmiM8gPscmsv5U',
      '6mKO6vqvUSvllhm6LPNb1ECFW2WKec/8oi/d+lb9e4xbuXQo1wuvrmr32lhA2hjoMRvgxdv93+PH28XDJ0r3ed8+lW13jx86eN1p',
      '+5WN/XHp9stpX/X++q0+kasCLnWTKUDOFWXY38+d8v8/WPVeeYBVOB2GG3H885QRjgbAbquXb79UB3yvGJDPi4H7RTFf7z7D5H15',
      'e/eNFT21dzOKZnh2r2+O0meZyR69UocY9ogJrfN+94f97sloXschYVua2O6/chsugiWyeX+svn/jla6l/0cgFanhVfJ+fvn85eIL',
      'Rk/zq1OwrBZAifn6t1/87vj3tTur0vfjMskH5e87ZfIvymuO8/+lYpshOF1lNftanORrp3dO4W3A2lrwUhY8gfVtJx7sl/9leb+W',
      'Fx4ln2/q8eIL37vTLYxo/IrXm8J1Mo+5O5zcvUsjs1mfDJvN5mRs9/9T+T+f5D75/1zu5pYp13PLji1TWm5s2dLyY8uVVhhbvrTi',
      '2AqllcZWnEZJ0yg0TMMQTeMQTwORmUYiOw1FbhqLvAwWZLAog6VpMB6mwZimwZjl9cw0GNtpMHbTYOxlsCCDRRksTYOZoQ22KXB1',
      'QGmoiG7Hpq+Q5maomOZmrKDmZqqojk0eKqy5SRXX3OQKbG42ZHOzQ5vbHdvc7uDmdkc3tzu8ud3xHdtmaABnURrA26YSdVLTAN42',
      '0OqcrgG8baDVGUMDeNtAq/OlBvC2IcNtOmoQ5zY3jHPbNJBz2zaUc9sVmK3ATJMalufrapXHm06Vx5tSkRP1ICf6QV4UhEAXCDSA',
      'QAXGBduUJZu2zzCJ0ZftUVu2LoYRMcr1JkZZzyZGWdAmBoMYtU8b04sY4/VNmXcSQzZlee0gQzUxinRdjAhiJBGj6EPfLgRoeBHD',
      'MKBRFyVMYhgjaHgRw4MYTsQwFhbFw6JEWBQPYiRYFEDDVDGiiOEno1YRFwSMLLUV4Zw0vSABIEZ5rBmAINattkm6NPtGvPDeEUxc',
      'EhtXcQowToRxkqxuxywAZnysQfCmzdbVZ53I0KwdLm/VxAjjJBmnWTyqJi9NeNtB8PbiRQDvJHjzhHd597m22AlvBmdCgnfdUQTX',
      'YYE73rD5yzAEOtTwLvh1vK3gzeBW6vsoOxYMR8XMwDqAajHoVsO7Yh9E5o63BQfDgvf47Ka+/QQ4eO00Ad59TFdJK6tbhbBGs5lF',
      '16sE1k6AVxAGsQVdwZMAbnjBvlhQcALAQcENAF6VPQGAAwBFAD4aBSMKwLCxDiy4Bxs3N6MECs4AuK0GhUgAF4tSrZO8gxGRbDdH',
      'HXDymncoV6OgmQC0AaxF0/AAGp4AcH/k3gjm7KzJCeC1fxQH0AC3C1YYfRKBRakLATvrwFfBvN1SBwA8COAWOFTzZyS01EbNpLAA',
      'XrQWpJib8CQaDibFqiaF0aSghlsd8MqcHJh/D6YpwDgRxklgVgd4N4LrDNdBtboJZwDcgQl3ugmvz8LOMpMJ3dQ364A7seEGfKaZ',
      'AGfQ8CCAG81nFmijNOcmhcBnGtRwBNzoJoXBpDAEBnWcOq0jAdxE3Wce2HAIDwzEBww0yKBJ8bpJqeYoAXiHGi4E1okNr0LJHEbE',
      'trIiToQD/zWz4aWZYPsPsOUJ2rC1FaeJJKVeB+elmJS6oPDimtM0OklhALxy0DlJMWjD3YLTJAC8khQSqu6MAC4mpcw3c5plVCdb',
      '2sviQlAAdGFuw+uWB00jnrHh6kCBLTTA68J50OoAbBFevDtNANxCeGOSzlIsskIMeywATmDDWWeFzoLTDBVwr6QWXHOoEik4r6Fq',
      'gMFZ2P026Caz7jYGP+agf4DrsY+/qQhOcgQxeyTUVcyeBaWIwqQk+rSyC8tjUa4m2G0D+BwSnkAgfFeK40iNYM7uZ2AXGggVrAGz',
      'R6AUYPZqG16UYV4G/WeYl2Fehrdl4DHdsQdQirYLk6YUsaaihNY6CQiM5JaQZTo68sHt/YoiMrovnjFCP0AUO4jsrsrIwvY8iaVw',
      'YimcWAqJH40oBUE840R8sRSlmYBGQwhOYJkITBOBM+hKAWyPMUeGliIC+QC2R/5LhP4DKEUEpUjHO8w/PS6PYJohfjQ1J8laEtJz',
      'vSfExJvFraZgY5yu9Bgfo4uxtBiLbeqbT3JYUQqJuYo1Ai9mZSuBD/MiG+zZKOoKi9MJEiiFAX/t0FK4oxcnYIadIIGlIPDXFvw1',
      'gmYWsmMG/LVB9xGP80TABpXdZjCpkMBfVxfBTlOKdk9ci/caqozZvyTYeHAfhEoPIU5VFvfU8KXFhSxuzEOYYsV9gKUApUjCmlUS',
      'x+A+INOEnAKUovp/YI0EgVH3m6AUBkicJSBxEIgbUAoKOqfAMKXu8DmJIwCzchAPgMMWYOCsDBzKTGx9U3tNgCcN8Bq8y9RW3hJW',
      'FJIQs1STF9ZMkNpjIHEWU3t+wScFCMQhLmQIxC34a0Z/nXQtJfTXmNpLwJoxaQwkjhHwBIAjawZ/bWp+mzV/HarZNuKvA2kxI8Fi',
      'iPZbiRm9BCtBjB+DRyyXFeNnEd6oc+TAethdrjPskQZdvY55C4hWD4MJIxQhGE0Pg7y6FYoQIHqDOC2oW9xCYFxfheF1wfkq8RhB',
      'AFzhTMB8YEnYzp04y6sHyBSE6pCN5qxDg0WcdXByUzSiyDgLaikdOsmZRli7oBEDRFNOh6X2n2+4wLpGcNI1IjwDFjsVVkPN0hrN',
      'gQlfgMBiAkLyheLVxCsINJIrNKAvggvYJzBPQawTqBCkwTFlBQkUUB+xS8CooEiTYGeBdolJgkwV5E3AswJTBE5QcybGq7XVqbTK',
      'U2XVTIVVO9VV3VRW9VNVNUxF1TjVVJOUVOssJHXKVlKd6jlbqOr1OmUrqZKDkqqXmuq0NXsBuFVVKUlZtdQSW12VSQqrzFJZnbKv',
      'WwjStpAM3EJuqpeBW22Vo9RWOUlttfFxI7QmSFRMVk13Ry0ZCF7WiAIH0WCSgk4FUymgRZ3WkF/wsn6hvoDZV7CFAZOBZqESHPWC',
      'zkEBzerpbmMPyrSqlw3Vy5oopzK8lgEEH0LiQwjIY9QSUkYMBUU9IYVhZkGEYF0byiHq5NEspFwpLmQASVAOWNqFhBRjFSfpEQXm',
      'HjDMRKet5LiNcJkoOW4LcX1S2bqeAZRgg1hl60Fn6wHVGqo4BlOuSa8LEwBOwG4IM4Dx2RlAJI81l21hG0BuXUu5YrIH43ow11QT',
      'OlYOH2FxUjyfSVpxEioJEfKsQtFJsicGuKKFWplJevXdJD0mqn08UHEMJCOsHKyuktjGQJKQZwKrsJhnBYaBZzwOKDrUysqrH1bf',
      'rXDRKERDrzKikiGPDFE/dNGiAMvTQjJpwW25CnWSWVnfWE2cKF6AsQaHVWYIbu3CKZbZmxBUWgmsYmfEUBJiyI0au4iCWoPDkhBB',
      'hYJJPzNkIDcaIbjlmoy2ZkI5tkNO9ppC6hTyv+KN1l3zxufBG63w8wileqcmRqGEAudIJRQuoSpBUp8g66TkxZdKkxaIScTSpD0u',
      'GswzAvOiwTylWa4fVr6s8OcoSV8PwmIZK4aDemYZQPigic8688CH6ZR5CT5oZx6wQOkHgTdCCd4AH4yw9f2gZ5jrcuCJw3nZwUOt',
      'ht2zyw6YTIxBLzswmAQb9IowLpNp9AT4oCQT06BlK/yg5a+cEHC2Wp0HkolxIZmIOQwb9FpGDHpuwwPgEfS8jjk/ZIJ1kMXsLaT0',
      '/aAnE1FlTVzI3rpZ1swJH0zV5Tm6dnBfbY7E8bWvex6+zkmqM8EJynB4oI8gwdkNJib003FZDVK2Uhor80l+EY7BUVJPZckeMeGw',
      'PKYc6XT6+SvC2DToGXZOC2dl03EZEWRUasjG6eepsCxoqm91TmxI03h//QnLV/sJiwvX37A8j29YnFQzk1XPAAoBYcgAyvZOkmdl',
      '+PbFaQTEBp1QO9LPAFLQzwAmyLM6qx80YXd86BJo1MFxszpOCkeEWiEUCctwtejikhgDQc3Jlk9epW10SMqDPBYFS6AxNACtIkGe',
      '4Lg9MvuGWkUWVorgbZXwBI+qHlTqwvGpSFjyhloK+sE8Awmjdr7JCw2zQTv+6CSb4yT5mYRvJSFcJB4vwaEmpx/wJXAwCVBjOP7o',
      'rF45d6TXNxN+M+B0IptQ19DBgNNNXo8WWlDn5cvJVF2yv/528it2PP7648nn4ng8fD05QClElNeRdo4GTp+TKHB5LMhj8GUJfMLU',
      'bSiU7xm/r6CFc6+oyU63Bhz10+fWLBz3R4WGJL01+jkag6UQt3BwCY4HMJ5mq7kGjynIo8MyKLiDzzJ5Fgu0U8se6+BgeqSSxUAc',
      'pMbiJDXPUT13JuGzI/UYlIXPYwwQB+P0s+wWvrhz+LVGAuJAkLngp0UReDxbOYwIBVqLlaykn2U/OLYMNRZGl5kR35ys37q8euPy',
      'wb2r17dvXJbfBzq38ezc5o/zz509O3f5xwYuzHB2frP8ysq5S2fnnspFky/mHym4cDQ2XbnKuWv5eZkL9rnpS1+X+5axPI9Nn3+p',
      '4dyOTVsHyF1d6Zpvl7tmFKT8isUF55nKj89c5InKPBRyK5RhxinL70Jc2FHim+W3Es7Hjrze/Ow/gthdhG5JAAA='
    ].join();
    final fixture = jsonDecode(
      utf8.decode(gzip.decode(base64.decode(compressedFixture))),
    ) as Map<String, dynamic>;
    final excelWorkbook = Excel.createExcel();
    final sheetName = fixture['sheet_name'] as String;
    excelWorkbook.rename('Sheet1', sheetName);
    final sheet = excelWorkbook[sheetName];

    for (final range in fixture['merged_ranges'] as List<dynamic>) {
      final endpoints = (range as String).split(':');
      sheet.merge(
        CellIndex.indexByString(endpoints.first),
        CellIndex.indexByString(endpoints.last),
      );
    }

    final strings = List<String>.from(fixture['strings'] as List<dynamic>);
    for (final rowEntry in fixture['rows'] as List<dynamic>) {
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

    final service = ExcelReaderService();
    final workbook = service.openWorkbook(
      ImportFile(
        name: 'redacted-source-derived-november-2569.xlsx',
        bytes: Uint8List.fromList(excelWorkbook.encode()!),
      ),
    );
    final report = scanner.scan(
      workbook: workbook,
      readWorksheet: service.readWorksheetForImport,
    );

    expect(workbook.worksheets.single.rowCount, 68);
    expect(workbook.worksheets.single.columnCount, 33);
    expect(report.sourceSheetCount, 1);
    expect(report.sourceFingerprint, startsWith('sha256:'));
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

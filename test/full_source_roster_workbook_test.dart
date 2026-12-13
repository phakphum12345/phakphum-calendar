import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_workbook_scanner.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('scans all eight source-derived worksheets without losing blank headers or inventing dates', () {
    final fixture = jsonDecode(
      utf8.decode(gzip.decode(base64.decode(_compressedFixture))),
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

    final firstSheet = workbook.worksheets.singleWhere(
      (sheet) => sheet.name == '16 พย 69-15 ธค 69',
    );
    final firstRows = service.readWorksheetForImport(firstSheet);
    expect(firstRows[44].cells[27].value, isNull);
    expect(firstRows[45].cells[27].value, 27);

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
    expect(report.sections.map((section) => section.sourceSheetTitle).toSet(),
        containsAll(workbook.worksheets.map((sheet) => sheet.name).where((name) => name != 'ชีต482')));
    expect(
      report.sections.any(
        (section) =>
            section.sourceSheetTitle == '16 ธค 69 - 15 มค 70' &&
            section.title.contains('US คลินิคพิเศษ ภปร. 4') &&
            section.hasBlockingDateAnomalies,
      ),
      isTrue,
    );
  });
}

const String _compressedFixture =
    '$compressedFixture';

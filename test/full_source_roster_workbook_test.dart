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
    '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';

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/data/xlsx_workbook_metadata_reader.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_error.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/excel_import/domain/worksheet_info.dart';

void main() {
  test('opens an xlsx workbook and lists its worksheets', () {
    final service = ExcelReaderService();
    final workbook = service.openWorkbook(_workbookFile());

    expect(workbook.file.name, 'roster.xlsx');
    expect(
      workbook.worksheets.map((worksheet) => worksheet.name),
      containsAll(['Roster', 'Summary']),
    );
    expect(
      workbook.worksheets
          .singleWhere((worksheet) => worksheet.name == 'Roster')
          .rowCount,
      2,
    );
  });

  test('reads worksheet rows and typed cell values', () {
    final service = ExcelReaderService();
    final workbook = service.openWorkbook(_workbookFile());
    final roster = workbook.worksheets.singleWhere(
      (worksheet) => worksheet.name == 'Roster',
    );

    final rows = service.readWorksheet(roster);

    expect(rows, hasLength(2));
    expect(rows.first.cells.map((cell) => cell.value), ['Name', 'Shift']);
    expect(rows[1].cells.map((cell) => cell.value), ['Anan', 'Morning']);
  });

  test('rejects files that are not xlsx workbooks', () {
    final service = ExcelReaderService();
    final file = ImportFile(name: 'roster.csv', bytes: Uint8List.fromList([1]));

    expect(
      () => service.openWorkbook(file),
      throwsA(
        isA<ExcelReaderException>().having(
          (exception) => exception.error.code,
          'code',
          ImportErrorCode.unsupportedExtension,
        ),
      ),
    );
  });

  test('limits preview rows to 50 and tolerates merged and empty cells', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    final sheet = workbook['Roster'];
    for (var index = 0; index < 55; index++) {
      sheet.appendRow([
        TextCellValue('Row ${index + 1}'),
        if (index.isEven) TextCellValue('Value') else null,
      ]);
    }
    sheet.merge(
      CellIndex.indexByString('A1'),
      CellIndex.indexByString('B1'),
      customValue: TextCellValue('Merged header'),
    );
    final service = ExcelReaderService();
    final file = ImportFile(
      name: 'large-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final worksheet = workbookInfo.worksheets.single;
    final previewRows = service.readWorksheet(worksheet);

    expect(worksheet.rowCount, 55);
    expect(previewRows, hasLength(ExcelReaderService.maxPreviewRows));
    expect(previewRows.first.cells.first.value, 'Merged header');
    expect(previewRows[1].cells[1].value, isNull);
  });

  test('preserves merged range anchor coordinates for every covered cell', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    final sheet = workbook['Roster'];
    sheet.appendRow([TextCellValue('Period'), TextCellValue('')]);
    sheet.merge(
      CellIndex.indexByString('A1'),
      CellIndex.indexByString('B1'),
      customValue: TextCellValue('Period'),
    );
    final service = ExcelReaderService();
    final file = ImportFile(
      name: 'merged-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final worksheet = workbookInfo.worksheets.single;
    final rows = service.readWorksheetForImport(worksheet);

    expect(rows.first.cells, hasLength(2));
    for (final cell in rows.first.cells) {
      expect(cell.isMerged, isTrue);
      expect(cell.mergedAnchorRowIndex, 0);
      expect(cell.mergedAnchorColumnIndex, 0);
    }
  });

  test('reads every worksheet row for import', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    final sheet = workbook['Roster'];
    for (var index = 0; index < 55; index++) {
      sheet.appendRow([TextCellValue('Row ${index + 1}')]);
    }
    final service = ExcelReaderService();
    final file = ImportFile(
      name: 'large-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final worksheet = workbookInfo.worksheets.single;
    final importRows = service.readWorksheetForImport(worksheet);

    expect(importRows, hasLength(55));
    expect(importRows.last.cells.single.value, 'Row 55');
  });

  test('preserves hidden and veryHidden worksheets plus hidden row/column metadata', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    workbook['Roster']
      ..appendRow([TextCellValue('Name'), TextCellValue('Shift')])
      ..appendRow([TextCellValue('Anan'), TextCellValue('Morning')]);
    workbook['Summary'].appendRow([TextCellValue('Total'), IntCellValue(1)]);

    final bytes = _rewriteWorkbookMetadata(
      Uint8List.fromList(workbook.encode()!),
      worksheetStates: const {
        'Roster': 'hidden',
        'Summary': 'veryHidden',
      },
      hiddenRowsByWorksheet: const {'Roster': [2]},
      hiddenColumnsByWorksheet: const {'Roster': [2]},
    );
    final info = ExcelReaderService().openWorkbook(
      ImportFile(name: 'hidden-roster.xlsx', bytes: bytes),
    );

    expect(info.worksheets.map((sheet) => sheet.name), ['Roster', 'Summary']);
    final roster = info.worksheets.first;
    expect(roster.visibility, WorksheetVisibility.hidden);
    expect(roster.isHidden, isTrue);
    expect(roster.hiddenRowIndexes, [1]);
    expect(roster.hiddenColumnIndexes, [1]);
    expect(info.worksheets.last.visibility, WorksheetVisibility.veryHidden);
    expect(info.worksheets.last.isHidden, isTrue);
  });

  test('keeps unparseable OOXML metadata explicitly unknown', () {
    final result = const XlsxWorkbookMetadataReader().read([1, 2, 3]);

    expect(result.worksheets, isEmpty);
    expect(result.warnings, isNotEmpty);
  });

}

Uint8List _rewriteWorkbookMetadata(
  Uint8List source, {
  Map<String, String> worksheetStates = const {},
  Map<String, List<int>> hiddenRowsByWorksheet = const {},
  Map<String, List<int>> hiddenColumnsByWorksheet = const {},
}) {
  final archive = ZipDecoder().decodeBytes(source, verify: true);
  ArchiveFile entryFor(String path) =>
      archive.files.singleWhere((entry) => entry.name == path);

  final workbookEntry = entryFor('xl/workbook.xml');
  var workbookXml = utf8.decode(workbookEntry.content as List<int>);
  for (final state in worksheetStates.entries) {
    final pattern = RegExp(
      '(<sheet\\b(?=[^>]*\\bname="${RegExp.escape(state.key)}")[^>]*)(/?>)',
    );
    if (!pattern.hasMatch(workbookXml)) {
      throw StateError('Worksheet ${state.key} was not found in workbook.xml');
    }
    workbookXml = workbookXml.replaceFirstMapped(
      pattern,
      (match) => '${match[1]} state="${state.value}"${match[2]}',
    );
  }
  archive[archive.files.indexOf(workbookEntry)] = ArchiveFile(
    workbookEntry.name,
    utf8.encode(workbookXml).length,
    utf8.encode(workbookXml),
  );

  final relationshipXml = utf8.decode(
    entryFor('xl/_rels/workbook.xml.rels').content as List<int>,
  );
  for (final name in {...hiddenRowsByWorksheet.keys, ...hiddenColumnsByWorksheet.keys}) {
    final sheetPattern = RegExp(
      '<sheet\\b(?=[^>]*\\bname="${RegExp.escape(name)}")[^>]*\\br:id="([^"]+)"',
    );
    final relationshipId = sheetPattern.firstMatch(workbookXml)?.group(1);
    if (relationshipId == null) {
      throw StateError('Missing relationship for worksheet $name');
    }
    final relationshipPattern = RegExp(
      '<Relationship\\b(?=[^>]*\\bId="$relationshipId")[^>]*\\bTarget="([^"]+)"',
    );
    final target = relationshipPattern.firstMatch(relationshipXml)?.group(1);
    if (target == null) throw StateError('Missing XML target for worksheet $name');
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    final normalized = path.replaceAll('xl/../', '');
    final sheetEntry = entryFor(normalized);
    var sheetXml = utf8.decode(sheetEntry.content as List<int>);
    for (final row in hiddenRowsByWorksheet[name] ?? const <int>[]) {
      final pattern = RegExp('(<row\\b(?=[^>]*\\br="$row")[^>]*)(>)');
      if (!pattern.hasMatch(sheetXml)) throw StateError('Missing source row $row in $name');
      sheetXml = sheetXml.replaceFirstMapped(
        pattern,
        (match) => '${match[1]} hidden="1"${match[2]}',
      );
    }
    final hiddenColumns = hiddenColumnsByWorksheet[name] ?? const <int>[];
    if (hiddenColumns.isNotEmpty) {
      final cols = hiddenColumns
          .map((index) => '<col min="$index" max="$index" hidden="1"/>')
          .join();
      sheetXml = sheetXml.replaceFirst('<sheetData', '<cols>$cols</cols><sheetData');
    }
    final updatedSheetBytes = utf8.encode(sheetXml);
    archive[archive.files.indexOf(sheetEntry)] = ArchiveFile(
      sheetEntry.name,
      updatedSheetBytes.length,
      updatedSheetBytes,
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

ImportFile _workbookFile() {
  final workbook = Excel.createExcel();
  workbook.rename('Sheet1', 'Roster');
  workbook['Roster']
    ..appendRow([TextCellValue('Name'), TextCellValue('Shift')])
    ..appendRow([TextCellValue('Anan'), TextCellValue('Morning')]);
  workbook['Summary'].appendRow([TextCellValue('Total'), IntCellValue(1)]);

  return ImportFile(
    name: 'roster.xlsx',
    bytes: Uint8List.fromList(workbook.encode()!),
  );
}

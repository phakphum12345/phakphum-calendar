import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:excel_ce/excel_ce.dart';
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

  test('preserves cached formula date and time values through import rows', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    final sheet = workbook['Roster'];
    sheet.cell(CellIndex.indexByString('A1')).value =
        FormulaCellValue('TIME(8, 0, 0)');
    sheet.cell(CellIndex.indexByString('B1')).value =
        FormulaCellValue('DATE(2026, 12, 1)');

    final metadata = XlsxWorkbookMetadataReadResult(
      worksheets: {
        'Roster': XlsxWorksheetMetadata(
          visibility: WorksheetVisibility.visible,
          formulaCellsByA1: {
            'A1': const XlsxFormulaCellMetadata(
              formula: 'TIME(8, 0, 0)',
              cachedValue: Duration(hours: 8),
              cellType: 'n',
              isDateFormatted: false,
              numberFormatKind: XlsxNumberFormatKind.time,
            ),
            'B1': XlsxFormulaCellMetadata(
              formula: 'DATE(2026, 12, 1)',
              cachedValue: DateTime.utc(2026, 12, 1),
              cellType: 'n',
              isDateFormatted: true,
              numberFormatKind: XlsxNumberFormatKind.date,
            ),
          },
        ),
      },
      date1904: false,
    );
    final service = ExcelReaderService(
      metadataReader: _FixedFormulaMetadataReader(metadata),
    );
    final file = ImportFile(
      name: 'formula-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final roster = workbookInfo.worksheets.single;
    final rows = service.readWorksheetForImport(roster);

    expect(rows, hasLength(1));
    expect(rows.single.cells, hasLength(2));
    expect(rows.single.cells[0].value, const Duration(hours: 8));
    expect(rows.single.cells[0].formula, 'TIME(8, 0, 0)');
    expect(rows.single.cells[1].value, DateTime.utc(2026, 12, 1));
    expect(rows.single.cells[1].formula, 'DATE(2026, 12, 1)');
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
    sheet.merge(
      CellIndex.indexByString('C3'),
      CellIndex.indexByString('D4'),
      customValue: TextCellValue('Nested header'),
    );
    final service = ExcelReaderService();
    final file = ImportFile(
      name: 'merged-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final worksheet = workbookInfo.worksheets.single;
    final rows = service.readWorksheetForImport(worksheet);

    expect(worksheet.mergedRanges, hasLength(2));
    expect(
      worksheet.mergedRanges.map((range) => range.rangeA1),
      ['A1:B1', 'C3:D4'],
    );
    expect(worksheet.mergedRanges.first.startRowIndex, 0);
    expect(worksheet.mergedRanges.first.startColumnIndex, 0);
    expect(worksheet.mergedRanges.first.endRowIndex, 0);
    expect(worksheet.mergedRanges.first.endColumnIndex, 1);
    // The workbook parser may retain an additional empty cell in the
    // physical row because another merged range begins on a later row.
    // Only the two cells inside A1:B1 should carry the A1 anchor.
    expect(rows.first.cells, hasLength(3));
    for (final cell in rows.first.cells.take(2)) {
      expect(cell.isMerged, isTrue);
      expect(cell.mergedAnchorRowIndex, 0);
      expect(cell.mergedAnchorColumnIndex, 0);
    }
    expect(rows.first.cells[2].isMerged, isFalse);
    expect(rows.first.cells[2].mergedAnchorRowIndex, isNull);
    expect(rows.first.cells[2].mergedAnchorColumnIndex, isNull);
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

  test('reads hidden worksheet and hidden row/column metadata from OOXML', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets>'
          '<sheet name="Roster" sheetId="1" state="hidden" r:id="rId1"/>'
          '<sheet name="Summary" sheetId="2" state="veryHidden" r:id="rId2"/>'
          '</sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<cols><col min="2" max="2" hidden="1"/></cols>'
          '<sheetData><row r="1"/><row r="2" hidden="1"/></sheetData>'
          '</worksheet>',
      'xl/worksheets/sheet2.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1"/></sheetData></worksheet>',
    };
    final result = const XlsxWorkbookMetadataReader().readEntries(entries);

    expect(result.worksheets.keys, containsAll(['Roster', 'Summary']));
    expect(result.worksheets['Roster']!.visibility, WorksheetVisibility.hidden);
    expect(result.worksheets['Roster']!.hiddenRowIndexes, [1]);
    expect(result.worksheets['Roster']!.hiddenColumnIndexes, [1]);
    expect(result.worksheets['Summary']!.visibility, WorksheetVisibility.veryHidden);
    expect(result.warnings, isEmpty);
  });


  test('preserves formula provenance and typed cached values without using formula text as data', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<workbookPr date1904="1"/>'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/styles.xml':
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<numFmts count="1"><numFmt numFmtId="164" formatCode="yyyy-mm-dd"/></numFmts>'
          '<cellXfs count="3"><xf numFmtId="0"/><xf numFmtId="14"/><xf numFmtId="164"/></cellXfs>'
          '</styleSheet>',
      'xl/sharedStrings.xml':
          '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<si><t>Morning</t></si></sst>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData>'
          '<row r="1">'
          '<c r="A1"><f>1+2</f><v>3</v></c>'
          '<c r="B1" t="str"><f>IF(1=1,"Morning","")</f><v>Morning</v></c>'
          '<c r="C1" t="s"><f>INDEX(A1:A1,1)</f><v>0</v></c>'
          '<c r="D1" t="b"><f>1=1</f><v>1</v></c>'
          '<c r="E1" t="e"><f>NA()</f><v>#N/A</v></c>'
          '<c r="F1"><f>SUM(A1:A1)</f></c>'
          '<c r="G1" s="1"><f>DATE(1904,1,2)</f><v>1</v></c>'
          '<c r="H1" s="2"><f>DATE(1904,1,2)</f><v>1</v></c>'
          '</row></sheetData></worksheet>',
    };
    final result = const XlsxWorkbookMetadataReader().readEntries(entries);
    final formulas = result.worksheets['Roster']!.formulaCellsByA1;

    expect(formulas['A1']!.formula, '1+2');
    expect(formulas['A1']!.cachedValue, 3);
    expect(result.worksheets['Roster']!.cellTypesByA1['A1'], 'n');
    expect(result.worksheets['Roster']!.cellTypesByA1['B1'], 'str');
    expect(result.worksheets['Roster']!.cellTypesByA1['C1'], 's');
    expect(result.worksheets['Roster']!.cellTypesByA1['D1'], 'b');
    expect(result.worksheets['Roster']!.cellTypesByA1['E1'], 'e');
    expect(formulas['B1']!.cachedValue, 'Morning');
    expect(formulas['C1']!.cachedValue, 'Morning');
    expect(formulas['D1']!.cachedValue, isTrue);
    expect(formulas['E1']!.cachedValue, '#N/A');
    expect(formulas['F1']!.formula, 'SUM(A1:A1)');
    expect(formulas['F1']!.cachedValue, isNull);
    expect(formulas['G1']!.isDateFormatted, isTrue);
    expect(formulas['G1']!.cachedValue, DateTime.utc(1904, 1, 2));
    expect(formulas['H1']!.isDateFormatted, isTrue);
    expect(formulas['H1']!.cachedValue, DateTime.utc(1904, 1, 2));
    expect(
      result.warnings,
      contains(contains('ไม่มี cached result')),
    );
  });



  test('classifies formula cached date, time and elapsed-time number formats', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<workbookPr date1904="0"/>'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/styles.xml':
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<numFmts count="10">'
          '<numFmt numFmtId="164" formatCode="h:mm AM/PM"/>'
          '<numFmt numFmtId="165" formatCode="mm:ss.0"/>'
          '<numFmt numFmtId="166" formatCode="[h]:mm:ss"/>'
          '<numFmt numFmtId="167" formatCode="yyyy-mm-dd hh:mm"/>'
          '<numFmt numFmtId="168" formatCode="0 &quot;AM/PM;h:mm&quot;"/>'
          '<numFmt numFmtId="169" formatCode="yyyy-mm-dd &quot;h:mm&quot;"/>'
          '<numFmt numFmtId="170" formatCode="0 &quot;h:mm"/>'
          '<numFmt numFmtId="171" formatCode="0;0;h:mm"/>'
          '<numFmt numFmtId="172" formatCode="[>=1]h:mm;0"/>'
          '<numFmt numFmtId="173" formatCode="0 &quot;[&gt;0]&quot;"/>'
          '</numFmts>'
          '<cellXfs count="14">'
          '<xf numFmtId="0"/>'
          '<xf numFmtId="164"/>'
          '<xf numFmtId="165"/>'
          '<xf numFmtId="166"/>'
          '<xf numFmtId="167"/>'
          '<xf numFmtId="18"/>'
          '<xf numFmtId="22"/>'
          '<xf numFmtId="46"/>'
          '<xf numFmtId="168"/>'
          '<xf numFmtId="169"/>'
          '<xf numFmtId="170"/>'
          '<xf numFmtId="171"/>'
          '<xf numFmtId="172"/>'
          '<xf numFmtId="173"/>'
          '</cellXfs></styleSheet>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1">'
          '<c r="A1" s="1"><f>TIME(12,0,0)</f><v>0.5</v></c>'
          '<c r="B1" s="2"><f>TIME(0,1,0)</f><v>0.0006944444444444444</v></c>'
          '<c r="C1" s="3"><f>36/24</f><v>1.5</v></c>'
          '<c r="D1" s="4"><f>DATE(2026,12,1)+TIME(12,0,0)</f><v>46357.5</v></c>'
          '<c r="E1" s="5"><f>TIME(6,0,0)</f><v>0.25</v></c>'
          '<c r="F1" s="6"><f>DATE(2026,12,1)+TIME(12,0,0)</f><v>46357.5</v></c>'
          '<c r="G1" s="1"><f>TIME(12,0,0)</f><v>1.5</v></c>'
          '<c r="H1" s="7"><f>36/24</f><v>1.5</v></c>'
          '<c r="I1" s="8"><f>3/2</f><v>1.5</v></c>'
          '<c r="J1" s="9"><f>DATE(2026,12,1)</f><v>46357</v></c>'
          '<c r="K1" s="10"><f>1/2</f><v>0.5</v></c>'
          '<c r="L1" s="invalid"><f>1/2</f><v>0.5</v></c>'
          '<c r="M1" s="0"><f>0/0</f><v>NaN</v></c>'
          '<c r="N1" s="11"><f>11/2</f><v>5.5</v></c>'
          '<c r="O1" s="11"><f>0</f><v>0</v></c>'
          '<c r="P1" s="11"><f>-11/2</f><v>-5.5</v></c>'
          '<c r="Q1" s="12"><f>3/2</f><v>1.5</v></c>'
          '<c r="R1" s="7"><f>1E100</f><v>1E100</v></c>'
          '<c r="S1" s="13"><f>3/2</f><v>1.5</v></c>'
          '<c r="T1" s="7"><f>60/24</f><v>2.5</v></c>'
          '</row></sheetData></worksheet>',
    };

    final result = const XlsxWorkbookMetadataReader().readEntries(entries);
    final formulas = result.worksheets['Roster']!.formulaCellsByA1;

    expect(formulas['A1']!.numberFormatKind, XlsxNumberFormatKind.time);
    expect(formulas['A1']!.isDateFormatted, isFalse);
    expect(formulas['A1']!.cachedValue, const Duration(hours: 12));
    expect(formulas['B1']!.numberFormatKind, XlsxNumberFormatKind.time);
    expect(formulas['B1']!.cachedValue, const Duration(minutes: 1));
    expect(formulas['C1']!.numberFormatKind, XlsxNumberFormatKind.elapsedTime);
    expect(formulas['C1']!.cachedValue, const Duration(hours: 36));
    expect(formulas['D1']!.numberFormatKind, XlsxNumberFormatKind.dateTime);
    expect(
      formulas['D1']!.cachedValue,
      DateTime.utc(2026, 12, 1, 12),
    );
    expect(formulas['E1']!.numberFormatKind, XlsxNumberFormatKind.time);
    expect(formulas['E1']!.cachedValue, const Duration(hours: 6));
    expect(formulas['F1']!.numberFormatKind, XlsxNumberFormatKind.dateTime);
    expect(
      formulas['F1']!.cachedValue,
      DateTime.utc(2026, 12, 1, 12),
    );
    expect(formulas['G1']!.numberFormatKind, XlsxNumberFormatKind.time);
    expect(formulas['G1']!.cachedValue, const Duration(hours: 12));
    expect(formulas['H1']!.numberFormatKind, XlsxNumberFormatKind.elapsedTime);
    expect(formulas['H1']!.cachedValue, const Duration(hours: 36));
    expect(formulas['I1']!.numberFormatKind, XlsxNumberFormatKind.number);
    expect(formulas['I1']!.isDateFormatted, isFalse);
    expect(formulas['I1']!.cachedValue, 1.5);
    expect(formulas['J1']!.numberFormatKind, XlsxNumberFormatKind.date);
    expect(formulas['J1']!.cachedValue, DateTime.utc(2026, 12, 1));
    expect(formulas['K1']!.numberFormatKind, XlsxNumberFormatKind.unknown);
    expect(formulas['K1']!.isDateFormatted, isNull);
    expect(formulas['K1']!.cachedValue, isNull);
    expect(formulas['L1']!.numberFormatKind, XlsxNumberFormatKind.unknown);
    expect(formulas['L1']!.isDateFormatted, isNull);
    expect(formulas['L1']!.cachedValue, isNull);
    expect(formulas['M1']!.numberFormatKind, XlsxNumberFormatKind.number);
    expect(formulas['M1']!.cachedValue, isNull);
    expect(formulas['N1']!.numberFormatKind, XlsxNumberFormatKind.number);
    expect(formulas['N1']!.cachedValue, 5.5);
    expect(formulas['O1']!.numberFormatKind, XlsxNumberFormatKind.time);
    expect(formulas['O1']!.cachedValue, Duration.zero);
    expect(formulas['P1']!.numberFormatKind, XlsxNumberFormatKind.number);
    expect(formulas['P1']!.cachedValue, -5.5);
    expect(formulas['Q1']!.numberFormatKind, XlsxNumberFormatKind.unknown);
    expect(formulas['Q1']!.cachedValue, isNull);
    expect(formulas['R1']!.numberFormatKind, XlsxNumberFormatKind.elapsedTime);
    expect(formulas['R1']!.cachedValue, isNull);
    expect(formulas['S1']!.numberFormatKind, XlsxNumberFormatKind.number);
    expect(formulas['S1']!.cachedValue, 1.5);
    expect(formulas['T1']!.cachedValue, const Duration(hours: 60));
    expect(
      result.warnings,
      contains(contains('numeric cache ที่ไม่ finite')),
    );
    expect(
      result.warnings,
      contains(contains('elapsed-time serial ที่เกินช่วง Duration')),
    );
  });

  test('does not treat quoted temporal tokens or quoted semicolons as date/time', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/styles.xml':
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<numFmts count="3">'
          '<numFmt numFmtId="168" formatCode="0 &quot;AM/PM;h:mm&quot;"/>'
          '<numFmt numFmtId="169" formatCode="yyyy-mm-dd &quot;h:mm&quot;"/>'
          '<numFmt numFmtId="170" formatCode="0 &quot;h:mm"/>'
          '</numFmts>'
          '<cellXfs count="4">'
          '<xf numFmtId="0"/>'
          '<xf numFmtId="168"/>'
          '<xf numFmtId="169"/>'
          '<xf numFmtId="170"/>'
          '</cellXfs></styleSheet>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1">'
          '<c r="A1" s="1"><f>3/2</f><v>1.5</v></c>'
          '<c r="B1" s="2"><f>DATE(2026,12,1)</f><v>46357</v></c>'
          '<c r="C1" s="3"><f>1/2</f><v>0.5</v></c>'
          '</row></sheetData></worksheet>',
    };

    final result = const XlsxWorkbookMetadataReader().readEntries(entries);
    final formulas = result.worksheets['Roster']!.formulaCellsByA1;

    expect(formulas['A1']!.numberFormatKind, XlsxNumberFormatKind.number);
    expect(formulas['A1']!.cachedValue, 1.5);
    expect(formulas['B1']!.numberFormatKind, XlsxNumberFormatKind.date);
    expect(formulas['B1']!.cachedValue, DateTime.utc(2026, 12, 1));
    expect(formulas['C1']!.numberFormatKind, XlsxNumberFormatKind.unknown);
    expect(formulas['C1']!.cachedValue, isNull);
  });

  test('converts the 1900 Excel date system without inventing February 29', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/styles.xml':
          '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<cellXfs count="2"><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs>'
          '</styleSheet>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1">'
          '<c r="A1" s="1"><f>1</f><v>1</v></c>'
          '<c r="B1" s="1"><f>59</f><v>59</v></c>'
          '<c r="C1" s="1"><f>60</f><v>60</v></c>'
          '<c r="D1" s="1"><f>61</f><v>61</v></c>'
          '<c r="E1" s="1"><f>1E100</f><v>1E100</v></c>'
          '<c r="F1" s="1"><f>62</f><v>62</v></c>'
          '</row></sheetData></worksheet>',
    };

    final result = const XlsxWorkbookMetadataReader().readEntries(entries);
    final formulas = result.worksheets['Roster']!.formulaCellsByA1;

    expect(formulas['A1']!.cachedValue, DateTime.utc(1900, 1, 1));
    expect(formulas['B1']!.cachedValue, DateTime.utc(1900, 2, 28));
    expect(formulas['C1']!.cachedValue, isNull);
    expect(formulas['D1']!.cachedValue, DateTime.utc(1900, 3, 1));
    expect(formulas['E1']!.cachedValue, isNull);
    expect(formulas['F1']!.cachedValue, DateTime.utc(1900, 3, 2));
    expect(formulas, contains('F1'));
    expect(
      result.warnings,
      contains(contains('Excel date serial ที่ไม่สามารถแทนวันที่ได้')),
    );
  });

  test('reads explicitly date-typed formula cached values without a style table', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1">'
          '<c r="A1" t="d"><f>TODAY()</f><v>2026-12-01T07:30:00</v></c>'
          '<c r="B1" t="d"><f>DATE(2026,2,30)</f><v>2026-02-30</v></c>'
          '<c r="C1" t="d"><f>bad-hour</f><v>2026-12-01T25:00:00</v></c>'
          '<c r="D1" t="d"><f>bad-minute</f><v>2026-12-01T12:60:00</v></c>'
          '<c r="E1" t="d"><f>bad-second</f><v>2026-12-01T12:30:60</v></c>'
          '<c r="F1" t="d"><f>offset</f><v>2026-12-01T12:30:00+02:00</v></c>'
          '</row></sheetData></worksheet>',
    };

    final result = const XlsxWorkbookMetadataReader().readEntries(entries);
    final formula = result.worksheets['Roster']!.formulaCellsByA1['A1']!;

    expect(formula.cellType, 'd');
    expect(formula.cachedValue, DateTime.utc(2026, 12, 1, 7, 30));
    expect(formula.numberFormatKind, XlsxNumberFormatKind.unknown);
    final invalidFormula =
        result.worksheets['Roster']!.formulaCellsByA1['B1']!;
    expect(invalidFormula.cachedValue, isNull);
    for (final address in ['C1', 'D1', 'E1']) {
      expect(
        result.worksheets['Roster']!.formulaCellsByA1[address]!.cachedValue,
        isNull,
      );
    }
    expect(
      result.worksheets['Roster']!.formulaCellsByA1['F1']!.cachedValue,
      DateTime.utc(2026, 12, 1, 10, 30),
    );
    expect(
      result.warnings,
      contains(contains('ISO date cache ที่ไม่ถูกต้อง')),
    );
  });

  test('does not use numeric formula cache when number-format metadata is missing', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1"><c r="A1"><f>DATE(2026,12,1)</f><v>46357</v></c></row></sheetData>'
          '</worksheet>',
    };
    final result = const XlsxWorkbookMetadataReader().readEntries(entries);
    final formula = result.worksheets['Roster']!.formulaCellsByA1['A1']!;

    expect(formula.isDateFormatted, isNull);
    expect(formula.cachedValue, isNull);
    expect(
      result.warnings,
      contains(contains('ไม่ทราบ number format')),
    );
  });

  test('keeps formula text separate from cell value through workbook reading', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    workbook['Roster'].cell(CellIndex.indexByString('A1')).value =
        FormulaCellValue('1+2');
    final service = ExcelReaderService();
    final file = ImportFile(
      name: 'formula-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final worksheet = workbookInfo.worksheets.single;
    final cell = service.readWorksheetForImport(worksheet).single.cells.single;

    expect(cell.formula, '1+2');
    expect(cell.sourceCellType, 'n');
    expect(cell.value, isNull);
    expect(cell.displayValue, isEmpty);
  });


  test('applies the workbook 1904 date epoch to date-formatted cells', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    workbook['Roster'].cell(CellIndex.indexByString('A1')).value =
        DateCellValue(year: 1899, month: 12, day: 31);
    final service = ExcelReaderService(
      metadataReader: const _FixedDateSystemMetadataReader(date1904: true),
    );
    final file = ImportFile(
      name: 'date1904-roster.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final cell = service
        .readWorksheetForImport(workbookInfo.worksheets.single)
        .single
        .cells
        .single;

    expect(cell.value, isA<DateCellValue>());
    expect(
      (cell.value! as DateCellValue).asDateTimeLocal(),
      DateTime(1904, 1, 2),
    );
  });

  test('does not interpret date-formatted cells when workbook date system is unknown', () {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Roster');
    workbook['Roster'].cell(CellIndex.indexByString('A1')).value =
        DateCellValue(year: 2026, month: 12, day: 11);
    final service = ExcelReaderService(
      metadataReader: const _FixedDateSystemMetadataReader(date1904: null),
    );
    final file = ImportFile(
      name: 'unknown-date-system.xlsx',
      bytes: Uint8List.fromList(workbook.encode()!),
    );

    final workbookInfo = service.openWorkbook(file);
    final cell = service
        .readWorksheetForImport(workbookInfo.worksheets.single)
        .single
        .cells
        .single;

    expect(cell.value, isNull);
    expect(
      workbookInfo.metadataWarnings,
      contains(contains('ระบบวันที่ 1900/1904')),
    );
  });


  test('reads OOXML workbook date1904 property', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<workbookPr date1904="1"/>'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
    };
    final result = const XlsxWorkbookMetadataReader().readEntries(entries);

    expect(result.date1904, isTrue);
  });

  test('keeps invalid OOXML workbook date1904 property unknown', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<workbookPr date1904="sometimes"/>'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
    };
    final result = const XlsxWorkbookMetadataReader().readEntries(entries);

    expect(result.date1904, isNull);
    expect(result.warnings, contains(contains('date1904')));
  });


  test('retains workbook defined names and warns about unsupported OOXML parts', () {
    const entries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<definedNames>'
          '<definedName name="RosterDates">Roster!\$A\$1:\$G\$1</definedName>'
          '<definedName name="LocalShiftCodes" localSheetId="0" hidden="1">Roster!\$B\$2:\$G\$20</definedName>'
          '</definedNames>'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
      'xl/comments1.xml': '<comments/>',
      'xl/drawings/drawing1.xml': '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"/>',
      'xl/tables/table1.xml': '<table/>',
      'xl/externalLinks/externalLink1.xml': '<externalLink/>',
    };
    final result = const XlsxWorkbookMetadataReader().readEntries(entries);

    expect(result.definedNames, hasLength(2));
    expect(result.definedNames.first.name, 'RosterDates');
    expect(result.definedNames.first.formula, 'Roster!\$A\$1:\$G\$1');
    expect(result.definedNames.last.localSheetId, 0);
    expect(result.definedNames.last.hidden, isTrue);
    expect(result.warnings, contains(contains('comments/notes')));
    expect(result.warnings, isNot(contains(contains('drawing anchors'))));
    expect(result.warnings, contains(contains('Excel tables')));
    expect(result.warnings, contains(contains('external links')));
  });



  test('retains legacy cell-note source coordinates without note text or authors', () {
    final archive = Archive();
    void addText(String name, String value) {
      final bytes = utf8.encode(value);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addText(
      'xl/workbook.xml',
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
    );
    addText(
      'xl/_rels/workbook.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
    );
    addText(
      'xl/worksheets/sheet1.xml',
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
    );
    addText(
      'xl/worksheets/_rels/sheet1.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments" Target="../comments1.xml"/>'
          '</Relationships>',
    );
    addText(
      'xl/comments1.xml',
      '<comments xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<authors><author>Private Author</author></authors>'
          '<commentList><comment ref="A1" authorId="0"><text>private note body</text></comment>'
          '<comment ref="C3" authorId="0"><text>another private note</text></comment></commentList>'
          '</comments>',
    );

    final result = const XlsxWorkbookMetadataReader().read(
      ZipEncoder().encode(archive),
    );

    expect(result.cellNotes, hasLength(1));
    expect(result.cellNotes.single.worksheetName, 'Roster');
    expect(result.cellNotes.single.countsByA1, {'A1': 1, 'C3': 1});
    expect(result.warnings, contains(contains('A1 (1 รายการ)')));
    expect(result.warnings, contains(contains('C3 (1 รายการ)')));
    expect(result.warnings, isNot(contains(contains('private note body'))));
    expect(result.warnings, isNot(contains(contains('Private Author'))));
  });

  test('retains threaded-comment source coordinates without importing comment text', () {
    final archive = Archive();
    void addText(String name, String value) {
      final bytes = utf8.encode(value);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addText(
      'xl/workbook.xml',
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
    );
    addText(
      'xl/_rels/workbook.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
    );
    addText(
      'xl/worksheets/sheet1.xml',
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
    );
    addText(
      'xl/worksheets/_rels/sheet1.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId2" Type="http://schemas.microsoft.com/office/2017/10/relationships/threadedComment" Target="../threadedComments/threadedComment1.xml"/>'
          '</Relationships>',
    );
    addText(
      'xl/threadedComments/threadedComment1.xml',
      '<ThreadedComments xmlns="http://schemas.microsoft.com/office/spreadsheetml/2018/threadedcomments">'
          '<threadedComment ref="A1" personId="private-person-id"><text>private note</text></threadedComment>'
          '<threadedComment ref="A1" personId="private-person-id"><text>reply</text></threadedComment>'
          '<threadedComment ref="C3" personId="another-private-person"><text>another note</text></threadedComment>'
          '</ThreadedComments>',
    );
    addText(
      'xl/persons/person.xml',
      '<personList><person displayName="Private Person" id="private-person-id"/></personList>',
    );

    final result = const XlsxWorkbookMetadataReader().read(
      ZipEncoder().encode(archive),
    );

    expect(result.threadedComments, hasLength(1));
    expect(result.threadedComments.single.countsByA1, {'A1': 2, 'C3': 1});
    expect(result.threadedComments.single.worksheetName, 'Roster');
    expect(result.warnings, contains(contains('Worksheet "Roster"')));
    expect(result.warnings, contains(contains('A1 (2 รายการ)')));
    expect(result.warnings, contains(contains('C3 (1 รายการ)')));
    expect(result.warnings, isNot(contains(contains('private note'))));
    expect(result.warnings, isNot(contains(contains('Private Person'))));
  });


  test('warns for populated drawing anchors but ignores empty drawing containers', () {
    const emptyEntries = {
      'xl/workbook.xml':
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheetData/><drawing r:id="rId2"/></worksheet>',
      'xl/worksheets/_rels/sheet1.xml.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>'
          '</Relationships>',
      'xl/drawings/drawing1.xml':
          '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"/>',
    };
    final emptyResult = const XlsxWorkbookMetadataReader().readEntries(
      emptyEntries,
    );
    expect(emptyResult.warnings, isNot(contains(contains('drawing anchors'))));

    final populatedResult = const XlsxWorkbookMetadataReader().readEntries({
      ...emptyEntries,
      'xl/drawings/drawing1.xml':
          '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing">'
          '<xdr:twoCellAnchor><xdr:from><xdr:col>1</xdr:col><xdr:row>2</xdr:row></xdr:from>'
          '<xdr:to><xdr:col>2</xdr:col><xdr:row>3</xdr:row></xdr:to><xdr:pic/></xdr:twoCellAnchor>'
          '</xdr:wsDr>',
    });
    expect(
      populatedResult.warnings,
      contains(contains('drawing anchors/objects')),
    );
  });

  test('bounds OOXML metadata extraction and reports skipped embedded parts', () {
    final archive = Archive();
    void addText(String name, String value) {
      final bytes = utf8.encode(value);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addText(
      'xl/workbook.xml',
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets></workbook>',
    );
    addText(
      'xl/_rels/workbook.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
    );
    addText(
      'xl/worksheets/sheet1.xml',
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
    );
    archive.addFile(
      ArchiveFile(
        'xl/styles.xml',
        2 * 1024 * 1024 + 1,
        List<int>.filled(2 * 1024 * 1024 + 1, 65),
      ),
    );
    archive.addFile(ArchiveFile('xl/media/image1.png', 4, [0, 1, 2, 3]));

    final bytes = ZipEncoder().encode(archive);
    final result = const XlsxWorkbookMetadataReader().read(bytes);

    expect(result.worksheets.keys, contains('Roster'));
    expect(
      result.warnings,
      contains(contains('xl/styles.xml')),
    );
    expect(
      result.warnings,
      contains(contains('embedded media')),
    );
  });

  test('keeps unparseable OOXML metadata explicitly unknown', () {
    final result = const XlsxWorkbookMetadataReader().read([1, 2, 3]);

    expect(result.worksheets, isEmpty);
    expect(result.warnings, isNotEmpty);
  });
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

class _FixedFormulaMetadataReader extends XlsxWorkbookMetadataReader {
  const _FixedFormulaMetadataReader(this.result);

  final XlsxWorkbookMetadataReadResult result;

  @override
  XlsxWorkbookMetadataReadResult read(List<int> bytes) => result;
}

class _FixedDateSystemMetadataReader extends XlsxWorkbookMetadataReader {
  const _FixedDateSystemMetadataReader({required this.date1904});

  final bool? date1904;

  @override
  XlsxWorkbookMetadataReadResult read(List<int> bytes) =>
      XlsxWorkbookMetadataReadResult(
        worksheets: const {
          'Roster': XlsxWorksheetMetadata(
            visibility: WorksheetVisibility.visible,
          ),
        },
        date1904: date1904,
      );
}
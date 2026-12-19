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
      ZipEncoder().encode(archive)!,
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
      ZipEncoder().encode(archive)!,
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

    final bytes = ZipEncoder().encode(archive)!;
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
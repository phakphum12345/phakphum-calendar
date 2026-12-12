import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_workbook_scanner.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  const adapter = GridRosterOcrTextInputAdapter();

  test('preserves empty OCR rows and delimited columns as source coordinates', () {
    final input = adapter.toParserInput(
      sourceFileName: 'roster-photo.png',
      recognizedText: '''Employee | 01/12/2569 |  | 03/12/2569

A Person | D |  | N
''',
    );

    final blankHeaderCell = input.cells.singleWhere(
      (cell) => cell.rowIndex == 0 && cell.columnIndex == 2,
    );
    final blankSpacerRow = input.cells.singleWhere(
      (cell) => cell.rowIndex == 1 && cell.columnIndex == 0,
    );
    final lastCell = input.cells.singleWhere(
      (cell) => cell.rowIndex == 2 && cell.columnIndex == 3,
    );

    expect(blankHeaderCell.text, isEmpty);
    expect(blankSpacerRow.text, isEmpty);
    expect(lastCell.a1, 'D3');
    expect(lastCell.text, 'N');
    expect(input.sourceLocationKind, RosterSourceLocationKind.ocrTextSequence);
  });

  test('carries PDF page identity without changing OCR text coordinates', () {
    final input = adapter.toParserInput(
      sourceFileName: 'multi-page-roster.pdf • Page 2',
      sourceUnitIndex: 1,
      sourcePageIndex: 1,
      sourcePageFingerprint: 'sha256:page-1',
      recognizedText: 'เวร | 01/12/2569 | 02/12/2569',
    );

    expect(input.sheetId, 1);
    expect(input.sourcePageIndex, 1);
    expect(input.sourcePageFingerprint, 'sha256:page-1');
    expect(input.cells.first.rowIndex, 0);
    expect(input.cells.first.columnIndex, 0);
    expect(input.cells.last.a1, 'C1');
  });


  test('carries PDF page identity without changing OCR text coordinates', () {
    final input = adapter.toParserInput(
      sourceFileName: 'multi-page-roster.pdf • Page 2',
      sourceUnitIndex: 1,
      sourcePageIndex: 1,
      sourcePageFingerprint: 'sha256:page-1',
      recognizedText: 'เวร | 01/12/2569 | 02/12/2569',
    );

    expect(input.sheetId, 1);
    expect(input.sourcePageIndex, 1);
    expect(input.sourcePageFingerprint, 'sha256:page-1');
    expect(input.cells.first.rowIndex, 0);
    expect(input.cells.first.columnIndex, 0);
    expect(input.cells.last.a1, 'C1');
  });

  test('routes multiple independent OCR sections through shared context discovery', () {
    final input = adapter.toParserInput(
      sourceFileName: 'multi-context-roster.png',
      recognizedText: '''เวรใหญ่ ประจำเดือน กรกฎาคม พ.ศ. 2569
เวร | พ | พฤ | ศ
วันที่ | 1 | 2 | 3
เวรเช้า | Employee A | Employee B | Employee C

GEN คลินิคพิเศษ ประจำเดือน กรกฎาคม พ.ศ. 2569
เวร | พ | พฤ | ศ
วันที่ | 1 | 2 | 3
เวรดึก | Employee D | Employee E | Employee F
''',
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(2));
    expect(report.sections.first.title, contains('เวรใหญ่'));
    expect(report.sections.last.title, contains('คลินิคพิเศษ'));
    expect(report.assignments, hasLength(6));
    expect(report.assignments.first.sourceLocation?.kind,
        RosterSourceLocationKind.ocrTextSequence);
    expect(report.assignments.first.sourceLocation?.rowIndex, 3);
    expect(report.assignments.first.sourceLocation?.columnIndex, 1);
    expect(report.assignments.last.workerName, 'Employee F');
    expect(report.assignments.last.sourceCell, 'OCR-TEXT:R9C4');
  });
}

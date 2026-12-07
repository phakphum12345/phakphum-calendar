import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/grid_range.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/sheet_cell.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/spreadsheet_snapshot.dart';
import 'package:phakphum_calendar/features/shift_parser/application/google_sheets_grid_roster_adapter.dart';

void main() {
  const adapter = GoogleSheetsGridRosterAdapter();

  test('scans every Google Sheets tab with stable source provenance', () {
    final snapshot = _snapshot();
    final report = adapter.scan(snapshot);

    expect(report.sourceSheetCount, 2);
    expect(report.sourceFingerprint, startsWith('sha256:'));
    expect(report.sections, hasLength(2));
    expect(report.assignments, hasLength(2));
    expect(report.sheetSummaries.map((item) => item.sheetId), [41, 73]);
    expect(report.assignments.map((item) => item.spreadsheetId).toSet(),
        {'google-sheet-123'});
    expect(report.assignments.map((item) => item.sheetId).toSet(), {41, 73});
    expect(report.assignments.map((item) => item.sourceCell), ['B3', 'B3']);
    expect(report.assignments.every((item) => item.sourceUrl != null), isTrue);
    expect(report.sections.map((item) => item.sourceSheetTitle).toSet(),
        {'เวรหลัก', 'คลินิก'});
  });

  test('fingerprint changes when source cell content changes', () {
    final first = adapter.scan(_snapshot());
    final changed = adapter.scan(_snapshot(firstWorker: 'นาย ข'));

    expect(changed.sourceFingerprint, isNot(first.sourceFingerprint));
  });

  test('preserves merged-cell coordinates and blank spacer cells', () {
    final report = adapter.scan(_snapshot());
    final section = report.sections.first;

    expect(
      section.sourceCells.singleWhere((cell) => cell.a1 == 'B1').isMerged,
      isTrue,
    );
    expect(
      section.sourceCells.singleWhere((cell) => cell.a1 == 'C1').text,
      isNull,
    );
    expect(
      section.sourceCells.singleWhere((cell) => cell.a1 == 'C3').formula,
      '=IF(FALSE, "", "")',
    );
    expect(
      section.sourceCells.map((cell) => cell.a1),
      containsAll(['A1', 'B1', 'C1', 'A2', 'B2', 'C2', 'A3', 'B3', 'C3']),
    );
  });
}

SpreadsheetSnapshot _snapshot({String firstWorker = 'นาย ก'}) {
  return SpreadsheetSnapshot(
    spreadsheetId: 'google-sheet-123',
    title: 'ตารางเวรทดสอบ',
    locale: 'th_TH',
    timeZone: 'Asia/Bangkok',
    sheets: [
      SpreadsheetSheetSnapshot(
        sheetId: 41,
        title: 'เวรหลัก',
        rowCount: 3,
        columnCount: 3,
        mergedRanges: const [
          SheetGridRange(
            sheetId: 41,
            startRowIndex: 0,
            endRowIndex: 1,
            startColumnIndex: 1,
            endColumnIndex: 3,
          ),
        ],
        cells: [
          const SheetCell(sheetId: 41, rowIndex: 0, columnIndex: 0, a1: 'A1',
              formattedValue: 'หน่วยงาน'),
          const SheetCell(sheetId: 41, rowIndex: 0, columnIndex: 1, a1: 'B1',
              formattedValue: 'เวรหลัก', isMerged: true, mergedAnchorA1: 'B1'),
          const SheetCell(sheetId: 41, rowIndex: 0, columnIndex: 2, a1: 'C1'),
          const SheetCell(sheetId: 41, rowIndex: 1, columnIndex: 0, a1: 'A2',
              formattedValue: 'วันที่'),
          const SheetCell(sheetId: 41, rowIndex: 1, columnIndex: 1, a1: 'B2',
              formattedValue: '01/11/2569'),
          const SheetCell(sheetId: 41, rowIndex: 1, columnIndex: 2, a1: 'C2',
              formattedValue: '02/11/2569'),
          SheetCell(sheetId: 41, rowIndex: 2, columnIndex: 0, a1: 'A3',
              formattedValue: 'เวรเช้า'),
          SheetCell(sheetId: 41, rowIndex: 2, columnIndex: 1, a1: 'B3',
              formattedValue: firstWorker),
          const SheetCell(sheetId: 41, rowIndex: 2, columnIndex: 2, a1: 'C3', formula: '=IF(FALSE, "", "")'),
        ],
      ),
      const SpreadsheetSheetSnapshot(
        sheetId: 73,
        title: 'คลินิก',
        rowCount: 3,
        columnCount: 3,
        mergedRanges: [],
        cells: [
          SheetCell(sheetId: 73, rowIndex: 0, columnIndex: 0, a1: 'A1',
              formattedValue: 'คลินิกพิเศษ'),
          SheetCell(sheetId: 73, rowIndex: 1, columnIndex: 0, a1: 'A2',
              formattedValue: 'วันที่'),
          SheetCell(sheetId: 73, rowIndex: 1, columnIndex: 1, a1: 'B2',
              formattedValue: '01/11/2569'),
          SheetCell(sheetId: 73, rowIndex: 1, columnIndex: 2, a1: 'C2',
              formattedValue: '02/11/2569'),
          SheetCell(sheetId: 73, rowIndex: 2, columnIndex: 0, a1: 'A3',
              formattedValue: 'คลินิก'),
          SheetCell(sheetId: 73, rowIndex: 2, columnIndex: 1, a1: 'B3',
              formattedValue: 'นาง ค'),
          SheetCell(sheetId: 73, rowIndex: 2, columnIndex: 2, a1: 'C3'),
        ],
      ),
    ],
  );
}

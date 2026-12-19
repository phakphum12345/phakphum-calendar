import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/grid_range.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/sheet_cell.dart';
import 'package:phakphum_calendar/features/google_sheets/domain/spreadsheet_snapshot.dart';
import 'package:phakphum_calendar/features/shift_parser/application/google_sheets_grid_roster_adapter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';

void main() {
  const adapter = GoogleSheetsGridRosterAdapter();

  test('scans every Google Sheets tab with stable source provenance', () {
    final snapshot = _snapshot();
    final report = adapter.scan(snapshot);

    expect(report.sourceSheetCount, 2);
    expect(report.sourceFingerprint, startsWith('sha256:'));
    expect(report.sections, hasLength(2));
    expect(report.regionCandidates, hasLength(2));
    expect(report.regionCandidates.map((region) => region.sheetId).toSet(), {41, 73});
    expect(report.assignments, hasLength(2));
    expect(report.sheetSummaries.map((item) => item.sheetId), [41, 73]);
    expect(
      report.sheetSummaries.first.mergedRanges.map((range) => range.rangeA1),
      ['B1:H1'],
    );
    expect(report.sheetSummaries.last.mergedRanges, isEmpty);
    expect(report.assignments.map((item) => item.spreadsheetId).toSet(),
        {'google-sheet-123'});
    expect(report.assignments.map((item) => item.sheetId).toSet(), {41, 73});
    expect(report.assignments.map((item) => item.sourceCell), ['B3', 'B3']);
    expect(report.assignments.every((item) => item.sourceUrl != null), isTrue);
    expect(report.sections.map((item) => item.sourceSheetTitle).toSet(),
        {'เวรหลัก', 'คลินิก'});
  });


  test('preserves Google Sheets merged ranges when worksheet parsing fails', () {
    final report = const GoogleSheetsGridRosterAdapter(
      sectionParser: _FailingMonthlyRosterSectionParser(),
    ).scan(_snapshot());

    expect(report.sections, isEmpty);
    expect(report.sheetSummaries.first.warningCount, 1);
    expect(
      report.sheetSummaries.first.mergedRanges.map((range) => range.rangeA1),
      ['B1:H1'],
    );
  });

  test('fingerprint changes when source cell content changes', () {
    final first = adapter.scan(_snapshot());
    final changed = adapter.scan(_snapshot(firstWorker: 'นาย ข'));

    expect(changed.sourceFingerprint, isNot(first.sourceFingerprint));
  });

  test('preserves hidden worksheet state and fingerprints visibility', () {
    final visible = adapter.scan(_snapshot());
    final hidden = adapter.scan(_snapshot(firstSheetHidden: true));

    expect(visible.sheetSummaries.first.hidden, isFalse);
    expect(hidden.sheetSummaries.first.hidden, isTrue);
    expect(hidden.sourceFingerprint, isNot(visible.sourceFingerprint));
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
      section.sourceCells.singleWhere((cell) => cell.a1 == 'H3').formula,
      '=IF(FALSE, "", "")',
    );
    expect(
      section.sourceCells.map((cell) => cell.a1),
      containsAll(['A1', 'B1', 'C1', 'A2', 'B2', 'H2', 'A3', 'B3', 'H3']),
    );
  });
}

SpreadsheetSnapshot _snapshot({
  String firstWorker = 'นาย ก',
  bool firstSheetHidden = false,
}) {
  return SpreadsheetSnapshot(
    spreadsheetId: 'google-sheet-123',
    title: 'ตารางเวรทดสอบ',
    locale: 'th_TH',
    timeZone: 'Asia/Bangkok',
    sheets: [
      _sheet(
        id: 41,
        title: 'เวรหลัก',
        shiftLabel: 'GEN',
        worker: firstWorker,
        merged: true,
        hidden: firstSheetHidden,
        includeFormula: true,
      ),
      _sheet(
        id: 73,
        title: 'คลินิก',
        shiftLabel: 'คลินิก',
        worker: 'นาง ค',
      ),
    ],
  );
}

SpreadsheetSheetSnapshot _sheet({
  required int id,
  required String title,
  required String shiftLabel,
  required String worker,
  bool merged = false,
  bool includeFormula = false,
  bool hidden = false,
}) {
  return SpreadsheetSheetSnapshot(
    sheetId: id,
    title: title,
    rowCount: 3,
    columnCount: 8,
    hidden: hidden,
    mergedRanges: merged
        ? [
            SheetGridRange(
              sheetId: id,
              startRowIndex: 0,
              endRowIndex: 1,
              startColumnIndex: 1,
              endColumnIndex: 8,
            ),
          ]
        : const [],
    cells: [
      SheetCell(
        sheetId: id,
        rowIndex: 0,
        columnIndex: 0,
        a1: 'A1',
        formattedValue:
            '$shiftLabel ประจำเดือน 1 พฤศจิกายน พ.ศ. 2569 - 7 พฤศจิกายน พ.ศ. 2569',
      ),
      SheetCell(
        sheetId: id,
        rowIndex: 0,
        columnIndex: 1,
        a1: 'B1',
        formattedValue: title,
        isMerged: merged,
        mergedAnchorA1: merged ? 'B1' : null,
      ),
      SheetCell(sheetId: id, rowIndex: 0, columnIndex: 2, a1: 'C1'),
      for (var column = 3; column < 8; column++)
        SheetCell(
          sheetId: id,
          rowIndex: 0,
          columnIndex: column,
          a1: _columnName(column),
        ),
      SheetCell(
        sheetId: id,
        rowIndex: 1,
        columnIndex: 0,
        a1: 'A2',
        formattedValue: 'วันที่',
      ),
      for (var day = 1; day <= 7; day++)
        SheetCell(
          sheetId: id,
          rowIndex: 1,
          columnIndex: day,
          a1: '${_columnName(day)}2',
          formattedValue: '$day',
        ),
      SheetCell(
        sheetId: id,
        rowIndex: 2,
        columnIndex: 0,
        a1: 'A3',
        formattedValue: shiftLabel,
      ),
      SheetCell(
        sheetId: id,
        rowIndex: 2,
        columnIndex: 1,
        a1: 'B3',
        formattedValue: worker,
      ),
      for (var column = 2; column < 8; column++)
        SheetCell(
          sheetId: id,
          rowIndex: 2,
          columnIndex: column,
          a1: '${_columnName(column)}3',
          formula: includeFormula && column == 7
              ? '=IF(FALSE, "", "")'
              : null,
        ),
    ],
  );
}

String _columnName(int zeroBasedColumn) {
  var value = zeroBasedColumn + 1;
  var result = '';
  while (value > 0) {
    final remainder = (value - 1) % 26;
    result = String.fromCharCode(65 + remainder) + result;
    value = (value - 1) ~/ 26;
  }
  return result;
}


class _FailingMonthlyRosterSectionParser extends MonthlyRosterSectionParser {
  const _FailingMonthlyRosterSectionParser();

  @override
  MonthlyRosterParseReport parse(ShiftParserInput input) {
    throw StateError('Synthetic worksheet parse failure.');
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_region_discovery.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/normalized_cell.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';

void main() {
  const discovery = RosterRegionDiscovery();

  test('keeps a single blank date column inside a region and records it', () {
    final regions = discovery.discover(_input([
      _cell(0, 0, 'แผนก A'), _cell(1, 0, 'วันที่'), _cell(1, 1, '1'),
      _cell(1, 3, '3'), _cell(2, 0, 'เวรเช้า'), _cell(2, 1, 'นาย ก'),
      _cell(2, 3, 'นาย ข'),
    ]));
    expect(regions, hasLength(1));
    expect(regions.single.startColumn, 0);
    expect(regions.single.endColumn, 3);
    expect(regions.single.blankColumnGaps, [2]);
    expect(regions.single.isAcceptedContext, isFalse);
  });

  test('proposes separate regions after a multi-column gap', () {
    final regions = discovery.discover(_input([
      _cell(0, 0, 'แผนก A'), _cell(1, 0, 'วันที่'), _cell(1, 1, '1'),
      _cell(1, 2, '2'), _cell(2, 0, 'เวรเช้า'), _cell(2, 1, 'นาย ก'),
      _cell(2, 2, 'นาย ข'), _cell(0, 6, 'แผนก B'), _cell(1, 6, 'วันที่'),
      _cell(1, 7, '1'), _cell(1, 8, '2'), _cell(2, 6, 'เวรบ่าย'),
      _cell(2, 7, 'นาย ค'), _cell(2, 8, 'นาย ง'),
    ]));
    expect(regions, hasLength(2));
    expect(regions[0].startColumn, 0);
    expect(regions[0].endColumn, 2);
    expect(regions[1].startColumn, 6);
    expect(regions[1].endColumn, 8);
    expect(regions.every((region) => region.requiresReview), isTrue);
  });

  test('retains source coordinates and reports multi-row separator evidence', () {
    final regions = discovery.discover(_input([
      _cell(0, 0, 'แผนก A'), _cell(1, 0, 'วันที่'), _cell(1, 1, '1'),
      _cell(1, 2, '2'), _cell(2, 0, 'เวรเช้า'), _cell(2, 1, 'นาย ก'),
      _cell(2, 2, 'นาย ข'), _cell(5, 0, 'แผนก B'), _cell(6, 0, 'วันที่'),
      _cell(6, 1, '1'), _cell(6, 2, '2'),
    ]));
    expect(regions, hasLength(2));
    expect(regions.first.endRow, 2);
    expect(regions.last.startRow, 5);
    expect(regions.first.blankRowGaps, [3, 4]);
    expect(regions.last.sourceCells.first.rowIndex, 5);
  });

  test('retains formula-empty and merged evidence', () {
    final input = ShiftParserInput(
      spreadsheetId: 'book', spreadsheetTitle: 'Roster', sheetId: 7,
      sheetTitle: 'Sheet A', timeZone: 'Asia/Bangkok',
      cells: [
        NormalizedCell(sheetId: 7, sheetTitle: 'Sheet A', a1: 'A1',
          rowIndex: 0, columnIndex: 0, formula: '=IF(A2="","",A2)'),
        NormalizedCell(sheetId: 7, sheetTitle: 'Sheet A', a1: 'B1',
          rowIndex: 0, columnIndex: 1, isMerged: true, mergedAnchorA1: 'A1'),
      ],
    );
    final regions = discovery.discover(input);
    expect(regions, hasLength(1));
    expect(regions.single.sourceCells, hasLength(2));
  });

  test('explicit region parsing preserves original coordinates and region identity', () {
    final source = _input([
      _cell(0, 0, 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569'),
      _cell(1, 0, 'เวร'),
      _cell(1, 1, 'จ'),
      _cell(1, 2, 'อ'),
      _cell(1, 3, 'พ'),
      _cell(2, 0, 'วันที่'),
      _cell(2, 1, '1'),
      _cell(2, 2, '2'),
      _cell(2, 3, '3'),
      _cell(3, 0, 'GEN'),
      _cell(3, 1, 'นาย ก'),
      _cell(3, 2, 'นาย ข'),
      _cell(3, 3, 'นาย ค'),
    ]);
    final candidate = discovery.discover(source).single;

    final parsed = const MonthlyRosterSectionParser().parse(
      ShiftParserInput(
        spreadsheetId: candidate.spreadsheetId,
        spreadsheetTitle: candidate.spreadsheetTitle,
        sheetId: candidate.sheetId,
        sheetTitle: candidate.sheetTitle,
        timeZone: candidate.timeZone,
        cells: candidate.sourceCells,
        sourceLocationKind: candidate.sourceLocationKind,
        sourceRegionId: candidate.id,
        sourceRegionStartRow: candidate.startRow,
        sourceRegionEndRow: candidate.endRow,
        sourceRegionStartColumn: candidate.startColumn,
        sourceRegionEndColumn: candidate.endColumn,
      ),
    );

    expect(parsed.sections, hasLength(1));
    final section = parsed.sections.single;
    expect(section.sourceRegionId, candidate.id);
    expect(section.sourceRegionStartRow, candidate.startRow);
    expect(section.sourceRegionEndRow, candidate.endRow);
    expect(section.sourceRegionStartColumn, candidate.startColumn);
    expect(section.sourceRegionEndColumn, candidate.endColumn);
    expect(
      section.sourceCells.map((cell) => (cell.rowIndex, cell.columnIndex)),
      containsAll(candidate.sourceCells.map((cell) => (cell.rowIndex, cell.columnIndex))),
    );
  });

  test('returns no candidate for a source with no evidence', () {
    expect(discovery.discover(_input([])), isEmpty);
  });
}

ShiftParserInput _input(List<NormalizedCell> cells) => ShiftParserInput(
  spreadsheetId: 'book', spreadsheetTitle: 'Roster', sheetId: 7,
  sheetTitle: 'Sheet A', timeZone: 'Asia/Bangkok', cells: cells,
);

NormalizedCell _cell(int row, int column, String value) => NormalizedCell(
  sheetId: 7, sheetTitle: 'Sheet A',
  a1: '${String.fromCharCode(65 + column)}${row + 1}',
  rowIndex: row, columnIndex: column, text: value, rawValue: value,
);

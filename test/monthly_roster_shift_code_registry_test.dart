import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/normalized_cell.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_code_registry.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('attaches source-backed code candidates to horizontal roster rows', () async {
    final registry = await const ShiftCodeRegistryLoader().load();
    final cells = <NormalizedCell>[
      _cell(0, 0, text: 'ประจำเดือน พฤศจิกายน 2569'),
      _cell(1, 0, text: 'วันที่'),
      for (var day = 1; day <= 7; day++)
        _cell(1, day, text: '$day', rawValue: day),
      _cell(2, 0, text: 'L'),
      _cell(2, 1, text: 'สมชาย'),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'ตารางเวร',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: cells,
    );

    final report = MonthlyRosterSectionParser(
      shiftCodeRegistry: registry,
    ).parse(input);
    final row = report.sections.single.rosterRows.single;

    expect(row.label, 'L');
    expect(row.codeLookup?.status, ShiftCodeLookupStatus.ambiguous);
    expect(row.codeLookup?.candidates, hasLength(2));
    expect(row.codeLookup?.needsReview, isTrue);
  });

  test('leaves legacy row parsing unchanged when no registry is injected', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'ตารางเวร',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        _cell(0, 0, text: 'ประจำเดือน พฤศจิกายน 2569'),
        _cell(1, 0, text: 'วันที่'),
        for (var day = 1; day <= 7; day++)
          _cell(1, day, text: '$day', rawValue: day),
        _cell(2, 0, text: 'L'),
        _cell(2, 1, text: 'สมชาย'),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections.single.rosterRows.single.label, 'L');
    expect(report.sections.single.rosterRows.single.codeLookup, isNull);
  });
}

NormalizedCell _cell(
  int row,
  int column, {
  String? text,
  Object? rawValue,
}) {
  return NormalizedCell(
    sheetId: 1,
    sheetTitle: 'พฤศจิกายน 2569',
    a1: 'A1',
    rowIndex: row,
    columnIndex: column,
    text: text,
    rawValue: rawValue,
  );
}

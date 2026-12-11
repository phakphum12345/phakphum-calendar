import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_conversion_diagnostics.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/normalized_cell.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';

void main() {
  test('blocks duplicate, missing, and out-of-order days in a complete month', () {
    final days = <Object?>[
      'วันที่',
      ...List<int>.generate(16, (index) => index + 1),
      30,
      ...List<int>.generate(13, (index) => index + 18),
    ];
    final input = _input(
      title: 'X-OPD 1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569',
      days: days,
      workers: ['P1 เช้า', ...List<String>.filled(30, 'นายสมชาย')],
    );

    final report = const MonthlyRosterSectionParser().parse(input);
    final section = report.sections.single;

    expect(report.hasBlockingDateAnomalies, isTrue);
    expect(section.dateAnomalies.map((item) => item.code), contains('duplicate_day'));
    expect(section.dateAnomalies.map((item) => item.code), contains('day_sequence_mismatch'));
    expect(section.dateAnomalies.map((item) => item.code), contains('missing_dates'));
    expect(report.warnings, isNotEmpty);

    final converted = const MonthlyRosterShiftAdapter()
        .parseForWorkersWithDiagnostics(
          report,
          targetNames: ['นายสมชาย'],
        );
    expect(converted.shifts, isEmpty);
    expect(converted.hasBlockingDateAnomalies, isTrue);

    final november = report.filtered(
      includesDate: (date) => date.year == 2026 && date.month == 11,
    );
    expect(november.sections, hasLength(1));
    expect(november.hasBlockingDateAnomalies, isTrue);

    final december = report.filtered(
      includesDate: (date) => date.year == 2026 && date.month == 12,
    );
    expect(december.sections, isEmpty);
  });

  test('blocks near-complete headers missing the first or last boundary date', () {
    final parser = const MonthlyRosterSectionParser();
    final missingFirst = parser.parse(
      _input(
        title: 'X-OPD 1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569',
        days: [
          'วันที่',
          ...List<int>.generate(29, (index) => index + 2),
        ],
        workers: ['P1 เช้า', ...List<String>.filled(29, 'นายสมชาย')],
      ),
    );
    final missingLast = parser.parse(
      _input(
        title: 'X-OPD 1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569',
        days: [
          'วันที่',
          ...List<int>.generate(29, (index) => index + 1),
        ],
        workers: ['P1 เช้า', ...List<String>.filled(29, 'นายสมชาย')],
      ),
    );

    expect(
      missingFirst.sections.single.dateAnomalies.map((item) => item.code),
      contains('missing_start_date'),
    );
    expect(
      missingLast.sections.single.dateAnomalies.map((item) => item.code),
      contains('missing_end_date'),
    );
    expect(missingFirst.hasBlockingDateAnomalies, isTrue);
    expect(missingLast.hasBlockingDateAnomalies, isTrue);
  });

  test('blocks fractional numeric date cells instead of truncating them', () {
    final report = const MonthlyRosterSectionParser().parse(
      _input(
        title: 'X-OPD 1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569',
        days: [
          'วันที่',
          1.5,
          ...List<int>.generate(29, (index) => index + 2),
        ],
        workers: ['P1 เช้า', ...List<String>.filled(30, 'นายสมชาย')],
      ),
    );

    final section = report.sections.single;
    expect(section.dateColumns.first.displayedDay, 2);
    expect(section.dateColumns.any((column) => column.columnIndex == 1), isFalse);
    expect(
      section.dateAnomalies.map((item) => item.code),
      contains('missing_start_date'),
    );

    final converted = const MonthlyRosterShiftAdapter()
        .parseForWorkersWithDiagnostics(
          report,
          targetNames: ['นายสมชาย'],
        );
    expect(converted.shifts, isEmpty);
    expect(converted.hasBlockingDateAnomalies, isTrue);
  });

  test('accepts integer-valued numeric date cells represented as doubles', () {
    final report = const MonthlyRosterSectionParser().parse(
      _input(
        title: 'X-OPD 1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569',
        days: [
          'วันที่',
          1.0,
          ...List<int>.generate(29, (index) => index + 2),
        ],
        workers: ['P1 เช้า', ...List<String>.filled(30, 'นายสมชาย')],
      ),
    );

    expect(report.sections.single.dateColumns, hasLength(30));
    expect(report.sections.single.dateColumns.first.date, DateTime(2026, 11, 1));
    expect(report.hasBlockingDateAnomalies, isFalse);
  });

  test(
    'blocks data under a missing date column without shifting it to a neighbor',
    () {
      final days = <Object?>[
        'วันที่',
        ...List<int>.generate(7, (index) => index + 16),
        null,
        ...List<int>.generate(8, (index) => index + 24),
        ...List<int>.generate(15, (index) => index + 1),
      ];
      final workers = <Object?>[
        'U.S.',
        ...List<Object?>.filled(31, 'STAFF'),
      ];
      workers[8] = 'STAFF_WITHOUT_DATE';

      final report = const MonthlyRosterSectionParser().parse(
        _input(
          title:
              'US คลินิคพิเศษ 16 กรกฎาคม พ.ศ. 2569 - 15 สิงหาคม พ.ศ. 2569',
          sheetTitle: '16 ธันวาคม พ.ศ. 2569 - 15 มกราคม พ.ศ. 2570',
          days: days,
          workers: workers,
          trailingRows: [
            [
              null,
              ...List<String>.generate(
                31,
                (index) => const ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'][index % 7],
              ),
            ],
          ],
        ),
      );

      final section = report.sections.single;
      final codes = section.dateAnomalies.map((item) => item.code).toSet();

      expect(codes, contains('missing_dates'));
      expect(codes, contains('unmapped_assignment_column'));
      expect(
        report.warnings.any((warning) => warning.contains('ไม่ทับซ้อน')),
        isTrue,
      );
      expect(
        section.dateAnomalies.any(
          (item) => item.columnIndex == 8 && item.rowIndex == 2,
        ),
        isTrue,
      );
      expect(
        section.dateColumns.any((column) => column.columnIndex == 8),
        isFalse,
      );
      expect(section.assignments.any((item) => item.sourceCell == 'I3'), isFalse);
      expect(report.hasBlockingDateAnomalies, isTrue);

      final converted = const MonthlyRosterShiftAdapter()
          .parseForWorkersWithDiagnostics(
            report,
            targetNames: ['STAFF', 'STAFF_WITHOUT_DATE'],
          );
      expect(converted.shifts, isEmpty);
      expect(converted.hasBlockingDateAnomalies, isTrue);
    },
  );

  test(
    'keeps section period evidence and warns when it differs from the worksheet title',
    () {
      final report = const MonthlyRosterSectionParser().parse(
        _input(
          title:
              'US คลินิคพิเศษ 16 กรกฎาคม พ.ศ. 2569 - 15 สิงหาคม พ.ศ. 2569',
          sheetTitle: '16 ธันวาคม พ.ศ. 2569 - 15 มกราคม พ.ศ. 2570',
          days: [
            'วันที่',
            ...List<int>.generate(16, (index) => index + 16),
            ...List<int>.generate(15, (index) => index + 1),
          ],
          workers: ['U.S.', ...List<String>.filled(31, 'STAFF')],
        ),
      );

      final section = report.sections.single;
      expect(section.startDate, DateTime(2026, 7, 16));
      expect(section.endDate, DateTime(2026, 8, 15));
      expect(report.warnings.any((warning) => warning.contains('ไม่ทับซ้อน')), isTrue);
      expect(report.hasBlockingDateAnomalies, isFalse);
    },
  );

  test('allows repeated day numbers when a two-month period contains both dates', () {
    final days = <Object?>[
      'วันที่',
      ...List<int>.generate(30, (index) => index + 1),
      ...List<int>.generate(31, (index) => index + 1),
    ];
    final input = _input(
      title: 'ตารางหลัก 1 พฤศจิกายน 2569 - 31 ธันวาคม 2569',
      days: days,
      workers: ['P1 เช้า', ...List<String>.filled(61, 'นายสมชาย')],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.hasBlockingDateAnomalies, isFalse);
    expect(report.sections.single.dateColumns, hasLength(61));
    expect(report.sections.single.dateColumns[30].date, DateTime(2026, 12, 1));
    expect(
      const MonthlyRosterShiftAdapter().parseForWorkers(
        report,
        targetNames: ['นายสมชาย'],
        shiftTemplates: const [
          ShiftTemplate(
            id: 'template-p1',
            code: 'UP1',
            name: 'P1 เช้า',
            shortName: 'P1 เช้า',
            startTime: Duration(hours: 8),
            endTime: Duration(hours: 16),
            color: 0xff123456,
            workingHours: 8,
          ),
        ],
      ),
      isNotEmpty,
    );
  });
}

ShiftParserInput _input({
  required String title,
  required List<Object?> days,
  required List<Object?> workers,
  String sheetTitle = 'ตารางเวร',
  List<List<Object?>> trailingRows = const [],
}) {
  return ShiftParserInput(
    spreadsheetId: 'test-book',
    spreadsheetTitle: 'Roster',
    sheetId: 10,
    sheetTitle: sheetTitle,
    timeZone: 'Asia/Bangkok',
    cells: [
      ..._row(0, [title]),
      ..._row(1, days),
      ..._row(2, workers),
      for (var index = 0; index < trailingRows.length; index++)
        ..._row(index + 3, trailingRows[index]),
    ],
  );
}

List<NormalizedCell> _row(int rowIndex, List<Object?> values) {
  return [
    for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
      if (values[columnIndex] != null)
        NormalizedCell(
          sheetId: 10,
          sheetTitle: 'ตารางเวร',
          a1: '',
          rowIndex: rowIndex,
          columnIndex: columnIndex,
          text: values[columnIndex] is String
              ? values[columnIndex] as String
              : null,
          rawValue: values[columnIndex],
        ),
  ];
}

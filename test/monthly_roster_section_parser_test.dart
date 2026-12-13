import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/normalized_cell.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_code_registry.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_layout_profile.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/models/shift.dart';

void main() {
  test('preserves image provenance when filtering and appending shifts', () {
    final imageProvenance = RosterImageProvenance(
      sourceFileName: 'roster.png',
      originalFingerprint: 'sha256:original',
      croppedFingerprint: 'sha256:cropped',
      originalWidth: 1600,
      originalHeight: 1200,
      croppedWidth: 800,
      croppedHeight: 600,
      cropRectInOriginalImage: null,
    );
    final report = MonthlyRosterParseReport(
      sections: const [],
      warnings: const [],
      sourceFingerprint: 'sha256:cropped',
      imageProvenance: imageProvenance,
    );

    expect(report.filtered().imageProvenance, same(imageProvenance));

    final appended = report.appendShift(
      Shift(
        code: 'D',
        rowLabel: 'เวรเช้า',
        assignedName: 'Employee A',
        start: DateTime(2026, 11, 1, 8),
        end: DateTime(2026, 11, 1, 16),
        sheetTitle: 'OCR',
        cell: 'OCR-TEXT:R1C1',
        category: ShiftCategory.own,
      ),
    );

    expect(appended.imageProvenance, same(imageProvenance));
  });

  test('discovers monthly blocks and keeps section and row labels dynamic', () {
    final cells = <NormalizedCell>[
      ..._row(0, ['เวรใหญ่ ประจำเดือน กรกฎาคม พ.ศ. 2569']),
      ..._row(1, ['เวร', 'พ', 'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ']),
      ..._row(2, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
      ..._row(3, ['MRI', 'ก', 'ข', null, null, null, null, null]),
      ..._row(4, ['MRI', 'ง', null, null, null, null, null, null]),
      ..._row(6, ['GEN คลินิคพิเศษ ประจำเดือน กรกฎาคม พ.ศ. 2569']),
      ..._row(7, ['เวร', 'พ', 'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ']),
      ..._row(8, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
      ..._row(9, ['คลินิก A', 'ค', null, null, null, null, null, null]),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1666384927,
      sheetTitle: 'ตารางเวรรายเดือน',
      timeZone: 'Asia/Bangkok',
      cells: cells,
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.warnings, isEmpty);
    expect(report.sections, hasLength(2));
    expect(report.sections.first.title, contains('เวรใหญ่'));
    expect(report.sections.last.title, contains('คลินิคพิเศษ'));
    expect(report.assignments, hasLength(4));
    expect(report.assignments.first.rowLabel, 'MRI');
    expect(report.assignments.first.date, DateTime(2026, 7, 1));
    expect(
      report.sections.first.assignments.map((item) => item.rowIndex).toSet(),
      containsAll(<int>{3, 4}),
    );
    expect(report.assignments.last.rowLabel, 'คลินิก A');
    expect(report.assignments.last.sourceCell, 'B10');
    expect(report.assignments.last.sourceLocation?.kind, RosterSourceLocationKind.originalGridCell);
  });

  test('preserves row 33 เวรเช้า14 ชั้น across a 16th-to-15th schedule block', () {
    const workers = <Object?>[
      'Employee A',
      'Employee B',
      'Employee B',
      'Employee C',
      'Employee B',
      null,
      null,
      'Employee A',
      'Employee D',
      'Employee A',
      'Employee E',
      'Employee F',
      null,
      null,
      'Employee G',
      'Employee A',
      'Employee H',
      'Employee I',
      'Employee A',
      null,
      null,
      null,
      'Employee J',
      'Employee A',
      null,
      'Employee A',
      null,
      null,
      'Employee K',
      'Employee A',
    ];
    expect(workers, hasLength(30));
    final days = [
      ...List<int>.generate(15, (index) => index + 16),
      ...List<int>.generate(15, (index) => index + 1),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'ตารางเวร',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(1, [
          '',
          ...List<String>.generate(30, (index) => [
            'จันทร์',
            'อังคาร',
            'พุธ',
            'พฤหัสบดี',
            'ศุกร์',
            'เสาร์',
            'อาทิตย์',
          ][index % 7]),
        ]),
        ..._row(2, ['วันที่', ...days]),
        ..._row(3, ['ประจำเดือน 16 พฤศจิกายน พ.ศ. 2569 - 15 ธันวาคม พ.ศ. 2569']),
        ..._row(32, ['เวรเช้า14 ชั้น', ...workers]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);
    final rowAssignments = report.assignments
        .where((assignment) => assignment.rowIndex == 32)
        .toList();
    final shifts = const MonthlyRosterShiftAdapter().parseForWorkers(
      report,
      targetNames: const ['Employee A'],
    );

    expect(report.warnings, isEmpty);
    expect(report.sections, hasLength(1));
    expect(report.sections.single.startDate, DateTime(2026, 11, 16));
    expect(report.sections.single.endDate, DateTime(2026, 12, 15));
    expect(report.sections.single.rosterRows.single.label, 'เวรเช้า14 ชั้น');
    expect(rowAssignments, hasLength(20));
    expect(rowAssignments.first.date, DateTime(2026, 11, 16));
    expect(rowAssignments.first.sourceCell, 'B33');
    expect(rowAssignments.last.date, DateTime(2026, 12, 15));
    expect(rowAssignments.last.sourceCell, 'AE33');
    expect(
      report.sections.single.rosterRows.single.label,
      'เวรเช้า14 ชั้น',
      reason: 'The original shift label must remain available without a global alias.',
    );
    expect(shifts, isEmpty);
  });

  test('rebuilds assignments and revalidates an explicit date correction', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'November 2026',
      timeZone: 'Asia/Bangkok',
      sourceRegionId: 'region-horizontal',
      sourceRegionStartRow: 0,
      sourceRegionEndRow: 2,
      sourceRegionStartColumn: 0,
      sourceRegionEndColumn: 7,
      cells: [
        ..._row(0, ['GEN 1 พฤศจิกายน 2569 - 7 พฤศจิกายน 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 5, 7]),
        ..._row(2, ['GEN', 'ก', null, null, null, null, 'ข', 'ค']),
      ],
    );
    const parser = MonthlyRosterSectionParser();
    final parsed = parser.parse(input);
    final original = parsed.sections.single;

    expect(original.dateAnomalies, isNotEmpty);
    expect(original.hasBlockingDateAnomalies, isTrue);
    expect(original.assignments, hasLength(3));
    expect(
      original.assignments
          .singleWhere((item) => item.workerName == 'ข')
          .date,
      DateTime(2026, 11, 6),
      reason: 'Positional alignment is review-only while the section is blocked.',
    );
    expect(original.sourceCells, isNotEmpty);
    expect(original.sourceRegionId, 'region-horizontal');
    expect(original.sourceRegionStartRow, 0);
    expect(original.sourceRegionEndColumn, 7);
    expect(original.startDate, DateTime(2026, 11, 1));
    expect(original.endDate, DateTime(2026, 11, 7));
    expect(
      original.dateAnomalies.any((anomaly) => anomaly.columnIndex == 6),
      isTrue,
    );

    final corrected = parser.correctDateColumns(
      section: original,
      correctedDatesByColumn: {6: DateTime(2026, 11, 6)},
    );

    expect(corrected.dateAnomalies, isEmpty);
    expect(corrected.sourceRegionId, 'region-horizontal');
    expect(corrected.sourceRegionStartRow, 0);
    expect(corrected.sourceRegionEndColumn, 7);
    expect(corrected.dateColumns, hasLength(7));
    expect(corrected.assignments, hasLength(3));
    expect(
      corrected.assignments.singleWhere((item) => item.workerName == 'ข').date,
      DateTime(2026, 11, 6),
    );
    expect(
      corrected.assignments.singleWhere((item) => item.workerName == 'ข').sourceCell,
      'G3',
    );
  });

  test('supports repeated explicit corrections against the rebuilt source grid', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'November 2026',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN 1 พฤศจิกายน 2569 - 8 พฤศจิกายน 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 5, 7, 7]),
        ..._row(2, ['GEN', 'ก', null, null, null, null, 'ข', 'ค', 'ง']),
      ],
    );
    const parser = MonthlyRosterSectionParser();
    final original = parser.parse(input).sections.single;

    final firstCorrection = parser.correctDateColumns(
      section: original,
      correctedDatesByColumn: {6: DateTime(2026, 11, 6)},
    );
    expect(firstCorrection.dateAnomalies, isNotEmpty);
    expect(firstCorrection.sourceCells, isNotEmpty);

    final secondCorrection = parser.correctDateColumns(
      section: firstCorrection,
      correctedDatesByColumn: {8: DateTime(2026, 11, 8)},
    );

    expect(secondCorrection.dateAnomalies, isEmpty);
    expect(secondCorrection.dateColumns, hasLength(8));
    expect(
      secondCorrection.assignments
          .singleWhere((item) => item.workerName == 'ง')
          .date,
      DateTime(2026, 11, 8),
    );
    expect(
      secondCorrection.sourceCells.any(
        (cell) =>
            cell.rowIndex == secondCorrection.headerRowIndex &&
            cell.columnIndex == 8 &&
            cell.rawValue == DateTime(2026, 11, 8),
      ),
      isTrue,
    );
  });

  test('rejects an explicit date correction outside the section period', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'November 2026',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN 1 พฤศจิกายน 2569 - 7 พฤศจิกายน 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 5, 7]),
        ..._row(2, ['GEN', 'ก', null, null, null, null, 'ข', 'ค']),
      ],
    );
    const parser = MonthlyRosterSectionParser();
    final section = parser.parse(input).sections.single;

    expect(
      () => parser.correctDateColumns(
        section: section,
        correctedDatesByColumn: {6: DateTime(2026, 11, 8)},
      ),
      throwsArgumentError,
    );
  });

  test('does not apply a date correction without a source header column', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'November 2026',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN 1 พฤศจิกายน 2569 - 7 พฤศจิกายน 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 5, 7]),
        ..._row(2, ['GEN', 'ก', null, null, null, 'ข', null, 'ค']),
      ],
    );
    const parser = MonthlyRosterSectionParser();
    final section = parser.parse(input).sections.single;

    expect(
      () => parser.correctDateColumns(
        section: section,
        correctedDatesByColumn: {99: DateTime(2026, 11, 6)},
      ),
      throwsArgumentError,
    );
  });

  test('supports two departments across a six-month date block', () {
    final dates = List<DateTime>.generate(
      181,
      (index) => DateTime(2026, 11, 1).add(Duration(days: index)),
    );
    final secondDepartmentWorkers = List<Object?>.filled(dates.length, null)
      ..[0] = 'นาง ค';
    final firstDepartmentWorkers = List<Object?>.filled(dates.length, null)
      ..[0] = 'นาย ก'
      ..[180] = 'นาย ข';
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'ตารางเวรหลายแผนก',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [
          'เวรใหญ่ อายุรกรรม ประจำเดือน 1 พฤศจิกายน พ.ศ. 2569 - 30 เมษายน พ.ศ. 2570',
        ]),
        ..._row(1, ['วันที่', ...dates]),
        ..._row(2, ['เวรเช้า', ...firstDepartmentWorkers]),
        ..._row(4, [
          'คลินิกพิเศษ กุมารเวช ประจำเดือน 1 พฤศจิกายน พ.ศ. 2569 - 30 เมษายน พ.ศ. 2570',
        ]),
        ..._row(5, ['วันที่', ...dates]),
        ..._row(6, ['คลินิก', ...secondDepartmentWorkers]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.warnings, isEmpty);
    expect(report.sections, hasLength(2));
    expect(report.sections[0].title, contains('อายุรกรรม'));
    expect(report.sections[1].title, contains('กุมารเวช'));
    expect(report.sections[0].dateColumns, hasLength(181));
    expect(report.sections[1].dateColumns, hasLength(181));
    expect(report.sections[0].startDate, DateTime(2026, 11, 1));
    expect(report.sections[0].endDate, DateTime(2027, 4, 30));
    expect(report.sections[1].startDate, DateTime(2026, 11, 1));
    expect(report.sections[1].endDate, DateTime(2027, 4, 30));
    expect(report.assignments, hasLength(3));
    expect(report.assignments.map((item) => item.workerName), [
      'นาย ก',
      'นาย ข',
      'นาง ค',
    ]);
    expect(report.assignments[1].date, DateTime(2027, 4, 30));
  });

  test('does not require fixed names for exten or future sections', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'รายเดือน',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['Exten ใหม่ ประจำเดือน สิงหาคม พ.ศ. 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['พื้นที่ A', 'บุคลากร A']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections.single.title, startsWith('Exten ใหม่'));
    expect(report.assignments.single.rowLabel, 'พื้นที่ A');
    expect(report.assignments.single.workerName, 'บุคลากร A');
    expect(report.assignments.single.date, DateTime(2026, 8, 1));
  });

  test('keeps the exact cross-month range declared by the roster', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: '16 ส.ค. - 15 ก.ย. 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวร 16 สิงหาคม 2569 - 15 กันยายน 2569']),
        ..._row(1, ['วันที่', 16, 17, 18, 19, 20, 21, 22]),
        ..._row(2, ['พื้นที่ A', 'บุคลากร A']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.dateRanges, hasLength(1));
    expect(report.dateRanges.single.start, DateTime(2026, 8, 16));
    expect(report.dateRanges.single.end, DateTime(2026, 9, 15));
  });

  test('uses the explicit GEN section range instead of the unit number', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [
          'GEN คลินิคพิเศษ ภปร. 4 พฤศจิกายน พ.ศ. 2569 '
          '(1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569)',
        ]),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['GEN', 'บุคลากร A']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.startDate, DateTime(2026, 11, 1));
    expect(report.sections.single.endDate, DateTime(2026, 11, 30));
    expect(report.assignments.single.date, DateTime(2026, 11, 1));
    expect(report.assignments.single.workerName, 'บุคลากร A');
  });

  test('does not fall back to the sheet month when a compact explicit range is invalid', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'กุมภาพันธ์ 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN 31-31 กุมภาพันธ์ 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['GEN', 'บุคลากร A']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.assignments, isEmpty);
    expect(report.sections.single.dateAnomalies.single.code, 'unresolved_period');
    expect(report.sections.single.startDate, isNull);
    expect(report.sections.single.endDate, isNull);
    expect(report.warnings.single, contains('ไม่ใช้เดือนจากชื่อชีตแทน'));
  });

  test('does not use worksheet month when a section declares conflicting ranges', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [
          'GEN ประจำเดือน พฤศจิกายน 2569 '
          '(1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569) '
          '(1 ธันวาคม 2569 - 31 ธันวาคม 2569)',
        ]),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['GEN', 'บุคลากร A']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.assignments, isEmpty);
    expect(
      report.sections.single.dateAnomalies.single.code,
      'unresolved_period',
    );
    expect(report.sections.single.startDate, isNull);
    expect(report.sections.single.endDate, isNull);
    expect(report.warnings, hasLength(1));
    expect(report.warnings.single, contains('ไม่ใช้เดือนจากชื่อชีตแทน'));
  });

  test('blocks malformed X-OPD dates without blocking a valid section', () {
    final portableDays = [
      ...List<int>.generate(15, (index) => index + 16),
      ...List<int>.generate(15, (index) => index + 1),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['PORTABLE 16 พฤศจิกายน 2569 - 15 ธันวาคม 2569']),
        ..._row(1, ['วันที่', ...portableDays]),
        ..._row(2, ['ER', ...List<String>.filled(30, 'นาย ก')]),
        ..._row(4, [
          'X-OPD ประจำเดือน พฤศจิกายน พ.ศ. 2569 '
          '(1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569)',
        ]),
        ..._row(5, [
          'วันที่',
          ...List<int>.generate(16, (index) => index + 1),
          30,
          ...List<int>.generate(8, (index) => index + 18),
          null,
          ...List<int>.generate(4, (index) => index + 27),
        ]),
        ..._row(6, ['X-OPD', ...List<String>.filled(30, 'นาย ข')]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);
    final portable = report.sections.singleWhere(
      (section) => section.title.startsWith('PORTABLE'),
    );
    final xopd = report.sections.singleWhere(
      (section) => section.title.startsWith('X-OPD'),
    );

    expect(portable.dateAnomalies, isEmpty);
    expect(portable.dateColumns, hasLength(30));
    expect(xopd.dateAnomalies.map((item) => item.code), contains('duplicate_day'));
    expect(xopd.dateAnomalies.map((item) => item.code), contains('missing_dates'));
    final missingMessages = xopd.dateAnomalies
        .where((item) => item.code == 'missing_dates')
        .map((item) => item.message)
        .join(' ');
    expect(missingMessages, contains('17/11/2026'));
    expect(xopd.dateAnomalies, isNotEmpty);
    // Only the first 17 columns resolve within the declared November
    // period. Once day 30 appears before days 18–25, the parser must not
    // guess dates for the remaining out-of-order columns.
    expect(xopd.dateColumns, hasLength(17));
    expect(xopd.assignments, hasLength(17));
    expect(xopd.dateColumns.last.columnIndex, 17);
    expect(xopd.assignments.last.sourceCell, 'R7');
    // The parser reports the malformed tail as unresolved dates rather than
    // inventing a sequence-mismatch classification.
    expect(xopd.dateAnomalies.map((item) => item.code), contains('unresolved_date'));
    expect(missingMessages, contains('17/11/2026'));
    expect(missingMessages, contains('18/11/2026'));
    expect(missingMessages, contains('26/11/2026'));
    expect(missingMessages, contains('29/11/2026'));
    // The source grid is retained even when invalid later columns are blocked.
    expect(xopd.sourceCells.any((cell) => cell.a1 == 'AE6' && cell.rawValue == 30), isTrue);

    final shifts = const MonthlyRosterShiftAdapter().parseForWorkers(
      report,
      targetNames: ['นาย ก', 'นาย ข'],
    );
    expect(
      shifts,
      isEmpty,
      reason: 'ER and X-OPD must not receive invented global shift times.',
    );
    expect(portable.assignments, hasLength(30));
    expect(portable.assignments.every((item) => item.rowLabel == 'ER'), isTrue);
    expect(xopd.assignments.every((item) => item.rowLabel == 'X-OPD'), isTrue);
  });

  test('preserves a blank weekday header column beside its numeric day cell', () {
    final weekdayHeaders = <Object?>[
      'วันที่',
      'อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส',
      'อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส',
      'อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส',
      'อา', 'จ', 'อ', 'พ', null, 'ศ', 'ส', 'อา', 'จ',
    ];
    final xopdDays = <Object?>[
      'เวร',
      ...List<int>.generate(16, (index) => index + 1),
      30,
      ...List<int>.generate(8, (index) => index + 18),
      26,
      27, 28, 29, 30,
    ];
    expect(weekdayHeaders, hasLength(31));
    expect(xopdDays, hasLength(31));

    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [
          'X-OPD ประจำเดือน พฤศจิกายน พ.ศ. 2569 '
          '(1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569)',
        ]),
        ..._rowIncludingBlanks(1, weekdayHeaders),
        ..._row(2, xopdDays),
        ..._row(3, ['X-OPD', ...List<String>.filled(30, 'นาย ข')]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);
    final xopd = report.sections.single;

    expect(xopd.dateAnomalies.map((item) => item.code), contains('duplicate_day'));
    expect(xopd.dateAnomalies.map((item) => item.code), contains('missing_dates'));
    // Every numeric day remains independently mapped to its original column.
    // The duplicate 30 and missing 17 are reported as anomalies; the blank
    // weekday label does not erase numeric day 26 or shift later assignments.
    expect(xopd.dateColumns, hasLength(30));
    expect(xopd.assignments, hasLength(30));
    expect(
      xopd.dateColumns
          .singleWhere((column) => column.columnIndex == 26)
          .date,
      DateTime(2026, 11, 26),
    );
    expect(
      xopd.assignments
          .singleWhere((assignment) => assignment.date == DateTime(2026, 11, 26))
          .sourceCell,
      'AA4',
    );
    // The weekday cell is blank at AA2, but numeric day 26 remains at AA3.
    // Both coordinates and the final day 30 at AE3 survive unchanged.
    expect(
      xopd.sourceCells.any((cell) => cell.a1 == 'AA2' && cell.rawValue == null),
      isTrue,
    );
    expect(
      xopd.sourceCells.any((cell) => cell.a1 == 'AA3' && cell.rawValue == 26),
      isTrue,
    );
    expect(
      xopd.sourceCells.any((cell) => cell.a1 == 'AE3' && cell.rawValue == 30),
      isTrue,
    );
  });

  test('generates independent section dates before populating worker names', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวรหลัก 16 พฤศจิกายน 2569 - 15 ธันวาคม 2569']),
        ..._row(1, ['วันที่', 16, 17, 18, 19, 20, 21, 22]),
        ..._row(2, ['เวรเช้า', 'นาย ก', null, null, null, null, null, null]),
        ..._row(4, ['MRI ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(5, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(6, ['MRI', 'นาย ข', null, null, null, null, null, null]),
      ],
    );
    const parser = MonthlyRosterSectionParser();

    final dateStructure = parser.generateDateStructure(input);

    expect(dateStructure.sections, hasLength(2));
    expect(dateStructure.assignments, isEmpty);
    expect(dateStructure.sections[0].dateColumns.first.date,
        DateTime(2026, 11, 16));
    expect(dateStructure.sections[1].dateColumns.first.date,
        DateTime(2026, 11, 1));
    expect(dateStructure.sections[0].rosterRows.single.label, 'เวรเช้า');
    expect(dateStructure.sections[1].rosterRows.single.label, 'MRI');

    final populated = parser.populateAssignments(input, dateStructure);

    expect(populated.assignments, hasLength(2));
    expect(populated.assignments[0].workerName, 'นาย ก');
    expect(populated.assignments[0].date, DateTime(2026, 11, 16));
    expect(populated.assignments[1].workerName, 'นาย ข');
    expect(populated.assignments[1].date, DateTime(2026, 11, 1));
  });

  test('resolves every column across a declared month boundary', () {
    final days = <Object?>[
      'วันที่',
      ...List<int>.generate(15, (index) => index + 16),
      ...List<int>.generate(15, (index) => index + 1),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวรหลัก 16 พฤศจิกายน 2569 - 15 ธันวาคม 2569']),
        ..._row(1, days),
        ..._row(2, ['เวรเช้า', 'นาย ก']),
      ],
    );

    final structure = const MonthlyRosterSectionParser()
        .generateDateStructure(input);

    expect(structure.sections.single.dateColumns, hasLength(30));
    expect(structure.sections.single.dateColumns.first.date,
        DateTime(2026, 11, 16));
    expect(structure.sections.single.dateColumns[14].date,
        DateTime(2026, 11, 30));
    expect(structure.sections.single.dateColumns[15].date,
        DateTime(2026, 12, 1));
    expect(structure.sections.single.dateColumns.last.date,
        DateTime(2026, 12, 15));
  });

  test('resolves Excel DateTime header cells to their exact cross-month dates', () {
    final dates = <DateTime>[
      for (var day = 16; day <= 30; day++) DateTime(2026, 11, day),
      for (var day = 1; day <= 15; day++) DateTime(2026, 12, day),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวร 16 พฤศจิกายน 2569 - 15 ธันวาคม 2569']),
        ..._row(1, ['วันที่', ...dates]),
        ..._row(2, ['ER', ...List<String>.filled(30, 'นาย ก')]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);
    final section = report.sections.single;

    expect(section.dateColumns, hasLength(30));
    expect(section.dateColumns.first.date, DateTime(2026, 11, 16));
    expect(section.dateColumns[14].date, DateTime(2026, 11, 30));
    expect(section.dateColumns[15].date, DateTime(2026, 12, 1));
    expect(section.dateColumns.last.date, DateTime(2026, 12, 15));
    expect(section.dateAnomalies, isEmpty);
  });

  test('blocks Excel DateTime header cells outside the declared date range', () {
    final dates = <DateTime>[
      for (var day = 16; day <= 30; day++) DateTime(2026, 11, day),
      for (var day = 1; day <= 15; day++) DateTime(2026, 12, day),
    ]..[15] = DateTime(2025, 12, 1);
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวร 16 พฤศจิกายน 2569 - 15 ธันวาคม 2569']),
        ..._row(1, ['วันที่', ...dates]),
        ..._row(2, ['ER', ...List<String>.filled(30, 'นาย ก')]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);
    final section = report.sections.single;

    expect(section.dateAnomalies.map((item) => item.code), contains('missing_dates'));
    expect(section.hasBlockingDateAnomalies, isTrue);
  });



  test(
    'keeps a blank US Clinic date column unassigned and flags source period conflict',
    () {
      const sectionTitle =
          'US คลินิคพิเศษ ภปร. 4 ประจำเดือน มิถุนายน-กรกฎาคม พ.ศ. 2569 '
          '(16 กรกฎาคม 2569 - 15 สิงหาคม 2569 )';
      final weekdayHeader = <Object?>[
        'เวร',
        'พ', 'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ',
        'พ', 'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ', 'พ',
        'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ', 'พ', 'พฤ',
        'ศ', 'ส', 'อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ',
      ];
      final dateHeader = <Object?>[
        'วันที่',
        ...List<int>.generate(7, (index) => index + 16),
        null,
        ...List<int>.generate(8, (index) => index + 24),
        ...List<int>.generate(15, (index) => index + 1),
      ];
      expect(weekdayHeader, hasLength(32));
      expect(dateHeader, hasLength(32));

      final cells = <NormalizedCell>[
        ..._rowIncludingBlanks(55, [null, sectionTitle]),
        ..._rowIncludingBlanks(56, weekdayHeader),
        ..._rowIncludingBlanks(57, dateHeader),
        for (var rowIndex = 58; rowIndex <= 60; rowIndex++)
          ..._rowIncludingBlanks(rowIndex, [
            'U.S.',
            ...List<Object?>.generate(31, (columnIndex) {
              if (columnIndex == 6) return 'STAFF_022_$rowIndex';
              if (columnIndex == 7) return 'STAFF_023_$rowIndex';
              if (columnIndex == 8) return 'STAFF_024_$rowIndex';
              return null;
            }),
          ]),
      ];
      final report = const MonthlyRosterSectionParser().parse(
        ShiftParserInput(
          spreadsheetId: 'source-workbook',
          spreadsheetTitle: 'Roster',
          sheetId: 7,
          sheetTitle: '16 ธค 69 - 15 มค 70',
          timeZone: 'Asia/Bangkok',
          cells: cells,
        ),
      );
      final section = report.sections.singleWhere(
        (item) => item.title.contains('US คลินิคพิเศษ'),
      );

      expect(section.startDate, DateTime(2026, 7, 16));
      expect(section.endDate, DateTime(2026, 8, 15));
      expect(
        report.warnings.any(
          (warning) => warning.contains('ไม่ทับซ้อนกับช่วงวันที่ของชีต'),
        ),
        isTrue,
      );
      expect(section.hasBlockingDateAnomalies, isTrue);
      expect(
        section.dateAnomalies.any(
          (item) => item.code == 'missing_dates',
        ),
        isTrue,
      );
      expect(
        section.dateColumns.any(
          (column) => column.date == DateTime(2026, 7, 23),
        ),
        isFalse,
      );
      expect(
        section.sourceCells.any(
          (cell) => cell.a1 == 'I58' && cell.rawValue == null,
        ),
        isTrue,
      );
      for (final row in [59, 60, 61]) {
        expect(
          section.sourceCells.any(
            (cell) => cell.a1 == 'I$row' && cell.rawValue != null,
          ),
          isTrue,
          reason: 'The unassigned source values in I$row must remain traceable.',
        );
      }
      expect(
        section.assignments.any(
          (assignment) =>
              ['I59', 'I60', 'I61'].contains(assignment.sourceCell),
        ),
        isFalse,
        reason: 'A blank date header must never shift its assignments to day 24.',
      );
      expect(
        section.assignments
            .where((assignment) => assignment.date == DateTime(2026, 7, 24))
            .map((assignment) => assignment.sourceCell)
            .toSet(),
        {'J59', 'J60', 'J61'},
      );
      expect(
        section.assignments
            .where((assignment) => assignment.date == DateTime(2026, 7, 24))
            .every((assignment) => assignment.workerName.startsWith('STAFF_024_')),
        isTrue,
      );
    },
  );

  test('uses a single-month tab title for multiple ordered split sections', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวรหลัก']),
        ..._row(1, ['วันที่', ...List<int>.generate(15, (i) => i + 1)]),
        ..._row(2, ['เวรเช้า', 'นาย ก']),
        ..._row(4, ['เวรเสริม']),
        ..._row(5, ['วันที่', ...List<int>.generate(15, (i) => i + 16)]),
        ..._row(6, ['เวรบ่าย', 'นาย ข']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.warnings, isEmpty);
    expect(report.sections, hasLength(2));
    expect(report.assignments, hasLength(2));
    expect(report.assignments.map((item) => item.date), [
      DateTime(2026, 11, 1),
      DateTime(2026, 11, 16),
    ]);
    expect(report.assignments.map((item) => item.workerName), ['นาย ก', 'นาย ข']);
  });

  test('does not infer a single-month tab for a split section that wraps months', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวรหลัก']),
        ..._row(1, [
          'วันที่',
          ...List<int>.generate(15, (i) => i + 16),
          ...List<int>.generate(15, (i) => i + 1),
        ]),
        ..._row(2, ['เวรเช้า', 'นาย ก']),
        ..._row(4, ['เวรเสริม']),
        ..._row(5, ['วันที่', ...List<int>.generate(15, (i) => i + 16)]),
        ..._row(6, ['เวรบ่าย', 'นาย ข']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.title, 'เวรเสริม');
    expect(report.assignments.single.workerName, 'นาย ข');
    expect(report.assignments.single.date, DateTime(2026, 11, 16));
    expect(report.warnings, hasLength(1));
    expect(report.warnings.single, contains('ไม่ใช้เดือนจากชื่อชีตแทน'));
  });

  test('does not borrow the tab month for an undated section in a multi-section sheet', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวรหลัก']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['เวรเช้า', 'นาย ก', null, null, null, null, null, null]),
        ..._row(4, ['MRI ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(5, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(6, ['MRI', 'นาย ข', null, null, null, null, null, null]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.title, contains('MRI'));
    expect(report.assignments.single.workerName, 'นาย ข');
    expect(report.warnings, hasLength(1));
    expect(report.warnings.single, contains('ไม่ใช้เดือนจากชื่อชีตแทน'));
  });

  test('filters assignments by query, section, and selected month', () {
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'เวรใหญ่',
          headerRowIndex: 0,
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'เวรใหญ่',
              rowLabel: 'ER',
              rowIndex: 1,
              workerName: 'สมชาย',
              date: DateTime(2026, 7, 1),
              sourceCell: 'B2',
            ),
            MonthlyRosterAssignment(
              sectionTitle: 'เวรใหญ่',
              rowLabel: 'CT',
              rowIndex: 2,
              workerName: 'สมหญิง',
              date: DateTime(2026, 8, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
    );

    final filtered = report.filtered(
      query: 'สมชาย',
      sectionTitle: 'เวรใหญ่',
      includesDate: (date) => date.month == 7,
    );

    expect(filtered.sections, hasLength(1));
    expect(filtered.assignments, hasLength(1));
    expect(filtered.assignments.single.workerName, 'สมชาย');
    expect(filtered.assignments.single.date.month, 7);
  });

  test('creates a source-neutral monthly report from imported shifts', () {
    final report = MonthlyRosterParseReport.fromShifts([
      Shift(
        code: 'CUSTOM',
        rowLabel: 'รายการ A',
        assignedName: '',
        start: DateTime(2026, 9, 4, 8),
        end: DateTime(2026, 9, 4, 16),
        sheetTitle: 'ไฟล์ที่นำเข้า',
        cell: 'B2',
        category: ShiftCategory.own,
      ),
    ]);

    expect(report.sections.single.title, 'ไฟล์ที่นำเข้า');
    expect(report.assignments.single.rowLabel, 'รายการ A');
    expect(report.assignments.single.workerName, isEmpty);
    expect(report.assignments.single.date, DateTime(2026, 9, 4));
    expect(report.dateRanges.single.start, DateTime(2026, 9, 4));
    expect(report.dateRanges.single.end, DateTime(2026, 9, 4));
  });

  test('appends a confirmed camera entry to the monthly report', () {
    const empty = MonthlyRosterParseReport(sections: [], warnings: []);
    final report = empty.appendShift(
      Shift(
        code: 'MANUAL',
        rowLabel: 'รายการจากกล้อง',
        assignedName: '',
        start: DateTime(2026, 9, 5, 9),
        end: DateTime(2026, 9, 5, 12),
        sheetTitle: 'ต้นฉบับ: กล้อง',
        cell: 'ผู้ใช้กำหนด',
        category: ShiftCategory.own,
      ),
    );

    expect(report.sections.single.title, 'ต้นฉบับ: กล้อง');
    expect(report.assignments.single.rowLabel, 'รายการจากกล้อง');
  });
  test('does not infer GEN afternoon from an unlabeled continuation row', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'คลินิกพิเศษ',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN คลินิกพิเศษ ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['GEN', 'บุคลากรเช้า']),
        ..._row(3, [null, 'บุคลากรบ่าย']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(
      report.sections.single.rosterRows.map((row) => row.label),
      ['GEN'],
    );
    expect(report.assignments, hasLength(1));
    expect(report.assignments.single.workerName, 'บุคลากรเช้า');
    expect(
      report.warnings.any((warning) => warning.contains('ไม่มีป้ายชื่อเวร')),
      isTrue,
    );
    expect(
      const MonthlyRosterShiftAdapter().parseForWorkers(
        report,
        targetNames: ['บุคลากรบ่าย'],
      ),
      isEmpty,
    );
  });

  test('converts monthly roster assignments to calendar shifts for the selected worker', () {
    final labels = <String>[
      'P1 เช้า',
      'P2 ดึก',
      'GEN',
      'ER',
      'CT',
      '14ชั้น',
      'CTIPD บ่าย',
    ];
    final assignments = [
      for (var index = 0; index < labels.length; index++)
        MonthlyRosterAssignment(
          sectionTitle: 'ตารางเวรเดือนสิงหาคม 2569',
          rowLabel: labels[index],
          rowIndex: index + 3,
          workerName: 'นายสมชาย ใจดี',
          date: DateTime(2026, 8, index + 1),
          sourceCell: 'B${index + 4}',
        ),
      MonthlyRosterAssignment(
        sectionTitle: 'ตารางเวรเดือนสิงหาคม 2569',
        rowLabel: 'P3 เช้า',
        rowIndex: 20,
        workerName: 'นางสมหญิง',
        date: DateTime(2026, 8, 20),
        sourceCell: 'U21',
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'ตารางเวรเดือนสิงหาคม 2569',
          headerRowIndex: 1,
          assignments: assignments,
          startDate: DateTime(2026, 8, 1),
          endDate: DateTime(2026, 8, 31),
        ),
      ],
      warnings: const [],
    );

    final shifts = const MonthlyRosterShiftAdapter().parseForWorkers(
      report,
      targetNames: ['สมชาย', 'ใจดี'],
    );

    expect(
      shifts,
      isEmpty,
      reason: 'Source shift labels must not be translated into global aliases or times.',
    );
    expect(
      report.assignments
          .where((item) => item.workerName == 'นายสมชาย ใจดี')
          .map((item) => item.rowLabel)
          .toList(),
      labels,
    );
  });


  test('discovers vertical dates before populating assignments and preserves provenance', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 77,
      sheetTitle: 'ตารางแนวตั้ง',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า', 'เวรบ่าย']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(2, [1, 'นาย ก', 'นาย ข']),
        ..._row(3, [2, 'นาย ค', null]),
        ..._row(4, [3, null, 'นาย ง']),
        ..._row(5, [4, 'นาย จ', null]),
        ..._row(6, [5, null, null]),
        ..._row(7, [6, null, null]),
        ..._row(8, [7, 'นาย ฉ', 'นาย ช']),
      ],
    );
    const parser = MonthlyRosterSectionParser();

    final structure = parser.generateDateStructure(input);
    expect(structure.sections, hasLength(1));
    expect(structure.assignments, isEmpty);
    final section = structure.sections.single;
    expect(section.orientation, RosterGridOrientation.datesDownRows);
    expect(section.dateColumns, hasLength(7));
    expect(section.dateColumns.first.rowIndex, 2);
    expect(section.dateColumns.first.date, DateTime(2026, 11, 1));
    expect(section.rosterRows.map((row) => row.columnIndex), [1, 2]);
    expect(section.sourceCells, isNotEmpty);

    final populated = parser.populateAssignments(input, structure);
    expect(populated.assignments, hasLength(7));
    expect(populated.assignments.first.sourceCell, 'B3');
    expect(populated.assignments.first.columnIndex, 1);
    expect(populated.assignments.first.rowIndex, 2);
    expect(populated.assignments.first.sourceLocation?.kind, RosterSourceLocationKind.originalGridCell);
    expect(populated.assignments.first.rowLabel, 'เวรเช้า');
    expect(populated.assignments.first.date, DateTime(2026, 11, 1));
    expect(populated.warnings, isEmpty);
  });

  test('discovers a short vertical roster when the worksheet has a local period heading', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 86,
      sheetTitle: 'Roster tab',
      timeZone: 'Asia/Bangkok',
      sourceRegionId: 'region-vertical',
      sourceRegionStartRow: 0,
      sourceRegionEndRow: 8,
      sourceRegionStartColumn: 0,
      sourceRegionEndColumn: 1,
      cells: [
        ..._row(0, [null, 'เวรเช้า']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(2, [1, 'นาย ก']),
        ..._row(3, [2, 'นาย ข']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(report.sections.single.dateColumns, hasLength(2));
    expect(report.sections.single.dateColumns.first.date, DateTime(2026, 11, 1));
    expect(report.sections.single.dateColumns.last.date, DateTime(2026, 11, 2));
    expect(report.assignments, hasLength(2));
    expect(report.assignments.first.sourceCell, 'B3');
    expect(report.assignments.last.sourceCell, 'B4');
    expect(report.warnings, isEmpty);
  });

  test('uses an explicit date-axis label for a short vertical roster with a month tab', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 88,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['Date', 'เวรเช้า']),
        ..._row(1, [1, 'นาย ก']),
        ..._row(2, [2, 'นาย ข']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.orientation, RosterGridOrientation.datesDownRows);
    expect(report.sections.single.dateColumns, hasLength(2));
    expect(report.assignments, hasLength(2));
    expect(report.assignments.first.date, DateTime(2026, 11, 1));
    expect(report.assignments.last.date, DateTime(2026, 11, 2));
  });

  test('does not interpret a short numeric ID column as dates from the sheet title alone', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 87,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['รหัส', 'ชื่อบุคลากร']),
        ..._row(1, [1, 'นาย ก']),
        ..._row(2, [2, 'นาย ข']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, isEmpty);
    expect(report.assignments, isEmpty);
  });

  test('propagates merged vertical header labels without changing source provenance', () {
    final cells = <NormalizedCell>[
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'B1',
        rowIndex: 0,
        columnIndex: 1,
        text: 'เวรเช้า',
        isMerged: true,
        mergedAnchorA1: 'B1',
      ),
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'C1',
        rowIndex: 0,
        columnIndex: 2,
        isMerged: true,
        mergedAnchorA1: 'B1',
      ),
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'A2',
        rowIndex: 1,
        columnIndex: 0,
        text: 'ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      ),
      for (var day = 1; day <= 7; day++) ...[
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'X-OPD',
          a1: 'A${day + 2}',
          rowIndex: day + 1,
          columnIndex: 0,
          rawValue: day,
        ),
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'X-OPD',
          a1: 'B${day + 2}',
          rowIndex: day + 1,
          columnIndex: 1,
          text: 'นาย A$day',
        ),
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'X-OPD',
          a1: 'C${day + 2}',
          rowIndex: day + 1,
          columnIndex: 2,
          text: 'นาย B$day',
        ),
      ],
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'X-OPD',
      timeZone: 'Asia/Bangkok',
      cells: cells,
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(14));
    expect(report.assignments.map((item) => item.rowLabel).toSet(), {'เวรเช้า'});
    expect(report.assignments.first.sourceCell, 'B3');
    expect(report.assignments[1].sourceCell, 'C3');
    expect(report.sections.single.sourceCells, containsAll(cells));
    expect(
      report.sections.single.sourceCells
          .singleWhere((cell) => cell.a1 == 'C1')
          .text,
      isNull,
      reason: 'The parser must not mutate the original merged child cell.',
    );
  });

  test('composes nested merged vertical headers and retains every source row', () {
    final cells = <NormalizedCell>[
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'B1',
        rowIndex: 0,
        columnIndex: 1,
        text: 'หน่วยบริการ',
        isMerged: true,
        mergedAnchorA1: 'B1',
      ),
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'C1',
        rowIndex: 0,
        columnIndex: 2,
        isMerged: true,
        mergedAnchorA1: 'B1',
      ),
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'B2',
        rowIndex: 1,
        columnIndex: 1,
        text: 'เช้า',
      ),
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'C2',
        rowIndex: 1,
        columnIndex: 2,
        text: 'บ่าย',
      ),
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'X-OPD',
        a1: 'A3',
        rowIndex: 2,
        columnIndex: 0,
        text: 'ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      ),
      for (var day = 1; day <= 7; day++) ...[
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'X-OPD',
          a1: 'A${day + 3}',
          rowIndex: day + 2,
          columnIndex: 0,
          rawValue: day,
        ),
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'X-OPD',
          a1: 'B${day + 3}',
          rowIndex: day + 2,
          columnIndex: 1,
          text: 'บุคลากรเช้า $day',
        ),
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'X-OPD',
          a1: 'C${day + 3}',
          rowIndex: day + 2,
          columnIndex: 2,
          text: 'บุคลากรบ่าย $day',
        ),
      ],
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'X-OPD',
      timeZone: 'Asia/Bangkok',
      cells: cells,
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(14));
    expect(
      report.assignments.map((item) => item.rowLabel).toSet(),
      {'หน่วยบริการ / เช้า', 'หน่วยบริการ / บ่าย'},
    );
    expect(report.assignments.first.sourceCell, 'B4');
    expect(report.assignments[1].sourceCell, 'C4');
    expect(report.sections.single.sourceCells, containsAll(cells));
    expect(
      report.sections.single.sourceCells
          .singleWhere((cell) => cell.a1 == 'C1')
          .text,
      isNull,
      reason: 'Header composition must not rewrite merged source cells.',
    );
    expect(report.warnings, isEmpty);
  });

  test('keeps side-by-side vertical sections bound to their nearest header side', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 83,
      sheetTitle: 'Side by side',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า', null, null, null, 'เวรบ่าย']),
        ..._row(1, [
          'ประจำเดือน พฤศจิกายน พ.ศ. 2569',
          null,
          null,
          null,
          null,
          'ประจำเดือน ธันวาคม พ.ศ. 2569',
        ]),
        for (var day = 1; day <= 7; day++)
          ..._row(day + 1, [
            null,
            'บุคลากร A$day',
            day,
            null,
            null,
            'บุคลากร B$day',
            day,
          ]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(2));
    expect(report.assignments, hasLength(14));
    expect(report.warnings, isEmpty);
    expect(
      report.sections.map((section) => section.orientation).toSet(),
      {RosterGridOrientation.datesDownRows},
    );
    expect(report.sections[0].rowLabels, ['เวรเช้า']);
    expect(report.sections[1].rowLabels, ['เวรบ่าย']);
    expect(report.sections[0].assignments.first.sourceCell, 'B3');
    expect(report.sections[1].assignments.first.sourceCell, 'F3');
  });

  test('resolves explicit DateTime, Thai Buddhist Era and Gregorian date cells', () {
    final dateValues = <Object?>[
      DateTime(2026, 11, 1),
      '02/11/2569',
      '2026-11-03',
      '4 พฤศจิกายน 2569',
      '05/11/2026',
      DateTime(2026, 11, 6),
      '07/11/2569',
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 80,
      sheetTitle: 'Explicit dates',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า']),
        ..._row(1, ['วันที่']),
        for (var index = 0; index < dateValues.length; index++)
          ..._row(index + 2, [dateValues[index], 'นาย ${index + 1}']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.startDate, DateTime(2026, 11, 1));
    expect(report.sections.single.endDate, DateTime(2026, 11, 7));
    expect(report.assignments, hasLength(7));
    expect(report.sections.single.dateAnomalies, isEmpty);
  });

  test('forwards the shift-code registry into vertical section discovery', () {
    final registry = ShiftCodeRegistry.fromJsonString('''
      {
        "schemaVersion": 1,
        "registryVersion": "test",
        "status": "test",
        "normalizationPolicy": "exact",
        "sources": [
          {"id": "test-source", "name": "Test", "url": "https://example.invalid", "formats": ["xlsx"], "evidence": "test fixture"}
        ],
        "entries": [
          {
            "id": "morning-duty",
            "code": "เวรเช้า",
            "category": "own",
            "displayName": "เวรเช้า",
            "locale": "th",
            "meaning": "Morning duty",
            "sourceIds": ["test-source"],
            "contextual": true,
            "requiresLocalConfirmation": true
          }
        ]
      }
    ''');
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 77,
      sheetTitle: 'Vertical registry',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        for (var day = 1; day <= 7; day++)
          ..._row(day + 1, [day, 'นาย ก']),
      ],
    );

    final report = MonthlyRosterSectionParser(
      shiftCodeRegistry: registry,
    ).parse(input);

    expect(report.sections, hasLength(1));
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(
      report.sections.single.rosterRows.single.codeLookup?.status,
      ShiftCodeLookupStatus.confirmationRequired,
    );
  });

  test('keeps horizontal and vertical sections separate in one worksheet', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 78,
      sheetTitle: 'Mixed',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(2, [1, 'นาย ก']),
        ..._row(3, [2, 'นาย ข']),
        ..._row(4, [3, 'นาย ค']),
        ..._row(5, [4, 'นาย ง']),
        ..._row(6, [5, 'นาย จ']),
        ..._row(7, [6, 'นาย ฉ']),
        ..._row(8, [7, 'นาย ช']),
        ..._row(10, ['เวรบ่าย ประจำเดือน ธันวาคม พ.ศ. 2569']),
        ..._row(11, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(12, ['เวรบ่าย', 'นาย ซ', null, null, null, null, null, null]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(2));
    expect(
      report.sections.map((section) => section.orientation).toSet(),
      containsAll({
        RosterGridOrientation.datesDownRows,
        RosterGridOrientation.datesAcrossColumns,
      }),
    );
    expect(report.assignments, hasLength(8));
    expect(report.warnings, isEmpty);
  });

  test('reports missing, duplicate and out-of-order dates in vertical grids', () {
    final nearCompleteDays = <int>[
      ...List<int>.generate(16, (index) => index + 1),
      ...List<int>.generate(13, (index) => index + 18),
    ];
    final nearComplete = const MonthlyRosterSectionParser().parse(
      ShiftParserInput(
        spreadsheetId: 'spreadsheet',
        spreadsheetTitle: 'Roster',
        sheetId: 81,
        sheetTitle: 'พฤศจิกายน 2569',
        timeZone: 'Asia/Bangkok',
        cells: [
          ..._row(0, [null, 'เวรเช้า']),
          ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
          for (var index = 0; index < nearCompleteDays.length; index++)
            ..._row(index + 2, [nearCompleteDays[index], 'นาย ก']),
        ],
      ),
    );
    expect(
      nearComplete.sections.single.dateAnomalies
          .where((anomaly) => anomaly.code == 'missing_dates')
          .any((anomaly) => anomaly.message.contains('2026-11-17')),
      isTrue,
    );

    for (final scenario in [
      (days: [1, 2, 2, 3, 4, 5, 6], code: 'duplicate_date'),
      (days: [1, 2, 4, 3, 5, 6, 7], code: 'out_of_order'),
    ]) {
      final report = const MonthlyRosterSectionParser().parse(
        ShiftParserInput(
          spreadsheetId: 'spreadsheet',
          spreadsheetTitle: 'Roster',
          sheetId: 82,
          sheetTitle: 'พฤศจิกายน 2569',
          timeZone: 'Asia/Bangkok',
          cells: [
            ..._row(0, [null, 'เวรเช้า']),
            ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
            for (var index = 0; index < scenario.days.length; index++)
              ..._row(index + 2, [scenario.days[index], 'นาย ก']),
          ],
        ),
      );
      expect(
        report.sections.single.dateAnomalies.map((anomaly) => anomaly.code),
        contains(scenario.code),
      );
      expect(report.sections.single.hasBlockingDateAnomalies, isTrue);
    }
  });

  test('reparses a section using an explicit reviewer-selected orientation', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 84,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า', 'เวรบ่าย']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        for (var day = 1; day <= 7; day++)
          ..._row(day + 1, [day, 'นาย A$day', 'นาย B$day']),
      ],
    );
    const parser = MonthlyRosterSectionParser();

    final vertical = parser.parseWithOrientation(
      input,
      RosterGridOrientation.datesDownRows,
    );
    final horizontal = parser.parseWithOrientation(
      input,
      RosterGridOrientation.datesAcrossColumns,
    );

    expect(vertical.sections, hasLength(1));
    expect(
      vertical.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(vertical.regionCandidates, hasLength(1));
    expect(vertical.regionCandidates.single.sheetId, input.sheetId);
    expect(vertical.assignments, hasLength(14));
    expect(horizontal.sections, isEmpty);
    expect(horizontal.warnings, isNotEmpty);
  });


  test('does not guess when vertical assignment headers are equally near on both sides', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Ambiguous',
      sheetId: 84,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['เวรเช้า', null, 'เวรบ่าย']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        for (var day = 1; day <= 7; day++)
          ..._row(day + 1, ['นาย A$day', day, 'นาย B$day']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, isEmpty);
    expect(
      report.warnings.any((warning) => warning.contains('ไม่สามารถระบุด้าน')),
      isTrue,
    );
  });

  test('corrects a vertical date row against the retained source grid', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 79,
      sheetTitle: 'พฤศจิกายน 2569',
      timeZone: 'Asia/Bangkok',
      sourceRegionId: 'region-vertical',
      sourceRegionStartRow: 0,
      sourceRegionEndRow: 8,
      sourceRegionStartColumn: 0,
      sourceRegionEndColumn: 1,
      cells: [
        ..._row(0, [null, 'เวรเช้า']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        ..._row(2, [1, 'นาย ก']),
        ..._row(3, [2, 'นาย ข']),
        ..._row(4, [2, 'นาย ค']),
        ..._row(5, [4, 'นาย ง']),
        ..._row(6, [5, 'นาย จ']),
        ..._row(7, [6, 'นาย ฉ']),
        ..._row(8, [7, 'นาย ช']),
      ],
    );
    const parser = MonthlyRosterSectionParser();
    final section = parser.parse(input).sections.single;

    expect(section.orientation, RosterGridOrientation.datesDownRows);
    expect(section.dateAnomalies, isNotEmpty);
    final corrected = parser.correctDateRows(
      section: section,
      correctedDatesByRow: {4: DateTime(2026, 11, 3)},
    );

    expect(corrected.dateAnomalies, isEmpty);
    expect(corrected.sourceRegionId, 'region-vertical');
    expect(corrected.sourceRegionStartRow, 0);
    expect(corrected.sourceRegionEndColumn, 1);
    expect(corrected.assignments, hasLength(7));
    expect(
      corrected.assignments.singleWhere((item) => item.workerName == 'นาย ค').date,
      DateTime(2026, 11, 3),
    );
    expect(
      corrected.assignments.singleWhere((item) => item.workerName == 'นาย ค').sourceCell,
      'B5',
    );
  });

  test('stale layout profile remains advisory and auto discovery still parses', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 1,
      sheetTitle: 'ตารางเวร',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['หน่วยงานใหม่ ประจำเดือน สิงหาคม พ.ศ. 2569']),
        ..._row(1, ['วันที่', 1, 2, 3, 4, 5, 6, 7]),
        ..._row(2, ['เวรเช้า', 'ก', null, null, null, null, null, null]),
      ],
    );
    const staleProfile = RosterLayoutProfile(
      profileId: 'old-profile',
      profileName: 'Old workbook layout',
      dateHeaderRows: [99],
      nameColumns: [99],
      shiftLabelColumns: [99],
      dataStartRow: 99,
      dataEndRow: 120,
    );

    final report = MonthlyRosterSectionParser(
      layoutProfile: staleProfile,
    ).parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.headerRowIndex, 1);
    expect(report.sections.single.rosterRows.single.label, 'เวรเช้า');
    expect(report.assignments, hasLength(1));
    expect(report.assignments.single.workerName, 'ก');
    expect(report.assignments.single.date, DateTime(2026, 8, 1));
    expect(report.warnings, isNotEmpty);
  });

  test('normalizes explicit vertical ISO and DateTime Buddhist Era dates', () {
    final sourceDates = <Object?>[
      '2569-11-01',
      '2569-11-02',
      DateTime(2569, 11, 3),
      DateTime(2569, 11, 4),
      DateTime(2569, 11, 5),
      DateTime(2569, 11, 6),
      DateTime(2569, 11, 7),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 85,
      sheetTitle: 'Vertical Buddhist Era',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, [null, 'เวรเช้า']),
        ..._row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
        for (var index = 0; index < sourceDates.length; index++)
          ..._row(index + 2, [sourceDates[index], 'นาย ก$index']),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.orientation, RosterGridOrientation.datesDownRows);
    expect(report.sections.single.dateAnomalies, isEmpty);
    expect(
      report.sections.single.dateColumns.map((column) => column.date),
      [for (var day = 1; day <= 7; day++) DateTime(2026, 11, day)],
    );
    expect(report.assignments, hasLength(7));
    expect(report.assignments.first.date, DateTime(2026, 11, 1));
    expect(report.assignments.last.date, DateTime(2026, 11, 7));
  });

  test('normalizes explicit horizontal ISO and DateTime Buddhist Era dates', () {
    final sourceDates = <Object?>[
      '2569-11-01',
      '2569-11-02',
      DateTime(2569, 11, 3),
      DateTime(2569, 11, 4),
      DateTime(2569, 11, 5),
      DateTime(2569, 11, 6),
      DateTime(2569, 11, 7),
    ];
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 86,
      sheetTitle: 'Horizontal Buddhist Era',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN 1 พฤศจิกายน พ.ศ. 2569 - 7 พฤศจิกายน พ.ศ. 2569']),
        ..._row(1, ['วันที่', ...sourceDates]),
        ..._row(2, ['เวรเช้า', ...List<String>.filled(7, 'นาย ก')]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.sections.single.dateAnomalies, isEmpty);
    expect(
      report.sections.single.dateColumns.map((column) => column.date),
      [for (var day = 1; day <= 7; day++) DateTime(2026, 11, day)],
    );
    expect(report.assignments, hasLength(7));
    expect(report.assignments.first.date, DateTime(2026, 11, 1));
    expect(report.assignments.last.date, DateTime(2026, 11, 7));
  });

  test('does not infer GEN afternoon from an unlabeled row with worker data', () {
    final input = ShiftParserInput(
      spreadsheetId: 'spreadsheet',
      spreadsheetTitle: 'Roster',
      sheetId: 91,
      sheetTitle: 'December 2569',
      timeZone: 'Asia/Bangkok',
      cells: [
        ..._row(0, ['GEN ประจำเดือน ธันวาคม พ.ศ. 2569']),
        ..._row(1, ['วันที่', ...List<int>.generate(31, (index) => index + 1)]),
        ..._row(2, ['GEN', 'ผู้ปฏิบัติงาน A']),
        ..._row(3, [
          null,
          ...List<Object?>.filled(8, null),
          'ผู้ปฏิบัติงาน B',
        ]),
      ],
    );

    final report = const MonthlyRosterSectionParser().parse(input);

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(1));
    expect(report.assignments.single.rowLabel, 'GEN');
    expect(report.assignments.single.workerName, 'ผู้ปฏิบัติงาน A');
    expect(report.assignments.single.date, DateTime(2026, 12, 1));
    expect(report.assignments.single.sourceCell, 'B3');
    expect(
      report.warnings.any(
        (warning) =>
            warning.contains('แถว 4') &&
            warning.contains('ไม่มีป้ายชื่อเวร'),
      ),
      isTrue,
    );
    expect(
      report.sections.single.sourceCells.any(
        (cell) => cell.a1 == 'J4' && cell.text == 'ผู้ปฏิบัติงาน B',
      ),
      isTrue,
      reason: 'The unlabeled row must remain in source evidence for review.',
    );
  });

}

String _a1Cell(int rowIndex, int columnIndex) {
  var columnNumber = columnIndex + 1;
  var columnLabel = '';
  while (columnNumber > 0) {
    final remainder = (columnNumber - 1) % 26;
    columnLabel = String.fromCharCode(65 + remainder) + columnLabel;
    columnNumber = (columnNumber - 1) ~/ 26;
  }
  return '$columnLabel${rowIndex + 1}';
}

List<NormalizedCell> _rowIncludingBlanks(
  int rowIndex,
  List<Object?> values,
) {
  return [
    for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
      NormalizedCell(
        sheetId: 1,
        sheetTitle: 'Sheet',
        a1: _a1Cell(rowIndex, columnIndex),
        rowIndex: rowIndex,
        columnIndex: columnIndex,
        text: values[columnIndex] is String
            ? values[columnIndex] as String
            : null,
        rawValue: values[columnIndex],
      ),
  ];
}

List<NormalizedCell> _row(int rowIndex, List<Object?> values) {
  return [
    for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
      if (values[columnIndex] != null)
        NormalizedCell(
          sheetId: 1,
          sheetTitle: 'Sheet',
          a1: _a1Cell(rowIndex, columnIndex),
          rowIndex: rowIndex,
          columnIndex: columnIndex,
          text: values[columnIndex] is String
              ? values[columnIndex] as String
              : null,
          rawValue: values[columnIndex],
        ),
  ];



}

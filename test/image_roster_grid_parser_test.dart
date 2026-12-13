import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/image_roster_grid_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  const parser = ImageRosterGridParser();

  test('parses Thai Buddhist date headers and keeps source shift codes', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:fixture',
      sourceSheetTitle: 'ภาพตารางเวร',
      recognizedText: '''
พนักงาน | 01/12/2569 | 02/12/2569
สมชาย | ช | RD?
ภาคภูมิ | บ | OFF
''',
    );

    expect(report.sections, hasLength(1));
    expect(report.assignments, hasLength(4));
    expect(report.assignments[0].workerName, 'สมชาย');
    expect(report.assignments[0].rowLabel, 'ช');
    expect(report.assignments[0].date, DateTime(2026, 12, 1));
    expect(report.assignments[0].sourceCell, 'OCR-TEXT:R2C2');
    expect(report.assignments[0].sourceLocation?.kind, RosterSourceLocationKind.ocrTextSequence);
    expect(report.assignments[0].sourceLocation?.rowIndex, 1);
    expect(report.assignments[0].sourceLocation?.columnIndex, 1);
    expect(report.assignments[1].rowLabel, 'RD?');
    expect(report.assignments[1].sourceCell, 'OCR-TEXT:R2C3');
    expect(report.warnings, isNotEmpty);
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesAcrossColumns,
    );
  });

  test('supports ISO date headers and tab-separated OCR text', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:fixture-2',
      sourceSheetTitle: 'Roster crop',
      recognizedText: 'Employee\t2026-12-01\t2026-12-02\nA Person\tN\tOFF',
    );

    expect(report.assignments, hasLength(2));
    expect(report.assignments.last.date, DateTime(2026, 12, 2));
    expect(report.assignments.last.rowLabel, 'OFF');
  });

  test('warns when horizontal OCR date columns are out of chronological order', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:horizontal-out-of-order',
      sourceSheetTitle: 'Horizontal crop',
      recognizedText: '''
Employee | 02/12/2569 | 01/12/2569
A Person | N | OFF
''',
    );

    expect(report.assignments, hasLength(2));
    expect(report.assignments.map((item) => item.date), [
      DateTime(2026, 12, 2),
      DateTime(2026, 12, 1),
    ]);
    expect(report.warnings.join(' '), contains('ไม่เรียงตามลำดับ'));
  });

  test('parses dates down rows and employees across columns', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:vertical',
      sourceSheetTitle: 'Vertical crop',
      recognizedText: '''
วันที่ | สมชาย | ภาคภูมิ
01/12/2569 | ช | บ
02/12/2569 | RD | OFF
03/12/2569 | ด | ช
''',
    );

    expect(report.sections, hasLength(1));
    expect(
      report.sections.single.orientation,
      RosterGridOrientation.datesDownRows,
    );
    expect(report.assignments, hasLength(6));
    expect(report.assignments.first.workerName, 'สมชาย');
    expect(report.assignments.first.date, DateTime(2026, 12, 1));
    expect(report.assignments.first.sourceCell, 'OCR-TEXT:R2C2');
    expect(report.assignments[1].workerName, 'ภาคภูมิ');
    expect(report.assignments.last.date, DateTime(2026, 12, 3));
  });

  test('warns when vertical OCR date rows are out of chronological order', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:vertical-out-of-order',
      sourceSheetTitle: 'Vertical crop',
      recognizedText: '''
Date | A Person | B Person
02/12/2569 | N | D
01/12/2569 | OFF | E
''',
    );

    expect(report.assignments, hasLength(4));
    expect(report.assignments.map((item) => item.date).toSet(), {
      DateTime(2026, 12, 2),
      DateTime(2026, 12, 1),
    });
    expect(report.warnings.join(' '), contains('ไม่เรียงตามลำดับ'));
  });

  test('preserves blank spacer columns in horizontal crops', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:spacer',
      sourceSheetTitle: 'Spaced crop',
      recognizedText: '''
Employee | 01/12/2569 |  | 02/12/2569
A Person | N |  | OFF
''',
    );

    expect(report.assignments, hasLength(2));
    expect(report.assignments.last.sourceCell, 'OCR-TEXT:R2C4');
  });

  test('does not guess dates when a crop only contains day numbers', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:fixture-3',
      sourceSheetTitle: 'Incomplete crop',
      recognizedText: 'พนักงาน | 1 | 2\nสมชาย | ช | บ',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('วันที่เต็มอย่างน้อย 2 วัน'));
  });

  test('blocks duplicate horizontal date columns', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:duplicate-date',
      sourceSheetTitle: 'Duplicate dates',
      recognizedText: 'Employee | 01/12/2569 | 01/12/2569\nA Person | ช | บ',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('วันที่ซ้ำ'));
  });

  test('blocks duplicate vertical date rows', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:duplicate-vertical',
      sourceSheetTitle: 'Duplicate vertical dates',
      recognizedText: '''
Date | A Person | B Person
01/12/2569 | N | D
01/12/2569 | OFF | E
''',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('วันที่ซ้ำ'));
  });

  test('refuses to guess when both axes contain full dates', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:ambiguous-axes',
      sourceSheetTitle: 'Ambiguous crop',
      recognizedText: '''
01/12/2569 | 02/12/2569
03/12/2569 | 04/12/2569
''',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('ทั้งแนวนอนและแนวตั้ง'));
  });


  test('keeps PDF page index and page fingerprint on parsed assignments and sections', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:source-pdf',
      sourceSheetTitle: 'Roster.pdf • Page 3',
      sourcePageIndex: 2,
      sourcePageFingerprint: 'sha256:page-3',
      recognizedText: '''
Employee | 01/12/2569 | 02/12/2569
A Person | N | OFF
''',
    );

    expect(report.sections.single.sourcePageIndex, 2);
    expect(report.sections.single.sourcePageFingerprint, 'sha256:page-3');
    expect(report.assignments.every((item) => item.sheetId == 2), isTrue);
    expect(report.assignments.every((item) => item.sourceLocation?.pageIndex == 2), isTrue);
  });


  test('resolves horizontal day-only headers from an explicit Thai cross-month period', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:thai-period-horizontal',
      sourceSheetTitle: 'Roster crop',
      recognizedText: '''
เวรประจำเดือน 16 พฤศจิกายน 2569 – 15 ธันวาคม 2569
พนักงาน | 16 | 17 | 18 | 1 | 2
สมชาย | ช | บ | ด | OFF | RD
''',
    );

    expect(report.assignments, hasLength(5));
    expect(report.assignments.map((item) => item.date), [
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 17),
      DateTime(2026, 11, 18),
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 2),
    ]);
    expect(report.assignments[3].sourceCell, 'OCR-TEXT:R3C5');
  });

  test('resolves vertical day-only headers from an explicit Thai cross-month period', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:thai-period-vertical',
      sourceSheetTitle: 'Vertical crop',
      recognizedText: '''
ช่วงวันที่ 16 พฤศจิกายน 2569 ถึง 15 ธันวาคม 2569
วันที่ | สมชาย | ภาคภูมิ
16 | ช | บ
17 | ด | OFF
1 | RD | ช
''',
    );

    expect(report.assignments, hasLength(6));
    expect(report.assignments.map((item) => item.date).toSet(), {
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 17),
      DateTime(2026, 12, 1),
    });
    expect(report.assignments.first.sourceCell, 'OCR-TEXT:R3C2');
  });

  test('does not infer day-only dates when the OCR text has multiple periods', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:ambiguous-periods',
      sourceSheetTitle: 'Multiple sections',
      recognizedText: '''
16 พฤศจิกายน 2569 – 15 ธันวาคม 2569
01 มกราคม 2570 – 31 มกราคม 2570
พนักงาน | 16 | 17
สมชาย | ช | บ
''',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('วันที่เต็มอย่างน้อย 2 วัน'));
  });

  test('does not treat numeric shift codes as day headers', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:numeric-shift-codes',
      sourceSheetTitle: 'Roster crop',
      recognizedText: '''
เวรประจำเดือน 16 พฤศจิกายน 2569 – 15 ธันวาคม 2569
พนักงาน | 16 | 17
สมชาย | 1 | 2
''',
    );

    expect(report.assignments, hasLength(2));
    expect(report.assignments.map((item) => item.date), [
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 17),
    ]);
    expect(report.assignments.map((item) => item.rowLabel), ['1', '2']);
  });

  test('rejects an empty source fingerprint', () {
    expect(
      () => parser.parse(
        sourceFingerprint: ' ',
        sourceSheetTitle: 'Roster crop',
        recognizedText: '',
      ),
      throwsArgumentError,
    );
  });

  test('preserves source row coordinates across blank horizontal rows', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:blank-horizontal-row',
      sourceSheetTitle: 'Horizontal crop',
      recognizedText: '''
Employee | 01/12/2569 | 02/12/2569

A Person | N | OFF
''',
    );

    expect(report.assignments, hasLength(2));
    expect(report.assignments.first.sourceCell, 'OCR-TEXT:R3C2');
    expect(report.assignments.last.sourceCell, 'OCR-TEXT:R3C3');
  });

  test('preserves source row coordinates across blank vertical rows', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:blank-vertical-row',
      sourceSheetTitle: 'Vertical crop',
      recognizedText: '''
Date | A Person | B Person
01/12/2569 | N | D

02/12/2569 | OFF | E
''',
    );

    expect(report.assignments, hasLength(4));
    expect(report.assignments[0].sourceCell, 'OCR-TEXT:R2C2');
    expect(report.assignments[2].sourceCell, 'OCR-TEXT:R4C2');
    expect(report.assignments[3].sourceCell, 'OCR-TEXT:R4C3');
  });
}

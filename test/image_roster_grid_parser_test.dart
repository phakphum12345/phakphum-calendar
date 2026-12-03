import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/image_roster_grid_parser.dart';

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
    expect(report.assignments[0].sourceCell, 'OCR:R2C2');
    expect(report.assignments[1].rowLabel, 'RD?');
    expect(report.assignments[1].sourceCell, 'OCR:R2C3');
    expect(report.warnings, isNotEmpty);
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

  test('does not guess dates when a crop only contains day numbers', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:fixture-3',
      sourceSheetTitle: 'Incomplete crop',
      recognizedText: 'พนักงาน | 1 | 2\nสมชาย | ช | บ',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('วันที่อย่างน้อย 2 วัน'));
  });

  test('blocks duplicate date columns instead of creating duplicate duties', () {
    final report = parser.parse(
      sourceFingerprint: 'sha256:duplicate-date',
      sourceSheetTitle: 'Duplicate dates',
      recognizedText: 'Employee | 01/12/2569 | 01/12/2569\nA Person | ช | บ',
    );

    expect(report.sections, isEmpty);
    expect(report.warnings.single, contains('วันที่ซ้ำ'));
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
}

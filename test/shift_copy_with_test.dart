import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/models/shift.dart';

void main() {
  test('Shift.copyWith can relabel a personal import without losing evidence', () {
    final start = DateTime(2026, 11, 17, 7, 30);
    final original = Shift(
      code: 'GEN',
      rowLabel: 'GEN เช้า',
      assignedName: 'ชื่อจากต้นฉบับ',
      start: start,
      end: DateTime(2026, 11, 17, 15, 30),
      sheetTitle: 'เวร พ.ย.',
      cell: 'H12',
      category: ShiftCategory.given,
      excluded: true,
      generated: false,
      linkedShiftKey: 'linked-assignment-1',
      sourceColorValue: 0xFF123456,
      customTitle: 'ตรวจสอบต้นฉบับ',
      calendarColorId: '4',
      relationshipComment: 'ผู้ใช้ยืนยันการเปลี่ยนชื่อ',
      sourceSpreadsheetId: 'local-workbook-1',
      sourceSheetId: 3,
    );

    final copied = original.copyWith(assignedName: 'ส่วนตัว');

    expect(copied.assignedName, 'ส่วนตัว');
    expect(copied.code, original.code);
    expect(copied.rowLabel, original.rowLabel);
    expect(copied.start, original.start);
    expect(copied.end, original.end);
    expect(copied.sheetTitle, original.sheetTitle);
    expect(copied.cell, original.cell);
    expect(copied.category, original.category);
    expect(copied.excluded, original.excluded);
    expect(copied.generated, original.generated);
    expect(copied.linkedShiftKey, original.linkedShiftKey);
    expect(copied.sourceColorValue, original.sourceColorValue);
    expect(copied.customTitle, original.customTitle);
    expect(copied.calendarColorId, original.calendarColorId);
    expect(copied.relationshipComment, original.relationshipComment);
    expect(copied.sourceSpreadsheetId, original.sourceSpreadsheetId);
    expect(copied.sourceSheetId, original.sourceSheetId);
    expect(copied.sourceIdentityKey, original.sourceIdentityKey);
  });
}

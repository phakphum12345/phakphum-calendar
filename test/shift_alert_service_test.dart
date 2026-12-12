import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/models/calendar_busy_period.dart';
import 'package:phakphum_calendar/models/shift.dart';
import 'package:phakphum_calendar/models/shift_alert.dart';
import 'package:phakphum_calendar/services/calendar_service.dart';
import 'package:phakphum_calendar/services/shift_alert_service.dart';

void main() {
  const service = ShiftAlertService();

  test('creates OFF 08:00-16:00 on the day after each night-duty date', () {
    final shifts = service.addOffDutyPeriods([
      _shift('NP1', DateTime(2026, 8, 10), DateTime(2026, 8, 10, 8)),
      _shift('NP2', DateTime(2026, 8, 11), DateTime(2026, 8, 11, 8)),
    ]);

    final offShifts = shifts.where((shift) => shift.isOffDuty).toList();
    expect(offShifts, hasLength(2));
    expect(offShifts[0].start, DateTime(2026, 8, 11, 8));
    expect(offShifts[0].end, DateTime(2026, 8, 11, 16));
    expect(offShifts[1].start, DateTime(2026, 8, 12, 8));
    expect(offShifts[1].end, DateTime(2026, 8, 12, 16));
    expect(offShifts.every((shift) => shift.generated), isTrue);
    expect(offShifts.first.displayName, 'OFF — เวรออฟหลังเวรดึก');
  });

  test('creates OFF for a user-defined 00:00-08:00 duty code', () {
    final shifts = service.addOffDutyPeriods([
      _shift('CUSTOM', DateTime(2026, 8, 13), DateTime(2026, 8, 13, 8)),
    ]);

    expect(shifts.where((shift) => shift.isOffDuty), hasLength(1));
  });

  test(
    'rolls next-day OFF across month, year, leap, and century boundaries',
    () {
      final cases = <(DateTime, DateTime)>[
        (DateTime(1900, 2, 28), DateTime(1900, 3, 1, 8)),
        (DateTime(2000, 2, 28), DateTime(2000, 2, 29, 8)),
        (DateTime(2000, 2, 29), DateTime(2000, 3, 1, 8)),
        (DateTime(2100, 2, 28), DateTime(2100, 3, 1, 8)),
        (DateTime(2200, 12, 31), DateTime(2201, 1, 1, 8)),
        (DateTime(2400, 2, 28), DateTime(2400, 2, 29, 8)),
      ];

      for (final (dutyDate, expectedOffStart) in cases) {
        final shifts = service.addOffDutyPeriods([
          _shift(
            'N',
            dutyDate,
            DateTime(dutyDate.year, dutyDate.month, dutyDate.day, 8),
          ),
        ]);
        final off = shifts.singleWhere((shift) => shift.isOffDuty);

        expect(off.start, expectedOffStart, reason: 'night duty $dutyDate');
        expect(
          off.end,
          expectedOffStart.add(const Duration(hours: 8)),
          reason: 'night duty $dutyDate',
        );
      }
    },
  );

  test(
    'uses configurable OFF start time and duration after overnight duty',
    () {
      const configured = ShiftAlertService(
        defaultOffDutyStartTime: Duration(hours: 9),
        defaultOffDutyDuration: Duration(hours: 6),
      );
      final night = Shift(
        code: 'N-CUSTOM',
        rowLabel: 'เวรดึกกำหนดเอง',
        assignedName: 'ผู้ใช้',
        start: DateTime(2026, 8, 1, 22),
        end: DateTime(2026, 8, 2, 6),
        sheetTitle: 'กำหนดเอง',
        cell: 'A1',
        category: ShiftCategory.own,
      );

      final shifts = configured.addOffDutyPeriods([night]);
      final off = shifts.singleWhere((shift) => shift.isOffDuty);

      expect(off.start, DateTime(2026, 8, 2, 9));
      expect(off.end, DateTime(2026, 8, 2, 15));
    },
  );

  test('keeps a user-configured OFF instead of regenerating its default', () {
    final night = Shift(
      code: 'N',
      rowLabel: 'เวรดึก',
      assignedName: 'ผู้ใช้',
      start: DateTime(2026, 8, 1, 22),
      end: DateTime(2026, 8, 2, 6),
      sheetTitle: 'กำหนดเอง',
      cell: 'A1',
      category: ShiftCategory.own,
    );
    final customOff = Shift(
      code: 'OFF',
      rowLabel: 'OFF กำหนดเอง',
      assignedName: 'ผู้ใช้',
      start: DateTime(2026, 8, 2, 7),
      end: DateTime(2026, 8, 2, 11),
      sheetTitle: 'กำหนดเอง',
      cell: 'A1',
      category: ShiftCategory.off,
      linkedShiftKey: night.sourceKey,
    );

    final shifts = service.addOffDutyPeriods([night, customOff]);

    expect(shifts.where((shift) => shift.isOffDuty), [customOff]);
  });

  test('flags a roster duty that overlaps OFF after a night shift', () {
    final shifts = service.addOffDutyPeriods([
      _shift('NP1', DateTime(2026, 8, 10), DateTime(2026, 8, 10, 8)),
      _shift('UP1', DateTime(2026, 8, 11, 8), DateTime(2026, 8, 11, 16)),
    ]);

    final alerts = service.build(
      shifts: shifts,
      calendarPeriods: const [],
      decisions: const {},
    );

    expect(
      alerts.where((alert) => alert.type == ShiftAlertType.offAfterNight),
      hasLength(1),
    );
    expect(
      alerts.where((alert) => alert.type == ShiftAlertType.offConflict),
      hasLength(1),
    );
    expect(alerts.where((alert) => alert.isPending), hasLength(1));
  });

  test('warns when a Calendar event overlaps OFF 08:00-16:00', () {
    final shifts = service.addOffDutyPeriods([
      _shift('NER', DateTime(2026, 8, 12), DateTime(2026, 8, 12, 8)),
    ]);

    final alerts = service.build(
      shifts: shifts,
      calendarPeriods: [
        CalendarBusyPeriod(
          id: 'external-off-conflict',
          htmlLink: 'https://calendar.google.com/calendar/event?eid=test',
          etag: 'external-etag-v1',
          title: 'กิจกรรมทดสอบ',
          start: DateTime(2026, 8, 13, 9),
          end: DateTime(2026, 8, 13, 10),
          legacyKey: 'external',
        ),
      ],
      decisions: const {},
    );

    final conflict = alerts.singleWhere(
      (alert) => alert.type == ShiftAlertType.calendarOverlap,
    );
    expect(conflict.title, contains('OFF ที่กำหนดไว้'));
    expect(conflict.start, DateTime(2026, 8, 13, 9));
    expect(conflict.end, DateTime(2026, 8, 13, 10));
    expect(conflict.isPending, isTrue);
    expect(conflict.calendarEventId, 'external-off-conflict');
    expect(conflict.calendarEventEtag, 'external-etag-v1');
    expect(
      conflict.calendarEventUrl,
      'https://calendar.google.com/calendar/event?eid=test',
    );
  });

  test('detects roster overlap and a busy Calendar overlap', () {
    final first = _shift(
      'UP2',
      DateTime(2026, 8, 14, 8),
      DateTime(2026, 8, 14, 16),
    );
    final second = _shift(
      'UG',
      DateTime(2026, 8, 14, 7, 30),
      DateTime(2026, 8, 14, 12),
    );

    final alerts = service.build(
      shifts: [first, second],
      calendarPeriods: [
        CalendarBusyPeriod(
          id: 'external-1',
          title: 'ประชุมทดสอบ',
          start: DateTime(2026, 8, 14, 13),
          end: DateTime(2026, 8, 14, 14),
          legacyKey: 'external',
        ),
      ],
      decisions: const {},
    );

    expect(
      alerts.where((alert) => alert.type == ShiftAlertType.shiftOverlap),
      hasLength(1),
    );
    expect(
      alerts.where((alert) => alert.type == ShiftAlertType.calendarOverlap),
      hasLength(1),
    );
  });

  test('does not warn for the same shift already created by the app', () {
    final shift = _shift(
      'UP4',
      DateTime(2026, 8, 15, 8),
      DateTime(2026, 8, 15, 16),
    );

    final alerts = service.build(
      shifts: [shift],
      calendarPeriods: [
        CalendarBusyPeriod(
          id: 'same-event',
          title: shift.displayName,
          start: shift.start,
          end: shift.end,
          legacyKey: CalendarService.displayLegacyKeyFor(shift),
        ),
      ],
      decisions: const {},
    );

    expect(alerts, isEmpty);
  });

  test('does not evaluate an existing shift as a calendar conflict twice', () {
    final shift = _shift(
      'NER',
      DateTime(2026, 8, 16),
      DateTime(2026, 8, 16, 8),
    );

    final alerts = service.build(
      shifts: [shift],
      calendarPeriods: [
        CalendarBusyPeriod(
          id: 'same-time-different-title',
          title: 'ER ดึก',
          start: shift.start,
          end: shift.end,
          legacyKey: 'legacy|ER ดึก|2026-08-16T00:00',
        ),
      ],
      existingKeys: {CalendarService.managedTimeKeyFor(shift)},
      decisions: const {},
    );

    expect(alerts, isEmpty);
  });

  test('does not warn for an equivalent pre-metadata Calendar event', () {
    final shift = Shift(
      code: 'NER',
      rowLabel: 'ER ดึก',
      assignedName: 'ผู้ใช้งานทดสอบ',
      start: DateTime(2026, 8, 16),
      end: DateTime(2026, 8, 16, 8),
      sheetTitle: 'ชีตทดสอบ',
      cell: 'A1',
      category: ShiftCategory.own,
    );

    final alerts = service.build(
      shifts: [shift],
      calendarPeriods: [
        CalendarBusyPeriod(
          id: 'legacy-er-night',
          title: 'ER ดึก',
          start: shift.start,
          end: shift.end,
          legacyKey: 'legacy|ER ดึก|2026-08-16T00:00',
        ),
      ],
      decisions: const {},
    );

    expect(alerts, isEmpty);
  });
}

Shift _shift(String code, DateTime start, DateTime end) => Shift(
  code: code,
  rowLabel: code,
  assignedName: 'ผู้ใช้งานทดสอบ',
  start: start,
  end: end,
  sheetTitle: 'ชีตทดสอบ',
  cell: 'A1',
  category: ShiftCategory.own,
);

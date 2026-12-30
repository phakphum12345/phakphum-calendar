import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/utils/calendar_month_label.dart';

void main() {
  group('formatCalendarMonth', () {
    test('maps December and January to their own Thai month names', () {
      expect(
        formatCalendarMonth(DateTime(2026, 12), const Locale('th')),
        'ธันวาคม 2569',
      );
      expect(
        formatCalendarMonth(DateTime(2027, 1), const Locale('th')),
        'มกราคม 2570',
      );
    });

    test('maps every Thai month using Dart month numbers 1 through 12', () {
      const expected = <String>[
        'มกราคม 2569',
        'กุมภาพันธ์ 2569',
        'มีนาคม 2569',
        'เมษายน 2569',
        'พฤษภาคม 2569',
        'มิถุนายน 2569',
        'กรกฎาคม 2569',
        'สิงหาคม 2569',
        'กันยายน 2569',
        'ตุลาคม 2569',
        'พฤศจิกายน 2569',
        'ธันวาคม 2569',
      ];

      for (var month = 1; month <= 12; month++) {
        expect(
          formatCalendarMonth(DateTime(2026, month), const Locale('th')),
          expected[month - 1],
        );
      }
    });
  });
}

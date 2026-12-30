import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Formats a month using its numeric month (1–12), avoiding locale-dependent
/// calendar-year/month-index mismatches in the Thai calendar UI.
String formatCalendarMonth(DateTime value, Locale locale) {
  final month = DateTime(value.year, value.month);
  if (locale.languageCode == 'th') {
    const thaiMonths = <String>[
      'มกราคม',
      'กุมภาพันธ์',
      'มีนาคม',
      'เมษายน',
      'พฤษภาคม',
      'มิถุนายน',
      'กรกฎาคม',
      'สิงหาคม',
      'กันยายน',
      'ตุลาคม',
      'พฤศจิกายน',
      'ธันวาคม',
    ];
    return '${thaiMonths[month.month - 1]} ${month.year + 543}';
  }
  return DateFormat.yMMMM(locale.toLanguageTag()).format(month);
}

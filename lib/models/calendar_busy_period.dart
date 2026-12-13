class CalendarBusyPeriod {
  const CalendarBusyPeriod({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.legacyKey,
    this.htmlLink,
    this.etag,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String legacyKey;
  final String? htmlLink;
  /// Provider version captured during the read-only conflict preview.
  final String? etag;

  bool get canDeleteConditionally => etag?.trim().isNotEmpty == true;
}


class ManagedCalendarDuplicateEvent {
  const ManagedCalendarDuplicateEvent({
    required this.eventId,
    required this.managedKey,
    required this.etag,
  });

  final String eventId;
  final String managedKey;
  final String? etag;

  bool get canDeleteConditionally => etag?.trim().isNotEmpty == true;
}

class CalendarReadResult {
  const CalendarReadResult({
    required this.sourceKeys,
    required this.busyPeriods,
  });

  final Set<String> sourceKeys;
  final List<CalendarBusyPeriod> busyPeriods;
}

import 'calendar_sync_plan.dart';

/// Validates that a Calendar plan contains enough immutable evidence to verify
/// every planned provider mutation before reporting synchronization success.
class CalendarSyncPlanReadBackValidator {
  const CalendarSyncPlanReadBackValidator._();

  static String? validate(CalendarSyncPlan plan) {
    final requiresReadBack =
        plan.operationCount > 0 ||
        plan.expectedCommandsBySyncId.isNotEmpty;
    if (!requiresReadBack) return null;

    if (plan.calendarId.trim().isEmpty) {
      return 'A Calendar ID is required for provider read-back verification.';
    }

    final timeMin = plan.timeMin;
    final timeMax = plan.timeMax;
    if (timeMin == null || timeMax == null || !timeMin.isBefore(timeMax)) {
      return 'A valid provider read-back time window is required for every '
          'Calendar write and every planned event verification.';
    }

    // Google Calendar events.list uses overlap semantics: events that
    // cross either query boundary are still returned with their full content.
    // Requiring full containment would reject valid overnight shifts and
    // deletions that overlap the bounded read-back window.
    bool isCovered(DateTime start, DateTime end) =>
        start.isBefore(timeMax) && end.isAfter(timeMin);

    for (final entry in plan.expectedCommandsBySyncId.entries) {
      if (entry.key.trim().isEmpty || entry.key != entry.value.syncId) {
        return 'The expected-command map key does not match its stable Sync ID.';
      }
      if (entry.value.calendarId != plan.calendarId) {
        return 'Expected event content targets a different Calendar ID than the sync plan.';
      }
      if (!entry.value.start.isBefore(entry.value.end)) {
        return 'Expected event content has an invalid or empty event time range.';
      }
      if (!isCovered(entry.value.start, entry.value.end)) {
        return 'The provider read-back window does not cover expected event '
            '${entry.key}.';
      }
    }

    for (final command in [
      ...plan.inserts,
      ...plan.updates.map((item) => item.command),
    ]) {
      final expected = plan.expectedCommandsBySyncId[command.syncId];
      if (expected == null) {
        return 'Expected event content is missing for Sync ID ${command.syncId}.';
      }
      if (expected.title != command.title ||
          !expected.start.isAtSameMomentAs(command.start) ||
          !expected.end.isAtSameMomentAs(command.end) ||
          expected.description != command.description ||
          expected.colorId != command.colorId ||
          expected.calendarId != command.calendarId) {
        return 'Expected event content differs from the planned write for '
            'Sync ID ${command.syncId}.';
      }
    }

    for (final deletion in plan.deletes) {
      if (deletion.calendarId != plan.calendarId) {
        return 'Delete operation targets a different Calendar ID than the sync plan.';
      }
      final start = deletion.expectedStart;
      final end = deletion.expectedEnd;
      if (start == null || end == null ||
          !start.isBefore(end) ||
          !isCovered(start, end)) {
        return 'The provider read-back window does not cover the previous '
            'event range for deletion ${deletion.eventId}.';
      }
    }
    return null;
  }
}

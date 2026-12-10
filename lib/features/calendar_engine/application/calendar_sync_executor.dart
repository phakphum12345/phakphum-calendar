import '../domain/calendar_sync_gateway.dart';
import 'calendar_sync_plan.dart';

class CalendarSyncResult {
  const CalendarSyncResult({
    required this.inserted,
    required this.updated,
    required this.deleted,
  });

  final int inserted;
  final int updated;
  final int deleted;
}

class CalendarSyncExecutor {
  const CalendarSyncExecutor(this._gateway);

  final CalendarSyncGateway _gateway;

  Future<void> _deleteConditionally(CalendarDeleteOperation operation) async {
    if (_gateway is! ConditionalCalendarSyncGateway) {
      throw StateError(
        'Calendar delete is blocked because the provider does not support conditional ETag writes.',
      );
    }
    final etag = operation.expectedEtag;
    if (etag == null) {
      throw StateError(
        'Calendar delete is blocked because its preview has no provider ETag.',
      );
    }
    await (_gateway as ConditionalCalendarSyncGateway).deleteConditionally(
      eventId: operation.eventId,
      calendarId: operation.calendarId,
      expectedEtag: etag,
      expectedSyncId: operation.expectedSyncId,
    );
  }

  Future<void> _updateConditionally(CalendarUpdateOperation operation) async {
    if (_gateway is! ConditionalCalendarSyncGateway) {
      throw StateError(
        'Calendar update is blocked because the provider does not support conditional ETag writes.',
      );
    }
    final etag = operation.expectedEtag;
    if (etag == null) {
      throw StateError(
        'Calendar update is blocked because its preview has no provider ETag.',
      );
    }
    await (_gateway as ConditionalCalendarSyncGateway).updateConditionally(
      eventId: operation.eventId,
      expectedEtag: etag,
      expectedSyncId: operation.expectedSyncId,
      command: operation.command,
    );
  }

  Future<CalendarSyncResult> execute(CalendarSyncPlan plan) async {
    var inserted = 0;
    var updated = 0;
    var deleted = 0;

    for (final operation in plan.deletes.where(
      (operation) => operation.beforeWrites,
    )) {
      await _deleteConditionally(operation);
      deleted++;
    }

    for (final command in plan.inserts) {
      await _gateway.insert(command);
      inserted++;
    }

    for (final operation in plan.updates) {
      await _updateConditionally(operation);
      updated++;
    }

    for (final operation in plan.deletes.where(
      (operation) => !operation.beforeWrites,
    )) {
      await _gateway.delete(
        eventId: operation.eventId,
        calendarId: operation.calendarId,
      );
      deleted++;
    }

    return CalendarSyncResult(
      inserted: inserted,
      updated: updated,
      deleted: deleted,
    );
  }
}

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../history/domain/sync_history_entry.dart';
import '../../history/domain/sync_history_repository.dart';
import '../domain/calendar_sync_gateway.dart';
import '../domain/calendar_sync_coordination_gateway.dart';
import '../domain/calendar_sync_command.dart';
import '../domain/calendar_sync_operation_result.dart';
import '../domain/failed_sync_operation.dart';
import '../domain/failed_sync_repository.dart';
import '../domain/managed_calendar_event.dart';
import 'calendar_sync_insert_reconciler.dart';
import 'calendar_sync_plan.dart';

class ResilientCalendarSyncResult {
  const ResilientCalendarSyncResult({
    required this.historyEntry,
    required this.operations,
  });

  final SyncHistoryEntry historyEntry;
  final List<CalendarSyncOperationResult> operations;

  bool get hasFailures => operations.any((operation) => !operation.success);
}

class ResilientCalendarSyncExecutor {
  const ResilientCalendarSyncExecutor({
    required this._gateway,
    required this._historyRepository,
    this.failedRepository,
    this.coordinationGateway,
    this.maxAttempts = 2,
  }) : assert(maxAttempts > 0);

  final CalendarSyncGateway _gateway;
  final SyncHistoryRepository _historyRepository;
  final FailedSyncRepository? failedRepository;
  final CalendarSyncCoordinationGateway? coordinationGateway;
  final int maxAttempts;

  Future<ResilientCalendarSyncResult> execute(CalendarSyncPlan plan) async {
    final startedAt = DateTime.now();
    final historyId = 'sync-${startedAt.microsecondsSinceEpoch}';

    var history = SyncHistoryEntry(
      id: historyId,
      startedAt: startedAt,
      status: SyncHistoryStatus.running,
      inserted: 0,
      updated: 0,
      deleted: 0,
      failed: 0,
      scheduleId: plan.scheduleId,
    );

    await _historyRepository.save(history);

    final readBackPreconditionError = _readBackPreconditionError(plan);
    if (readBackPreconditionError != null) {
      final blockedOperation = CalendarSyncOperationResult(
        type: CalendarSyncOperationType.verify,
        referenceId: 'plan-readback',
        success: false,
        message:
            'Synchronization was blocked before provider writes: '
            '$readBackPreconditionError',
      );
      history = history.copyWith(
        finishedAt: DateTime.now(),
        status: SyncHistoryStatus.failure,
        failed: plan.operationCount == 0 ? 1 : plan.operationCount,
        message: blockedOperation.message,
        operations: [
          SyncHistoryOperation(
            type: CalendarSyncOperationType.verify.name,
            referenceId: blockedOperation.referenceId,
            success: false,
            message: blockedOperation.message,
          ),
        ],
      );
      await _historyRepository.save(history);
      await failedRepository?.replaceForHistory(historyId, const []);
      return ResilientCalendarSyncResult(
        historyEntry: history,
        operations: [blockedOperation],
      );
    }

    final readBackRequested =
        plan.timeMin != null &&
        plan.timeMax != null &&
        (plan.expectedCommandsBySyncId.isNotEmpty || plan.deletes.isNotEmpty);
    final operations = <CalendarSyncOperationResult>[];
    final failedOperations = <FailedSyncOperation>[];
    var inserted = 0;
    var updated = 0;
    var deleted = 0;
    var failed = 0;
    final coordination = coordinationGateway;
    final invalidSharedScheduleIdentity = coordination != null &&
        (plan.scheduleId.trim().isEmpty ||
            plan.scheduleId.trim().toLowerCase() == 'unknown');
    CalendarSyncLease? lease;
    var leaseStatus = 'failed';

    Future<CalendarSyncOperationResult> trackOperation({
      required CalendarSyncOperationType type,
      required String referenceId,
      required Map<String, Object?> payload,
      required Future<CalendarSyncOperationResult> Function() operation,
    }) async {
      final activeLease = lease;
      if (coordination == null || activeLease == null) return operation();
      final operationKey = _ledgerOperationKey(type, referenceId);
      final payloadHash = sha256
          .convert(utf8.encode(_canonicalJson(payload)))
          .toString();
      await coordination.heartbeat(activeLease);
      await coordination.recordOperation(
        lease: activeLease,
        operationKey: operationKey,
        operationType: type.name,
        payloadHash: payloadHash,
        operationPayload: payload,
      );
      await coordination.updateOperation(
        lease: activeLease,
        operationKey: operationKey,
        status: 'running',
        attemptCount: 0,
      );
      try {
        final result = await operation();
        await coordination.updateOperation(
          lease: activeLease,
          operationKey: operationKey,
          status: result.success ? 'succeeded' : 'failed',
          attemptCount: result.attempts,
          providerEventId: result.providerEventId,
          lastError: _safeLedgerErrorCode(result.message),
        );
        return result;
      } catch (error) {
        await coordination.updateOperation(
          lease: activeLease,
          operationKey: operationKey,
          status: 'failed',
          attemptCount: 1,
          lastError: 'operation_exception',
        );
        rethrow;
      }
    }

    Future<void> executeDelete(CalendarDeleteOperation operation) async {
      final result = await trackOperation(
        type: CalendarSyncOperationType.delete,
        referenceId: operation.eventId,
        payload: {
          'event_id': operation.eventId,
          'calendar_id': operation.calendarId,
          'expected_etag': operation.expectedEtag,
          'expected_sync_id': operation.expectedSyncId,
        },
        operation: () => _retry(
          type: CalendarSyncOperationType.delete,
          referenceId: operation.eventId,
          operation: () {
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
            return (_gateway as ConditionalCalendarSyncGateway)
                .deleteConditionally(
                  eventId: operation.eventId,
                  calendarId: operation.calendarId,
                  expectedEtag: etag,
                  expectedSyncId: operation.expectedSyncId,
                );
          },
        ),
      );
      operations.add(result);
      if (!result.success) {
        failedOperations.add(
          FailedSyncOperation(
            historyId: historyId,
            type: CalendarSyncOperationType.delete,
            referenceId: operation.eventId,
            attempts: result.attempts,
            eventId: operation.eventId,
            calendarId: operation.calendarId,
            expectedEtag: operation.expectedEtag,
            expectedSyncId: operation.expectedSyncId,
            message: result.message,
          ),
        );
      }
      result.success ? deleted++ : failed++;
    }

    try {
      if (invalidSharedScheduleIdentity) {
        throw StateError(
          'Shared Calendar synchronization requires a stable Schedule ID; compatibility previews cannot use the shared backend.',
        );
      }
      if (coordination != null && plan.operationCount > 0) {
        final acquiredLease = await coordination.acquire(
          calendarId: plan.calendarId,
          scheduleId: plan.scheduleId,
        );
        lease = acquiredLease;
        history = history.copyWith(serverRunId: acquiredLease.runId);
        await _historyRepository.save(history);
      }

      for (final operation in plan.deletes.where(
        (operation) => operation.beforeWrites,
      )) {
        await executeDelete(operation);
      }

      final insertReconciler = CalendarSyncInsertReconciler(_gateway);
      for (final command in plan.inserts) {
        final result = await trackOperation(
          type: CalendarSyncOperationType.insert,
          referenceId: command.syncId,
          payload: _commandPayload(command),
          operation: () async =>
              (await _retryInsert(command, insertReconciler)).result,
        );
        operations.add(result);
        if (!result.success) {
          failedOperations.add(
            FailedSyncOperation(
              historyId: historyId,
              type: CalendarSyncOperationType.insert,
              referenceId: command.syncId,
              attempts: result.attempts,
              command: command,
              message: result.message,
            ),
          );
        }
        result.success ? inserted++ : failed++;
      }

      for (final operation in plan.updates) {
        final result = await trackOperation(
          type: CalendarSyncOperationType.update,
          referenceId: operation.command.syncId,
          payload: {
            'event_id': operation.eventId,
            'expected_etag': operation.expectedEtag,
            'expected_sync_id': operation.expectedSyncId,
            ..._commandPayload(operation.command),
          },
          operation: () => _retry(
            type: CalendarSyncOperationType.update,
            referenceId: operation.command.syncId,
            operation: () {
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
              return (_gateway as ConditionalCalendarSyncGateway)
                  .updateConditionally(
                    eventId: operation.eventId,
                    expectedEtag: etag,
                    expectedSyncId: operation.expectedSyncId,
                    command: operation.command,
                  );
            },
          ),
        );
        operations.add(result);
        if (!result.success) {
          failedOperations.add(
            FailedSyncOperation(
              historyId: historyId,
              type: CalendarSyncOperationType.update,
              referenceId: operation.command.syncId,
              attempts: result.attempts,
              command: operation.command,
              eventId: operation.eventId,
              expectedEtag: operation.expectedEtag,
              expectedSyncId: operation.expectedSyncId,
              message: result.message,
            ),
          );
        }
        result.success ? updated++ : failed++;
      }

      for (final operation in plan.deletes.where(
        (operation) => !operation.beforeWrites,
      )) {
        await executeDelete(operation);
      }

      final readBackOperations = await _verifyReadBack(plan, operations);
      operations
        ..clear()
        ..addAll(readBackOperations);
      _reconcileFailedOperations(plan, historyId, operations, failedOperations);
      await _updateOperationLedgerAfterReadBack(
        lease,
        operations,
        readBackAttempted: readBackRequested,
      );
      inserted = operations
          .where((operation) =>
              operation.type == CalendarSyncOperationType.insert &&
              operation.success)
          .length;
      updated = operations
          .where((operation) =>
              operation.type == CalendarSyncOperationType.update &&
              operation.success)
          .length;
      deleted = operations
          .where((operation) =>
              operation.type == CalendarSyncOperationType.delete &&
              operation.success)
          .length;
      failed = operations.where((operation) => !operation.success).length;

      final status = failed == 0
          ? SyncHistoryStatus.success
          : inserted + updated + deleted == 0
          ? SyncHistoryStatus.failure
          : SyncHistoryStatus.partialSuccess;

      history = history.copyWith(
        finishedAt: DateTime.now(),
        status: status,
        inserted: inserted,
        updated: updated,
        deleted: deleted,
        failed: failed,
        message: failed == 0
            ? readBackRequested
                ? 'Synchronization completed and provider read-back verified every planned event.'
                : 'Synchronization completed successfully; provider read-back was not requested.'
            : 'Synchronization completed with $failed failed write/read-back operation(s).',
        operations: _historyOperations(operations),
      );

      await failedRepository?.replaceForHistory(historyId, failedOperations);
      await _historyRepository.save(history);
      leaseStatus = switch (status) {
        SyncHistoryStatus.success => 'success',
        SyncHistoryStatus.partialSuccess => 'partial_success',
        SyncHistoryStatus.failure => 'failed',
        SyncHistoryStatus.running => 'failed',
      };

      return ResilientCalendarSyncResult(
        historyEntry: history,
        operations: operations,
      );
    } catch (_) {
      if (operations.isNotEmpty) {
        final readBackOperations = await _verifyReadBack(plan, operations);
        operations
          ..clear()
          ..addAll(readBackOperations);
        _reconcileFailedOperations(plan, historyId, operations, failedOperations);
        await _updateOperationLedgerAfterReadBack(
          lease,
          operations,
          readBackAttempted: readBackRequested,
        );
        inserted = operations
            .where((operation) =>
                operation.type == CalendarSyncOperationType.insert &&
                operation.success)
            .length;
        updated = operations
            .where((operation) =>
                operation.type == CalendarSyncOperationType.update &&
                operation.success)
            .length;
        deleted = operations
            .where((operation) =>
                operation.type == CalendarSyncOperationType.delete &&
                operation.success)
            .length;
        failed = operations.where((operation) => !operation.success).length;
      }
      final hasCompletedOperation = inserted + updated + deleted > 0;
      final leaseWasNotAcquired =
          coordination != null && plan.operationCount > 0 && lease == null;
      history = history.copyWith(
        finishedAt: DateTime.now(),
        status: hasCompletedOperation
            ? SyncHistoryStatus.partialSuccess
            : SyncHistoryStatus.failure,
        inserted: inserted,
        updated: updated,
        deleted: deleted,
        failed: failed == 0
            ? leaseWasNotAcquired ||
                    (coordination == null && failedOperations.isEmpty)
                ? 0
                : plan.operationCount
            : failed + 1,
        operations: _historyOperations(operations),
        message: invalidSharedScheduleIdentity
            ? 'Synchronization was blocked before Calendar writes because this preview has no stable Schedule ID.'
            : leaseWasNotAcquired
            ? 'Synchronization was blocked before Calendar writes; another run may hold the lease. Retry after it finishes.'
            : hasCompletedOperation
            ? 'Synchronization stopped unexpectedly; review the durable operation ledger before retrying.'
            : 'Synchronization did not complete; no successful operation was confirmed.',
      );
      await failedRepository?.replaceForHistory(historyId, failedOperations);
      await _historyRepository.save(history);
      rethrow;
    } finally {
      final activeLease = lease;
      if (coordination != null && activeLease != null) {
        try {
          await coordination.release(lease: activeLease, status: leaseStatus);
        } catch (_) {
          // The lease expires automatically if release cannot be confirmed.
        }
      }
    }
  }

  String? _readBackPreconditionError(CalendarSyncPlan plan) {
    final requiresReadBack =
        plan.operationCount > 0 ||
        plan.expectedCommandsBySyncId.isNotEmpty;
    if (!requiresReadBack) return null;

    final timeMin = plan.timeMin;
    final timeMax = plan.timeMax;
    if (timeMin == null || timeMax == null || !timeMin.isBefore(timeMax)) {
      return 'A valid provider read-back time window is required for every '
          'Calendar write and every planned event verification.';
    }

    bool isCovered(DateTime start, DateTime end) =>
        !end.isBefore(start) &&
        !start.isBefore(timeMin) &&
        !end.isAfter(timeMax);

    for (final entry in plan.expectedCommandsBySyncId.entries) {
      if (entry.key != entry.value.syncId) {
        return 'The expected-command map key does not match its stable Sync ID.';
      }
      if (!isCovered(entry.value.start, entry.value.end)) {
        return 'The provider read-back window does not cover expected event '
            '${entry.key}.';
      }
    }

    for (final command in [...plan.inserts, ...plan.updates.map((item) => item.command)]) {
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
      final start = deletion.expectedStart;
      final end = deletion.expectedEnd;
      if (start == null || end == null || !isCovered(start, end)) {
        return 'The provider read-back window does not cover the previous '
            'event range for deletion ${deletion.eventId}.';
      }
    }
    return null;
  }

  Future<List<CalendarSyncOperationResult>> _verifyReadBack(
    CalendarSyncPlan plan,
    List<CalendarSyncOperationResult> operations,
  ) async {
    final timeMin = plan.timeMin;
    final timeMax = plan.timeMax;
    if (timeMin == null ||
        timeMax == null ||
        (plan.expectedCommandsBySyncId.isEmpty && plan.deletes.isEmpty)) {
      return List.unmodifiable(operations);
    }

    final needsLegacyReadBack = plan.deletes.any(
      (operation) => operation.expectedSyncId == null,
    );
    List<ManagedCalendarEvent> managedEvents;
    List<ManagedCalendarEvent> legacyEvents = const [];
    try {
      managedEvents = await _gateway.listManagedEvents(
        timeMin: timeMin,
        timeMax: timeMax,
        calendarId: plan.calendarId,
      );
      if (needsLegacyReadBack) {
        if (_gateway is ComparableCalendarEventGateway) {
          legacyEvents =
              await (_gateway as ComparableCalendarEventGateway)
                  .listComparableLegacyEvents(
                    timeMin: timeMin,
                    timeMax: timeMax,
                    calendarId: plan.calendarId,
                  );
        }
      }
    } catch (error) {
      final failedResults = operations
          .where((operation) =>
              operation.type != CalendarSyncOperationType.verify)
          .map(
            (operation) => operation.copyWith(
              success: false,
              readBackVerified: false,
              readBackEventId: null,
              clearReadBackEventId: true,
              message: _appendMessage(
                operation.message,
                'Provider read-back failed: $error',
              ),
            ),
          )
          .toList(growable: true);
      final handledSyncIds = operations
          .where(
            (operation) =>
                operation.type == CalendarSyncOperationType.insert ||
                operation.type == CalendarSyncOperationType.update,
          )
          .map((operation) => operation.referenceId)
          .toSet();
      for (final syncId in plan.expectedCommandsBySyncId.keys) {
        if (handledSyncIds.contains(syncId)) continue;
        failedResults.add(
          CalendarSyncOperationResult(
            type: CalendarSyncOperationType.verify,
            referenceId: syncId,
            success: false,
            readBackVerified: false,
            message: 'Provider read-back failed: $error',
          ),
        );
      }
      for (final deletion in plan.deletes) {
        final handled = operations.any(
          (operation) =>
              operation.type == CalendarSyncOperationType.delete &&
              operation.referenceId == deletion.eventId,
        );
        if (handled) continue;
        failedResults.add(
          CalendarSyncOperationResult(
            type: CalendarSyncOperationType.delete,
            referenceId: deletion.eventId,
            success: false,
            providerEventId: deletion.eventId,
            readBackVerified: false,
            message: 'Provider read-back failed: $error',
          ),
        );
      }
      return List.unmodifiable(failedResults);
    }

    final verified = <CalendarSyncOperationResult>[];
    final handledSyncIds = <String>{};
    final handledDeleteIds = <String>{};
    final expectedSyncIds = plan.expectedCommandsBySyncId.keys.toSet();
    final plannedDeleteIds = plan.deletes.map((item) => item.eventId).toSet();

    for (final operation in operations) {
      if (operation.type == CalendarSyncOperationType.verify) continue;
      if (operation.type == CalendarSyncOperationType.insert ||
          operation.type == CalendarSyncOperationType.update) {
        final command = plan.expectedCommandsBySyncId[operation.referenceId];
        if (command == null) {
          verified.add(operation);
          continue;
        }
        final matches = managedEvents
            .where((event) => event.syncId == command.syncId)
            .toList(growable: false);
        final event = matches.length == 1 ? matches.single : null;
        final contentMatches = event != null && _matchesCommand(event, command);
        final idMatches = event != null &&
            (operation.providerEventId == null ||
                operation.providerEventId == event.eventId);
        final readBackVerified = contentMatches && idMatches;
        handledSyncIds.add(command.syncId);
        verified.add(
          operation.copyWith(
            success: readBackVerified,
            providerEventId: event?.eventId ?? operation.providerEventId,
            readBackVerified: readBackVerified,
            readBackEventId: event?.eventId,
            clearReadBackEventId: event == null,
            message: readBackVerified
                ? _appendMessage(
                    operation.message,
                    'Provider read-back verified Event ID ${event.eventId}.',
                  )
                : _appendMessage(
                    operation.message,
                    matches.isEmpty
                        ? 'Provider read-back is missing the expected event.'
                        : matches.length > 1
                        ? 'Provider read-back found duplicate events for this Sync ID.'
                        : !contentMatches
                        ? 'Provider read-back does not match the confirmed event content.'
                        : 'Provider read-back Event ID differs from the write result.',
                  ),
          ),
        );
        continue;
      }

      if (operation.type == CalendarSyncOperationType.delete) {
        final stillPresent = managedEvents.any(
              (event) => event.eventId == operation.referenceId,
            ) ||
            legacyEvents.any(
              (event) => event.eventId == operation.referenceId,
            );
        final matchingDeletes = plan.deletes
            .where((deletion) => deletion.eventId == operation.referenceId)
            .toList(growable: false);
        final canVerifyLegacyDelete = matchingDeletes.length == 1 &&
            (matchingDeletes.single.expectedSyncId != null ||
                _gateway is ComparableCalendarEventGateway);
        final readBackVerified = !stillPresent && canVerifyLegacyDelete;
        handledDeleteIds.add(operation.referenceId);
        verified.add(
          operation.copyWith(
            success: readBackVerified,
            providerEventId: operation.referenceId,
            readBackVerified: readBackVerified,
            readBackEventId: null,
            clearReadBackEventId: true,
            message: readBackVerified
                ? _appendMessage(
                    operation.message,
                    'Provider read-back confirmed Event ID ${operation.referenceId} is absent.',
                  )
                : _appendMessage(
                    operation.message,
                    stillPresent
                        ? 'Provider read-back still finds the deleted Event ID.'
                        : 'Provider cannot verify this legacy deletion.',
                  ),
          ),
        );
        continue;
      }

      verified.add(operation);
    }

    for (final entry in plan.expectedCommandsBySyncId.entries) {
      if (handledSyncIds.contains(entry.key)) continue;
      final matches = managedEvents
          .where((event) => event.syncId == entry.key)
          .toList(growable: false);
      final event = matches.length == 1 ? matches.single : null;
      final readBackVerified =
          event != null && _matchesCommand(event, entry.value);
      verified.add(
        CalendarSyncOperationResult(
          type: CalendarSyncOperationType.verify,
          referenceId: entry.key,
          success: readBackVerified,
          providerEventId: event?.eventId,
          readBackVerified: readBackVerified,
          readBackEventId: event?.eventId,
          message: readBackVerified
              ? 'Unchanged event read-back verified.'
              : matches.isEmpty
              ? 'Expected unchanged event is missing from provider read-back.'
              : matches.length > 1
              ? 'Provider read-back found duplicate events for this Sync ID.'
              : 'Unchanged event no longer matches the approved schedule.',
        ),
      );
    }

    for (final deletion in plan.deletes) {
      if (handledDeleteIds.contains(deletion.eventId)) continue;
      final stillPresent = managedEvents.any(
            (event) => event.eventId == deletion.eventId,
          ) ||
          legacyEvents.any(
            (event) => event.eventId == deletion.eventId,
          );
      final canVerifyLegacyDelete =
          deletion.expectedSyncId != null ||
          _gateway is ComparableCalendarEventGateway;
      final readBackVerified = !stillPresent && canVerifyLegacyDelete;
      verified.add(
        CalendarSyncOperationResult(
          type: CalendarSyncOperationType.delete,
          referenceId: deletion.eventId,
          success: readBackVerified,
          providerEventId: deletion.eventId,
          readBackVerified: readBackVerified,
          message: readBackVerified
              ? 'Provider read-back confirmed Event ID ${deletion.eventId} is absent.'
              : stillPresent
              ? 'Provider read-back still finds the planned deletion.'
              : 'Provider cannot verify this legacy deletion.',
        ),
      );
    }

    for (final event in managedEvents) {
      if (expectedSyncIds.contains(event.syncId) ||
          plannedDeleteIds.contains(event.eventId)) {
        continue;
      }
      verified.add(
        CalendarSyncOperationResult(
          type: CalendarSyncOperationType.verify,
          referenceId: event.syncId,
          success: false,
          providerEventId: event.eventId,
          readBackVerified: false,
          readBackEventId: event.eventId,
          message: 'Unexpected managed event remains outside the approved plan.',
        ),
      );
    }

    return List.unmodifiable(verified);
  }

  bool _matchesCommand(
    ManagedCalendarEvent event,
    CalendarSyncCommand command,
  ) {
    String normalize(String? value) =>
        (value ?? '').replaceAll('\\r\\n', '\\n').trim();
    return event.syncId == command.syncId &&
        event.title.trim() == command.title.trim() &&
        event.start.isAtSameMomentAs(command.start) &&
        event.end.isAtSameMomentAs(command.end) &&
        normalize(event.description) == normalize(command.description) &&
        event.colorId == command.colorId;
  }

  String _appendMessage(String? original, String next) {
    if (original == null || original.trim().isEmpty) return next;
    return '$original; $next';
  }

  List<SyncHistoryOperation> _historyOperations(
    List<CalendarSyncOperationResult> operations,
  ) => List.unmodifiable(
    operations
        .map(
          (operation) => SyncHistoryOperation(
            type: operation.type.name,
            referenceId: operation.referenceId,
            success: operation.success,
            message: operation.message,
            providerEventId: operation.providerEventId,
            attempts: operation.attempts,
            readBackVerified: operation.readBackVerified,
            readBackEventId: operation.readBackEventId,
          ),
        )
        .toList(growable: false),
  );

  void _reconcileFailedOperations(
    CalendarSyncPlan plan,
    String historyId,
    List<CalendarSyncOperationResult> operations,
    List<FailedSyncOperation> failedOperations,
  ) {
    failedOperations.removeWhere(
      (failure) => operations.any(
        (operation) =>
            operation.type == failure.type &&
            operation.referenceId == failure.referenceId &&
            operation.success,
      ),
    );
    for (final operation in operations.where(
      (item) =>
          !item.success && item.type != CalendarSyncOperationType.verify,
    )) {
      if (failedOperations.any(
        (failure) =>
            failure.type == operation.type &&
            failure.referenceId == operation.referenceId,
      )) {
        continue;
      }
      switch (operation.type) {
        case CalendarSyncOperationType.insert:
          final command = plan.inserts.firstWhere(
            (item) => item.syncId == operation.referenceId,
          );
          failedOperations.add(
            FailedSyncOperation(
              historyId: historyId,
              type: operation.type,
              referenceId: operation.referenceId,
              attempts: operation.attempts,
              command: command,
              message: operation.message,
            ),
          );
          break;
        case CalendarSyncOperationType.update:
          final update = plan.updates.firstWhere(
            (item) => item.command.syncId == operation.referenceId,
          );
          failedOperations.add(
            FailedSyncOperation(
              historyId: historyId,
              type: operation.type,
              referenceId: operation.referenceId,
              attempts: operation.attempts,
              command: update.command,
              eventId: update.eventId,
              expectedEtag: update.expectedEtag,
              expectedSyncId: update.expectedSyncId,
              message: operation.message,
            ),
          );
          break;
        case CalendarSyncOperationType.delete:
          final deletion = plan.deletes.firstWhere(
            (item) => item.eventId == operation.referenceId,
          );
          failedOperations.add(
            FailedSyncOperation(
              historyId: historyId,
              type: operation.type,
              referenceId: operation.referenceId,
              attempts: operation.attempts,
              eventId: deletion.eventId,
              calendarId: deletion.calendarId,
              expectedEtag: deletion.expectedEtag,
              expectedSyncId: deletion.expectedSyncId,
              message: operation.message,
            ),
          );
          break;
        case CalendarSyncOperationType.verify:
          break;
      }
    }
  }

  Future<void> _updateOperationLedgerAfterReadBack(
    CalendarSyncLease? lease,
    List<CalendarSyncOperationResult> operations, {
    required bool readBackAttempted,
  }) async {
    final gateway = coordinationGateway;
    if (gateway == null || lease == null || !readBackAttempted) return;
    for (final operation in operations) {
      if (operation.type == CalendarSyncOperationType.verify) {
        continue;
      }
      try {
        await gateway.updateOperation(
          lease: lease,
          operationKey: _ledgerOperationKey(
            operation.type,
            operation.referenceId,
          ),
          status: operation.success ? 'succeeded' : 'failed',
          attemptCount: operation.attempts,
          providerEventId:
              operation.readBackEventId ?? operation.providerEventId,
          lastError: operation.success ? null : 'provider_readback_failed',
        );
      } catch (_) {
        // The local history still records the read-back result; the lease
        // expires if the backend ledger cannot be updated.
      }
    }
  }

  Future<_RetryInsertResult> _retryInsert(
    CalendarSyncCommand command,
    CalendarSyncInsertReconciler reconciler,
  ) async {
    Object? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final created = await _gateway.insert(command);
        return _RetryInsertResult(
          result: CalendarSyncOperationResult(
            type: CalendarSyncOperationType.insert,
            referenceId: command.syncId,
            success: true,
            providerEventId: created.eventId.isEmpty ? null : created.eventId,
            attempts: attempt,
          ),
          attempts: attempt,
        );
      } catch (error) {
        lastError = error;
        try {
          final existing = await reconciler.findExisting(command);
          if (existing != null) {
            return _RetryInsertResult(
              result: CalendarSyncOperationResult(
                type: CalendarSyncOperationType.insert,
                referenceId: command.syncId,
                success: true,
                providerEventId: existing.eventId.isEmpty
                    ? null
                    : existing.eventId,
                attempts: attempt,
              ),
              attempts: attempt,
            );
          }
        } catch (verificationError) {
          return _RetryInsertResult(
            result: CalendarSyncOperationResult(
              type: CalendarSyncOperationType.insert,
              referenceId: command.syncId,
              success: false,
              message:
                  'Insert failed and its provider outcome could not be verified: '
                  '$error; verification failed: $verificationError',
              attempts: attempt,
            ),
            attempts: attempt,
          );
        }

        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
        }
      }
    }

    return _RetryInsertResult(
      result: CalendarSyncOperationResult(
        type: CalendarSyncOperationType.insert,
        referenceId: command.syncId,
        success: false,
        message: lastError?.toString(),
        attempts: maxAttempts,
      ),
      attempts: maxAttempts,
    );
  }

  Future<CalendarSyncOperationResult> _retry({
    required CalendarSyncOperationType type,
    required String referenceId,
    required Future<Object?> Function() operation,
  }) async {
    Object? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final value = await operation();
        return CalendarSyncOperationResult(
          type: type,
          referenceId: referenceId,
          success: true,
          providerEventId:
              value is ManagedCalendarEvent && value.eventId.isNotEmpty
              ? value.eventId
              : null,
          attempts: attempt,
        );
      } catch (error) {
        lastError = error;
        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
        }
      }
    }

    return CalendarSyncOperationResult(
      type: type,
      referenceId: referenceId,
      success: false,
      message: lastError?.toString(),
      attempts: maxAttempts,
    );
  }
}

String? _safeLedgerErrorCode(String? message) {
  if (message == null || message.trim().isEmpty) return null;
  final normalized = message.toLowerCase();
  if (normalized.contains('etag') || normalized.contains('precondition')) {
    return 'stale_precondition';
  }
  if (normalized.contains('timeout') || normalized.contains('timed out')) {
    return 'provider_timeout';
  }
  if (normalized.contains('not found') || normalized.contains('404')) {
    return 'provider_event_not_found';
  }
  return 'provider_operation_failed';
}

String _ledgerOperationKey(CalendarSyncOperationType type, String referenceId) {
  final digest = sha256.convert(utf8.encode(referenceId));
  return '${type.name}:$digest';
}

Map<String, Object?> _commandPayload(CalendarSyncCommand command) => {
  'sync_id': command.syncId,
  'title': command.title,
  'start': command.start.toIso8601String(),
  'end': command.end.toIso8601String(),
  'description': command.description,
  'color_id': command.colorId,
  'calendar_id': command.calendarId,
};

class _RetryInsertResult {
  const _RetryInsertResult({required this.result, required this.attempts});

  final CalendarSyncOperationResult result;
  final int attempts;
}

Object? _canonicalizeJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return {
      for (final key in keys) key: _canonicalizeJson(value[key]),
    };
  }
  if (value is List) {
    return value.map(_canonicalizeJson).toList(growable: false);
  }
  return value;
}

String _canonicalJson(Map<String, Object?> value) =>
    jsonEncode(_canonicalizeJson(value));

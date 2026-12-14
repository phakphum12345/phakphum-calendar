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

class ResumeSyncResult {
  const ResumeSyncResult({
    required this.historyEntry,
    required this.operations,
  });
  final SyncHistoryEntry historyEntry;
  final List<CalendarSyncOperationResult> operations;
  bool get completed => operations.every((item) => item.success);
}

class ResumeSyncService {
  const ResumeSyncService({
    required this._gateway,
    required this._historyRepository,
    required this._failedRepository,
    this.coordinationGateway,
  });

  final CalendarSyncGateway _gateway;
  final SyncHistoryRepository _historyRepository;
  final FailedSyncRepository _failedRepository;
  final CalendarSyncCoordinationGateway? coordinationGateway;

  /// Reads server-side run summaries for the history screen. The backend
  /// returns aggregate counts only; encrypted event payloads are not fetched.
  static Future<List<SyncHistoryEntry>> listServerHistory(
    CalendarSyncCoordinationGateway coordination, {
    int limit = 100,
  }) async {
    final runs = await coordination.listRuns(limit: limit);
    return runs.map((run) {
      final status = switch (run.status) {
        'running' => SyncHistoryStatus.running,
        'success' => SyncHistoryStatus.success,
        'partial_success' => SyncHistoryStatus.partialSuccess,
        'failed' => SyncHistoryStatus.failure,
        'cancelled' => SyncHistoryStatus.failure,
        'expired' => SyncHistoryStatus.failure,
        _ => SyncHistoryStatus.failure,
      };
      return SyncHistoryEntry(
        id: run.runId,
        startedAt: run.startedAt,
        finishedAt: run.finishedAt,
        status: status,
        inserted: run.insertedCount,
        updated: run.updatedCount,
        deleted: run.deletedCount,
        failed: run.failedCount,
        pending: run.pendingCount,
        message: 'Server run: ${run.status}',
        scheduleId: run.scheduleId,
        serverRunId: run.runId,
      );
    }).toList(growable: false);
  }

  /// Rebuilds a local recovery queue from the owner-scoped durable ledger.
  ///
  /// This method is explicit; it is never invoked automatically at startup.
  /// Provider mutations still pass through the normal lease, ETag and
  /// idempotency checks in [resume].
  Future<ResumeSyncResult> recoverRun(String runId) =>
      _recoverRun(runId, historyId: runId);

  /// Recovers a local history item using the durable server run ID captured
  /// when the original synchronization acquired its cross-device lease.
  Future<ResumeSyncResult> recoverHistory(String historyId) async {
    final history = await _historyRepository.findById(historyId);
    if (history == null) throw StateError('Sync history entry not found.');
    final runId = history.serverRunId;
    if (runId == null || runId.trim().isEmpty) {
      throw StateError('This history entry has no durable server run to recover.');
    }
    return _recoverRun(runId, historyId: historyId);
  }

  Future<ResumeSyncResult> _recoverRun(
    String runId, {
    required String historyId,
  }) async {
    final coordination = coordinationGateway;
    if (coordination == null) {
      throw StateError('Durable Calendar recovery requires a configured backend.');
    }

    final run = await coordination.getRun(runId);
    if (run == null) {
      throw StateError('No durable server run exists for this history entry; no Calendar operation was replayed.');
    }
    const recoverableRunStatuses = {
      'running',
      'partial_success',
      'failed',
      'cancelled',
      'expired',
    };
    if (!recoverableRunStatuses.contains(run.status)) {
      throw StateError(
        'Server run status "${run.status}" is not eligible for recovery; no Calendar operation was replayed.',
      );
    }
    final ledger = await coordination.listOperations(runId);
    if (ledger.isEmpty) {
      throw StateError(
        'The durable server run has no operation records; recovery cannot confirm completion or replay Calendar changes.',
      );
    }
    final succeeded = ledger.where((item) => item.status == 'succeeded');
    final pending = ledger.where((item) => item.status != 'succeeded').toList();
    if (pending.isEmpty) {
      throw StateError(
        'The server run is not marked successful but has no unfinished operations; manual provider verification is required.',
      );
    }
    final recovered = pending
        .map((item) => _failedOperationFromLedger(run, item, historyId: historyId))
        .toList(growable: false);

    final history = SyncHistoryEntry(
      id: historyId,
      startedAt: run.startedAt,
      status: SyncHistoryStatus.running,
      inserted: succeeded.where((item) => item.operationType == 'insert').length,
      updated: succeeded.where((item) => item.operationType == 'update').length,
      deleted: succeeded.where((item) => item.operationType == 'delete').length,
      failed: recovered.length,
      message: 'Recovered ${recovered.length} unfinished operation(s) from the durable ledger.',
      scheduleId: run.scheduleId,
      serverRunId: run.runId,
    );

    await _historyRepository.save(history);
    await _failedRepository.replaceForHistory(historyId, recovered);
    return resume(historyId);
  }

  Future<ResumeSyncResult> resume(String historyId) async {
    final original = await _historyRepository.findById(historyId);
    if (original == null) throw StateError('Sync history entry not found.');
    final failed = await _failedRepository.listForHistory(historyId);
    final remaining = <FailedSyncOperation>[];
    final results = <CalendarSyncOperationResult>[];
    var inserted = original.inserted;
    var updated = original.updated;
    var deleted = original.deleted;
    final insertReconciler = CalendarSyncInsertReconciler(_gateway);
    final coordination = coordinationGateway;
    CalendarSyncLease? lease;
    var leaseStatus = 'failed';

    if (coordination != null && failed.isNotEmpty) {
      final calendarId = failed.first.calendarId;
      if (failed.any((item) => item.calendarId != calendarId)) {
        throw StateError('A resume batch cannot span multiple Calendar IDs.');
      }
      if (original.scheduleId.trim().isEmpty ||
          original.scheduleId == 'unknown') {
        throw StateError(
          'Cannot resume server-coordinated sync without the original Schedule ID.',
        );
      }
      try {
        final acquiredLease = await coordination.acquire(
          calendarId: calendarId,
          scheduleId: original.scheduleId,
        );
        lease = acquiredLease;
        await _historyRepository.save(
          SyncHistoryEntry(
            id: original.id,
            startedAt: original.startedAt,
            status: SyncHistoryStatus.running,
            inserted: original.inserted,
            updated: original.updated,
            deleted: original.deleted,
            failed: original.failed,
            message: original.message,
            scheduleId: original.scheduleId,
            serverRunId: acquiredLease.runId,
          ),
        );
      } catch (error) {
        final activeLease = lease;
        if (activeLease != null) {
          try {
            await coordination.release(
              lease: activeLease,
              status: 'failed',
            );
          } catch (_) {
            // The lease expires automatically if release cannot be confirmed.
          }
        }
        await _historyRepository.save(
          original.copyWith(
            finishedAt: DateTime.now(),
            status: SyncHistoryStatus.failure,
            message: 'Resume was blocked before Calendar operations started: $error',
          ),
        );
        rethrow;
      }
    }

    try {
      for (final item in failed) {
        final operationKey = _ledgerOperationKey(item.type, item.referenceId);
        if (coordination != null && lease != null) {
          await coordination.heartbeat(lease);
          await coordination.recordOperation(
            lease: lease,
            operationKey: operationKey,
            operationType: item.type.name,
            payloadHash: _payloadHash(item),
            operationPayload: _operationPayload(item),
          );
          await coordination.updateOperation(
            lease: lease,
            operationKey: operationKey,
            status: 'running',
            attemptCount: item.attempts + 1,
          );
        }

        String? providerEventId;
        String? readBackEventId;
        var readBackVerified = false;
        try {
          if (item.type == CalendarSyncOperationType.insert) {
            final command = item.command;
            if (command == null) throw StateError('Insert command missing.');
            final existing = await insertReconciler.findExisting(command);
            if (existing == null) {
              try {
                await _gateway.insert(command);
              } catch (_) {
                // The provider may have accepted the insert even if the
                // response was lost. Reconcile by deterministic Sync ID.
                final reconciled = await insertReconciler.findExisting(command);
                if (reconciled == null) rethrow;
              }
            }
            final verified = await insertReconciler.findExisting(command);
            if (verified == null || !_matchesCommand(verified, command)) {
              throw StateError(
                'Resumed insert could not be confirmed by provider read-back.',
              );
            }
            providerEventId = verified.eventId.isEmpty
                ? null
                : verified.eventId;
            readBackEventId = providerEventId;
            readBackVerified = true;
            inserted++;
          } else if (item.type == CalendarSyncOperationType.update) {
            final command = item.command;
            final eventId = item.eventId;
            if (command == null || eventId == null) {
              throw StateError('Update payload incomplete.');
            }
            if (_gateway is! ConditionalCalendarSyncGateway) {
              throw StateError(
                'Cannot resume a Calendar update without conditional ETag support.',
              );
            }
            if (_gateway is! CalendarEventReadBackGateway) {
              throw StateError(
                'Cannot resume a Calendar update without provider read-back support.',
              );
            }
            final etag = item.expectedEtag;
            if (etag == null || etag.trim().isEmpty) {
              throw StateError(
                'Cannot resume a Calendar update without its original provider ETag.',
              );
            }
            await (_gateway as ConditionalCalendarSyncGateway)
                .updateConditionally(
                  eventId: eventId,
                  expectedEtag: etag,
                  expectedSyncId: item.expectedSyncId,
                  command: command,
                );
            final verified = await (_gateway as CalendarEventReadBackGateway)
                .getEventById(
                  eventId: eventId,
                  calendarId: command.calendarId,
                );
            if (verified == null ||
                verified.eventId != eventId ||
                !_matchesCommand(verified, command)) {
              throw StateError(
                'Resumed Calendar update was not confirmed by provider read-back.',
              );
            }
            providerEventId = verified.eventId;
            readBackEventId = verified.eventId;
            readBackVerified = true;
            updated++;
          } else {
            final eventId = item.eventId;
            if (eventId == null) throw StateError('Delete event ID missing.');
            if (_gateway is! ConditionalCalendarSyncGateway) {
              throw StateError(
                'Cannot resume a Calendar delete without conditional ETag support.',
              );
            }
            if (_gateway is! CalendarEventReadBackGateway) {
              throw StateError(
                'Cannot resume a Calendar delete without provider read-back support.',
              );
            }
            final etag = item.expectedEtag;
            if (etag == null || etag.trim().isEmpty) {
              throw StateError(
                'Cannot resume a Calendar delete without its original provider ETag.',
              );
            }
            await (_gateway as ConditionalCalendarSyncGateway)
                .deleteConditionally(
                  eventId: eventId,
                  calendarId: item.calendarId,
                  expectedEtag: etag,
                  expectedSyncId: item.expectedSyncId,
                );
            final verified = await (_gateway as CalendarEventReadBackGateway)
                .getEventById(
                  eventId: eventId,
                  calendarId: item.calendarId,
                );
            if (verified != null) {
              throw StateError(
                'Resumed Calendar delete was not confirmed by provider read-back.',
              );
            }
            readBackVerified = true;
            deleted++;
          }
          if (coordination != null && lease != null) {
            await coordination.updateOperation(
              lease: lease,
              operationKey: operationKey,
              status: 'succeeded',
              attemptCount: item.attempts + 1,
              providerEventId: providerEventId,
            );
          }
          results.add(
            CalendarSyncOperationResult(
              type: item.type,
              referenceId: item.referenceId,
              success: true,
              providerEventId: providerEventId,
              attempts: item.attempts + 1,
              readBackVerified: readBackVerified,
              readBackEventId: readBackEventId,
            ),
          );
        } catch (error) {
          if (coordination != null && lease != null) {
            await coordination.updateOperation(
              lease: lease,
              operationKey: operationKey,
              status: 'failed',
              attemptCount: item.attempts + 1,
              lastError: 'resume_operation_exception',
            );
          }
          remaining.add(
            FailedSyncOperation(
              historyId: item.historyId,
              type: item.type,
              referenceId: item.referenceId,
              attempts: item.attempts + 1,
              command: item.command,
              eventId: item.eventId,
              calendarId: item.calendarId,
              expectedEtag: item.expectedEtag,
              expectedSyncId: item.expectedSyncId,
              message: error.toString(),
            ),
          );
          results.add(
            CalendarSyncOperationResult(
              type: item.type,
              referenceId: item.referenceId,
              success: false,
              message: error.toString(),
              attempts: item.attempts + 1,
            ),
          );
        }
      }

      await _failedRepository.replaceForHistory(historyId, remaining);
      final history = original.copyWith(
        finishedAt: DateTime.now(),
        status: remaining.isEmpty
            ? SyncHistoryStatus.success
            : SyncHistoryStatus.partialSuccess,
        inserted: inserted,
        updated: updated,
        deleted: deleted,
        failed: remaining.length,
        message: remaining.isEmpty
            ? 'All failed operations resumed successfully.'
            : '${remaining.length} operation(s) still failed.',
        serverRunId: lease?.runId ?? original.serverRunId,
        operations: _mergeResumedHistoryOperations(
          original.operations,
          results,
        ),
      );
      await _historyRepository.save(history);
      leaseStatus = remaining.isEmpty ? 'success' : 'partial_success';
      return ResumeSyncResult(historyEntry: history, operations: results);
    } finally {
      if (coordination != null && lease != null) {
        try {
          await coordination.release(lease: lease, status: leaseStatus);
        } catch (_) {
          // The lease expires automatically if release cannot be confirmed.
        }
      }
    }
  }
}

FailedSyncOperation _failedOperationFromLedger(
  CalendarSyncRunRecord run,
  CalendarSyncOperationRecord record, {
  required String historyId,
}) {
  final matchingTypes = CalendarSyncOperationType.values
      .where((value) => value.name == record.operationType)
      .toList(growable: false);
  if (matchingTypes.isEmpty ||
      matchingTypes.single == CalendarSyncOperationType.verify ||
      !['prepared', 'running', 'failed'].contains(record.status)) {
    throw FormatException(
      'Durable operation ${record.operationKey} has an unsupported recovery state.',
    );
  }

  final type = matchingTypes.single;
  final payload = record.operationPayload;
  String requiredString(String key) {
    final value = payload[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
        'Durable operation ${record.operationKey} is missing $key.',
      );
    }
    return value;
  }

  final command = switch (type) {
    CalendarSyncOperationType.insert || CalendarSyncOperationType.update =>
      CalendarSyncCommand(
        syncId: requiredString('sync_id'),
        title: requiredString('title'),
        start: DateTime.parse(requiredString('start')),
        end: DateTime.parse(requiredString('end')),
        description: payload['description']?.toString(),
        colorId: payload['color_id']?.toString(),
        calendarId: payload['calendar_id']?.toString() ?? run.calendarId,
      ),
    CalendarSyncOperationType.delete => null,
    CalendarSyncOperationType.verify =>
      throw FormatException('Read-back verification records cannot be replayed as writes.'),
  };
  final eventId = payload['event_id']?.toString();
  final referenceId = switch (type) {
    CalendarSyncOperationType.insert || CalendarSyncOperationType.update =>
      command!.syncId,
    CalendarSyncOperationType.delete =>
      eventId == null || eventId.isEmpty
          ? throw FormatException('Delete operation is missing event_id.')
          : eventId,
    CalendarSyncOperationType.verify =>
      throw FormatException('Read-back verification records cannot be replayed as writes.'),
  };

  return FailedSyncOperation(
    historyId: historyId,
    type: type,
    referenceId: referenceId,
    attempts: record.attemptCount,
    command: command,
    eventId: eventId,
    calendarId: payload['calendar_id']?.toString() ?? run.calendarId,
    message: record.lastError,
    expectedEtag: payload['expected_etag']?.toString(),
    expectedSyncId: payload['expected_sync_id']?.toString(),
  );
}




List<SyncHistoryOperation> _mergeResumedHistoryOperations(
  List<SyncHistoryOperation> original,
  List<CalendarSyncOperationResult> resumed,
) {
  final operationsByKey = <String, SyncHistoryOperation>{
    for (final operation in original)
      '${operation.type}:${operation.referenceId}': operation,
  };
  for (final result in resumed) {
    operationsByKey['${result.type.name}:${result.referenceId}'] =
        SyncHistoryOperation(
          type: result.type.name,
          referenceId: result.referenceId,
          success: result.success,
          message: result.message,
          providerEventId: result.providerEventId,
          attempts: result.attempts,
          readBackVerified: result.readBackVerified,
          readBackEventId: result.readBackEventId,
        );
  }
  return List.unmodifiable(operationsByKey.values);
}

bool _matchesCommand(
  ManagedCalendarEvent event,
  CalendarSyncCommand command,
) {
  String normalize(String? value) =>
      (value ?? '').replaceAll('\r\n', '\n').trim();
  return event.syncId == command.syncId &&
      event.title.trim() == command.title.trim() &&
      event.start.isAtSameMomentAs(command.start) &&
      event.end.isAtSameMomentAs(command.end) &&
      normalize(event.description) == normalize(command.description) &&
      event.colorId == command.colorId;
}

String _ledgerOperationKey(CalendarSyncOperationType type, String referenceId) {
  final digest = sha256.convert(utf8.encode(referenceId));
  return '${type.name}:$digest';
}

Map<String, Object?> _operationPayload(FailedSyncOperation item) {
  final command = item.command;
  if (item.type == CalendarSyncOperationType.insert) {
    if (command == null) throw StateError('Insert command missing.');
    return _commandPayload(command);
  }
  if (item.type == CalendarSyncOperationType.update) {
    if (command == null) throw StateError('Update command missing.');
    return {
      'event_id': item.eventId,
      'expected_etag': item.expectedEtag,
      'expected_sync_id': item.expectedSyncId,
      ..._commandPayload(command),
    };
  }
  if (item.type == CalendarSyncOperationType.verify) {
    throw StateError('Read-back verification records cannot be resumed as writes.');
  }
  return {
    'event_id': item.eventId,
    'calendar_id': item.calendarId,
    'expected_etag': item.expectedEtag,
    'expected_sync_id': item.expectedSyncId,
  };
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

String _payloadHash(FailedSyncOperation item) {
  return sha256.convert(utf8.encode(_canonicalJson(_operationPayload(item)))).toString();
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

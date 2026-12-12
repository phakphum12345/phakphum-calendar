enum SyncHistoryStatus { running, success, partialSuccess, failure }

class SyncHistoryOperation {
  const SyncHistoryOperation({
    required this.type,
    required this.referenceId,
    required this.success,
    this.message,
    this.providerEventId,
    this.attempts = 0,
    this.readBackVerified = false,
    this.readBackEventId,
  });

  final String type;
  final String referenceId;
  final bool success;
  final String? message;
  final String? providerEventId;
  final int attempts;
  final bool readBackVerified;
  final String? readBackEventId;
}

class SyncHistoryEntry {
  const SyncHistoryEntry({
    required this.id,
    required this.startedAt,
    required this.status,
    required this.inserted,
    required this.updated,
    required this.deleted,
    required this.failed,
    this.pending = 0,
    this.finishedAt,
    this.message,
    this.scheduleId = 'unknown',
    this.serverRunId,
    this.operations = const [],
  });

  final String id;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final SyncHistoryStatus status;
  final int inserted;
  final int updated;
  final int deleted;
  final int failed;
  final int pending;
  final String? message;
  final String scheduleId;
  final String? serverRunId;
  final List<SyncHistoryOperation> operations;

  SyncHistoryEntry copyWith({
    DateTime? finishedAt,
    SyncHistoryStatus? status,
    int? inserted,
    int? updated,
    int? deleted,
    int? failed,
    int? pending,
    String? message,
    String? scheduleId,
    String? serverRunId,
    List<SyncHistoryOperation>? operations,
  }) {
    return SyncHistoryEntry(
      id: id,
      startedAt: startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      status: status ?? this.status,
      inserted: inserted ?? this.inserted,
      updated: updated ?? this.updated,
      deleted: deleted ?? this.deleted,
      failed: failed ?? this.failed,
      pending: pending ?? this.pending,
      message: message ?? this.message,
      scheduleId: scheduleId ?? this.scheduleId,
      serverRunId: serverRunId ?? this.serverRunId,
      operations: operations ?? this.operations,
    );
  }
}

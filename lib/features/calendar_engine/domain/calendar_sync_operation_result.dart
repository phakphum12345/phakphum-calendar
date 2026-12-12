enum CalendarSyncOperationType { insert, update, delete, verify }

class CalendarSyncOperationResult {
  const CalendarSyncOperationResult({
    required this.type,
    required this.referenceId,
    required this.success,
    this.message,
    this.providerEventId,
    this.attempts = 0,
    this.readBackVerified = false,
    this.readBackEventId,
  });

  final CalendarSyncOperationType type;
  final String referenceId;
  final bool success;
  final String? message;
  final String? providerEventId;
  final int attempts;
  final bool readBackVerified;
  final String? readBackEventId;

  CalendarSyncOperationResult copyWith({
    bool? success,
    String? message,
    String? providerEventId,
    int? attempts,
    bool? readBackVerified,
    String? readBackEventId,
    bool clearReadBackEventId = false,
  }) =>
      CalendarSyncOperationResult(
        type: type,
        referenceId: referenceId,
        success: success ?? this.success,
        message: message ?? this.message,
        providerEventId: providerEventId ?? this.providerEventId,
        attempts: attempts ?? this.attempts,
        readBackVerified: readBackVerified ?? this.readBackVerified,
        readBackEventId: clearReadBackEventId
            ? null
            : readBackEventId ?? this.readBackEventId,
      );
}

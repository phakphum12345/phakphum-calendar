import '../../core/result/result.dart';

/// Imports a deletion tombstone only while the destination identity is
/// exactly absent at the revision captured by the restore preview.
///
/// Implementations must never delete a live Schedule through this capability.
/// Repeating an import for an already-deleted identity must be idempotent.
abstract interface class ConditionalScheduleTombstoneWriter {
  Future<Result<void>> writeTombstoneIfAbsent({
    required String scheduleId,
    required String expectedAbsentRevision,
    required String deletedFromRevision,
  });
}

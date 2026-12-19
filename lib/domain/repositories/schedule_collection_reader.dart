import '../../core/result/result.dart';
import '../entities/schedule.dart';

/// One durable canonical Schedule identity discovered in a local store.
///
/// A tombstone is deliberately represented separately from an absent ID so a
/// workspace backup never silently forgets a deleted Schedule identity.
class ScheduleCollectionEntry {
  const ScheduleCollectionEntry({
    required this.id,
    required this.revision,
    required this.isDeleted,
    this.schedule,
    this.deletedFromRevision,
  });

  final String id;
  final String revision;
  final bool isDeleted;
  final Schedule? schedule;
  final String? deletedFromRevision;
}

/// Optional capability for repositories that can enumerate all durable
/// Schedule identities without guessing IDs from application state.
abstract interface class ScheduleCollectionReader {
  Future<Result<List<ScheduleCollectionEntry>>> readAll();
}

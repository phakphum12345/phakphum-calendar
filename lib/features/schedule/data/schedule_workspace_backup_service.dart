import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/schedule.dart';
import '../../../domain/repositories/conditional_schedule_tombstone_writer.dart';
import '../../../domain/repositories/conditional_schedule_writer.dart';
import '../../../domain/repositories/schedule_collection_reader.dart';
import '../../../domain/repositories/schedule_repository.dart';
import '../../../domain/repositories/schedule_revision_source.dart';
import 'schedule_json_codec.dart';

part 'schedule_workspace_backup_artifact.dart';

class ScheduleWorkspaceBackupService {
  const ScheduleWorkspaceBackupService({
    required this.repository,
    this.backupCodec = const ScheduleWorkspaceBackupCodec(),
  });

  final ScheduleRepository repository;
  final ScheduleWorkspaceBackupCodec backupCodec;

  Future<Result<String>> exportWorkspace({
    DateTime? exportedAtUtc,
  }) async {
    if (repository is! ScheduleCollectionReader) {
      return const PersistenceFailure(
        'The configured Schedule repository cannot enumerate a complete local workspace.',
      );
    }
    try {
      final reader = repository as ScheduleCollectionReader;
      List<ScheduleCollectionEntry>? stableEntries;
      for (var attempt = 0; attempt < 3; attempt++) {
        final firstRead = await reader.readAll();
        if (firstRead is Failure<List<ScheduleCollectionEntry>>) {
          return PersistenceFailure(
            'Could not read every local Schedule and tombstone for backup.',
            cause: firstRead,
          );
        }
        final secondRead = await reader.readAll();
        if (secondRead is Failure<List<ScheduleCollectionEntry>>) {
          return PersistenceFailure(
            'Could not verify a stable local Schedule workspace snapshot.',
            cause: secondRead,
          );
        }
        final firstEntries =
            (firstRead as Success<List<ScheduleCollectionEntry>>).value;
        final secondEntries =
            (secondRead as Success<List<ScheduleCollectionEntry>>).value;
        if (_sameCollectionSnapshot(firstEntries, secondEntries)) {
          stableEntries = secondEntries;
          break;
        }
      }
      final entries = stableEntries;
      if (entries == null) {
        return const ValidationFailure(
          'The Schedule workspace changed repeatedly during backup. No inconsistent backup was created; retry after edits finish.',
        );
      }
      return Success(
        backupCodec.encode(
          entries: entries,
          exportedAtUtc: exportedAtUtc ?? DateTime.now().toUtc(),
        ),
      );
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'The local Schedule workspace could not be encoded or verified safely.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'Could not create a stable local Schedule workspace backup.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<Result<ScheduleWorkspaceRestorePreview>> prepareRestorePreview(
    String source,
  ) async {
    if (repository is! ScheduleRevisionSource ||
        repository is! ConditionalScheduleWriter ||
        repository is! ConditionalScheduleTombstoneWriter ||
        repository is! ScheduleCollectionReader) {
      return const PersistenceFailure(
        'The configured Schedule repository does not support revision-aware workspace restore.',
      );
    }
    final ScheduleWorkspaceBackupArtifact artifact;
    try {
      artifact = backupCodec.decode(source);
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'The workspace Schedule backup artifact is invalid.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return ValidationFailure(
        'The workspace Schedule backup artifact could not be decoded.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final collectionResult =
        await (repository as ScheduleCollectionReader).readAll();
    if (collectionResult is Failure<List<ScheduleCollectionEntry>>) {
      return PersistenceFailure(
        'Could not inspect destination Schedule tombstones for restore preview.',
        cause: collectionResult,
      );
    }
    final destinationEntries = {
      for (final item in
          (collectionResult as Success<List<ScheduleCollectionEntry>>).value)
        item.id: item,
    };
    final revisionSource = repository as ScheduleRevisionSource;
    final items = <ScheduleWorkspaceRestorePreviewItem>[];
    for (final entry in artifact.entries) {
      final loaded = await repository.findById(entry.id);
      if (loaded is Failure<Schedule?>) {
        return PersistenceFailure(
          'Could not inspect destination Schedule "${entry.id}" during restore preview.',
          cause: loaded,
        );
      }
      final destination = (loaded as Success<Schedule?>).value;
      final currentRevision = revisionSource.currentRevisionFor(entry.id);
      final absentRevision =
          revisionSource.revisionForAbsentSchedule(entry.id);
      final String? expected;
      final ScheduleWorkspaceRestoreStatus status;
      if (entry.isDeleted) {
        final existingEntry = destinationEntries[entry.id];
        if (destination != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.destinationExists;
        } else if (existingEntry != null && existingEntry.isDeleted) {
          expected = null;
          status = existingEntry.revision != currentRevision ||
                  existingEntry.deletedFromRevision != entry.deletedFromRevision
              ? ScheduleWorkspaceRestoreStatus.destinationDeleted
              : ScheduleWorkspaceRestoreStatus.alreadyDeleted;
        } else if (absentRevision != null) {
          expected = absentRevision;
          status = ScheduleWorkspaceRestoreStatus.readyTombstone;
        } else if (currentRevision != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.destinationDeleted;
        } else {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.revisionUnavailable;
        }
      } else if (destination != null) {
        expected = null;
        status = backupCodec.scheduleCodec.encode(destination) ==
                backupCodec.scheduleCodec.encode(entry.schedule!)
            ? ScheduleWorkspaceRestoreStatus.alreadyRestored
            : ScheduleWorkspaceRestoreStatus.destinationExists;
      } else if (absentRevision != null) {
        expected = absentRevision;
        status = ScheduleWorkspaceRestoreStatus.ready;
      } else if (currentRevision != null) {
        expected = null;
        status = ScheduleWorkspaceRestoreStatus.destinationDeleted;
      } else {
        expected = null;
        status = ScheduleWorkspaceRestoreStatus.revisionUnavailable;
      }
      items.add(
        ScheduleWorkspaceRestorePreviewItem._(
          scheduleId: entry.id,
          isDeleted: entry.isDeleted,
          scheduleName: entry.schedule?.name,
          status: status,
          destinationRevision: currentRevision,
          expectedDestinationRevision: expected,
        ),
      );
    }
    return Success(
      ScheduleWorkspaceRestorePreview._(
        artifact: artifact,
        items: List.unmodifiable(items),
        _repository: repository,
      ),
    );
  }

  Future<Result<ScheduleWorkspaceRestoreReport>> restoreFromPreview(
    ScheduleWorkspaceRestorePreview preview, {
    required bool confirmed,
  }) async {
    if (!confirmed) {
      return const ValidationFailure(
        'Explicit confirmation is required before restoring the Schedule workspace.',
      );
    }
    if (!identical(preview._repository, repository)) {
      return const ValidationFailure(
        'The workspace restore preview belongs to a different Schedule repository.',
      );
    }
    if (!preview.canRestore) {
      return const ValidationFailure(
        'The workspace restore preview contains destination conflicts or unavailable revisions. Resolve them with a fresh preview before restoring.',
      );
    }
    if (repository is! ScheduleRevisionSource ||
        repository is! ConditionalScheduleWriter ||
        repository is! ConditionalScheduleTombstoneWriter ||
        repository is! ScheduleCollectionReader) {
      return const PersistenceFailure(
        'The configured Schedule repository no longer supports conditional workspace restore.',
      );
    }

    final destinationResult =
        await (repository as ScheduleCollectionReader).readAll();
    if (destinationResult is Failure<List<ScheduleCollectionEntry>>) {
      return PersistenceFailure(
        'Could not inspect destination Schedule tombstones before restore.',
        cause: destinationResult,
      );
    }
    final destinationEntries = {
      for (final item in
          (destinationResult as Success<List<ScheduleCollectionEntry>>).value)
        item.id: item,
    };
    final revisionSource = repository as ScheduleRevisionSource;
    final writer = repository as ConditionalScheduleWriter;
    final tombstoneWriter = repository as ConditionalScheduleTombstoneWriter;
    final outcomes = <ScheduleWorkspaceRestoreItemResult>[];
    for (final entry in preview.artifact.entries) {
      final planned = preview.items.singleWhere(
        (item) => item.scheduleId == entry.id,
      );
      if (planned.status == ScheduleWorkspaceRestoreStatus.destinationExists ||
          planned.status == ScheduleWorkspaceRestoreStatus.destinationDeleted ||
          planned.status == ScheduleWorkspaceRestoreStatus.revisionUnavailable) {
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: planned.status ==
                    ScheduleWorkspaceRestoreStatus.revisionUnavailable
                ? ScheduleWorkspaceRestoreOutcome.revisionUnavailable
                : ScheduleWorkspaceRestoreOutcome.conflict,
            message: 'The destination was not eligible in the captured preview.',
          ),
        );
        continue;
      }

      final loaded = await repository.findById(entry.id);
      if (loaded is Failure<Schedule?>) {
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.failed,
            message: 'Could not re-read the destination Schedule before restore.',
          ),
        );
        continue;
      }
      final destination = (loaded as Success<Schedule?>).value;
      final currentRevision = revisionSource.currentRevisionFor(entry.id);
      final absentRevision =
          revisionSource.revisionForAbsentSchedule(entry.id);

      if (entry.isDeleted && destination == null && absentRevision == null) {
        final existingEntry = destinationEntries[entry.id];
        final unchangedSincePreview =
            planned.destinationRevision != null &&
            planned.destinationRevision == currentRevision;
        final sameTombstone =
            existingEntry?.isDeleted == true &&
            existingEntry?.revision == currentRevision &&
            existingEntry?.deletedFromRevision == entry.deletedFromRevision;
        final ScheduleWorkspaceRestoreOutcome outcome;
        if (!unchangedSincePreview) {
          outcome = ScheduleWorkspaceRestoreOutcome.revisionChanged;
        } else if (sameTombstone) {
          outcome = ScheduleWorkspaceRestoreOutcome.alreadyDeleted;
        } else {
          outcome = ScheduleWorkspaceRestoreOutcome.conflict;
        }
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: outcome,
            message: outcome == ScheduleWorkspaceRestoreOutcome.conflict
                ? 'A different destination tombstone already exists.'
                : outcome == ScheduleWorkspaceRestoreOutcome.revisionChanged
                ? 'The destination tombstone changed after the restore preview.'
                : null,
          ),
        );
        continue;
      }
      if (!entry.isDeleted && destination != null) {
        final isSame = backupCodec.scheduleCodec.encode(destination) ==
            backupCodec.scheduleCodec.encode(entry.schedule!);
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: isSame
                ? ScheduleWorkspaceRestoreOutcome.alreadyRestored
                : ScheduleWorkspaceRestoreOutcome.conflict,
            message: isSame ? null : 'A different destination Schedule already exists.',
          ),
        );
        continue;
      }
      if (destination != null) {
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.conflict,
            message: 'A live destination Schedule cannot be replaced by a tombstone.',
          ),
        );
        continue;
      }
      final expectedRevision = planned._expectedDestinationRevision;
      if (expectedRevision == null ||
          absentRevision == null ||
          absentRevision != expectedRevision) {
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.revisionChanged,
            message: 'The destination changed after the restore preview. Refresh the preview.',
          ),
        );
        continue;
      }

      if (entry.isDeleted) {
        final result = await tombstoneWriter.writeTombstoneIfAbsent(
          scheduleId: entry.id,
          expectedAbsentRevision: expectedRevision,
          deletedFromRevision: entry.deletedFromRevision!,
        );
        if (result is Failure<void>) {
          outcomes.add(
            ScheduleWorkspaceRestoreItemResult(
              scheduleId: entry.id,
              outcome: ScheduleWorkspaceRestoreOutcome.failed,
              message: result.message,
            ),
          );
          continue;
        }
        final verification = await repository.findById(entry.id);
        final collectionVerification =
            await (repository as ScheduleCollectionReader).readAll();
        final verifiedEntries = collectionVerification
            is Success<List<ScheduleCollectionEntry>>
            ? collectionVerification.value
                  .where((item) => item.id == entry.id)
                  .toList(growable: false)
            : const <ScheduleCollectionEntry>[];
        final verifiedTombstone =
            verifiedEntries.length == 1 ? verifiedEntries.single : null;
        if (verification is Failure<Schedule?> ||
            (verification as Success<Schedule?>).value != null ||
            revisionSource.revisionForAbsentSchedule(entry.id) != null ||
            revisionSource.currentRevisionFor(entry.id) == null ||
            collectionVerification is Failure<List<ScheduleCollectionEntry>> ||
            verifiedTombstone == null ||
            !verifiedTombstone.isDeleted ||
            verifiedTombstone.deletedFromRevision != entry.deletedFromRevision ||
            verifiedTombstone.revision !=
                revisionSource.currentRevisionFor(entry.id)) {
          outcomes.add(
            ScheduleWorkspaceRestoreItemResult(
              scheduleId: entry.id,
              outcome: ScheduleWorkspaceRestoreOutcome.readBackMismatch,
              message: 'The imported tombstone could not be verified after writing.',
            ),
          );
          continue;
        }
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.tombstoneRestored,
          ),
        );
        continue;
      }

      final saved = await writer.saveIfRevision(
        entry.schedule!,
        expectedRevision,
      );
      if (saved is Failure<Schedule>) {
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.failed,
            message: saved.message,
          ),
        );
        continue;
      }
      final verification = await repository.findById(entry.id);
      if (verification is Failure<Schedule?> ||
          (verification as Success<Schedule?>).value == null ||
          backupCodec.scheduleCodec.encode(
                verification.value!,
              ) !=
              backupCodec.scheduleCodec.encode(entry.schedule!)) {
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.readBackMismatch,
            message: 'The restored Schedule payload did not match the backup read-back.',
          ),
        );
        continue;
      }
      outcomes.add(
        ScheduleWorkspaceRestoreItemResult(
          scheduleId: entry.id,
          outcome: ScheduleWorkspaceRestoreOutcome.restored,
        ),
      );
    }
    return Success(
      ScheduleWorkspaceRestoreReport(items: List.unmodifiable(outcomes)),
    );
  }
  bool _sameCollectionSnapshot(
    List<ScheduleCollectionEntry> left,
    List<ScheduleCollectionEntry> right,
  ) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      final a = left[index];
      final b = right[index];
      if (a.id != b.id ||
          a.revision != b.revision ||
          a.isDeleted != b.isDeleted ||
          a.deletedFromRevision != b.deletedFromRevision) {
        return false;
      }
      if (a.schedule == null || b.schedule == null) {
        if (a.schedule != null || b.schedule != null) return false;
      } else if (backupCodec.scheduleCodec.encode(a.schedule!) !=
          backupCodec.scheduleCodec.encode(b.schedule!)) {
        return false;
      }
    }
    return true;
  }

}

import '../../../core/result/result.dart';
import '../../../domain/entities/schedule.dart';
import '../../../domain/repositories/conditional_schedule_writer.dart';
import '../../../domain/repositories/schedule_repository.dart';
import '../../../domain/repositories/schedule_revision_source.dart';
import 'canonical_schedule_backup_service.dart';

/// The destination state found while preparing a restore preview.
enum CanonicalScheduleBackupRestoreStatus {
  /// The destination is absent and has an exact revision for a conditional create.
  ready,

  /// A live Schedule already occupies the backup identity.
  destinationExists,

  /// The identity has a deletion tombstone and cannot be silently recreated.
  destinationDeleted,

  /// The repository could not provide a trustworthy absent-state revision.
  revisionUnavailable,
}

/// A read-only restore plan. Creating this value never writes to the destination.
class CanonicalScheduleBackupRestorePreview {
  const CanonicalScheduleBackupRestorePreview._({
    required this.scheduleId,
    required this.scheduleName,
    required this.sourceRevision,
    required this.exportedAtUtc,
    required this.fingerprint,
    required this.status,
    required this.destinationRevision,
    required String? expectedDestinationRevision,
    required CanonicalScheduleBackupArtifact artifact,
    required ScheduleRepository repository,
  }) : _expectedDestinationRevision = expectedDestinationRevision,
       _artifact = artifact,
       _repository = repository;

  /// Identity of the Schedule contained in the backup.
  final String scheduleId;

  /// Human-readable Schedule name shown in the confirmation screen.
  final String scheduleName;

  /// Revision of the source Schedule when the backup was exported.
  final String sourceRevision;

  /// UTC timestamp stored in the backup.
  final DateTime exportedAtUtc;

  /// SHA-256 fingerprint verified from the artifact payload.
  final String fingerprint;

  /// Destination state observed when the preview was prepared.
  final CanonicalScheduleBackupRestoreStatus status;

  /// Current destination revision, when the repository exposes one.
  final String? destinationRevision;

  /// Whether the preview can be conditionally restored without overwriting.
  bool get canRestore => status == CanonicalScheduleBackupRestoreStatus.ready;

  final String? _expectedDestinationRevision;
  final CanonicalScheduleBackupArtifact _artifact;
  final ScheduleRepository _repository;
}

/// Prepares and applies a revision-bound Schedule backup restore preview.
class CanonicalScheduleBackupRestorePreviewService {
  const CanonicalScheduleBackupRestorePreviewService({
    required this.repository,
    this.artifactCodec = const CanonicalScheduleBackupArtifactCodec(),
  });

  final ScheduleRepository repository;
  final CanonicalScheduleBackupArtifactCodec artifactCodec;

  /// Exports the persisted canonical Schedule using the shared artifact codec.
  ///
  /// Keep export encoding in [CanonicalScheduleBackupService] so backup and
  /// restore preview workflows cannot drift into separate artifact formats.
  Future<Result<String>> exportPersistedSchedule(
    String scheduleId, {
    DateTime? exportedAtUtc,
  }) {
    return CanonicalScheduleBackupService(
      repository: repository,
      artifactCodec: artifactCodec,
    ).exportPersistedSchedule(
      scheduleId,
      exportedAtUtc: exportedAtUtc,
    );
  }

  /// Reads and verifies a restore artifact and returns a destination preview.
  ///
  /// This method never writes to the repository. The preview captures the
  /// exact absent-state revision so a later confirmation cannot overwrite a
  /// Schedule created or changed after the preview was displayed.
  Future<Result<CanonicalScheduleBackupRestorePreview>> prepareRestorePreview(
    String source,
  ) async {
    if (repository is! ScheduleRevisionSource ||
        repository is! ConditionalScheduleWriter) {
      return const PersistenceFailure(
        'The configured Schedule repository does not support revision-aware restore preview.',
      );
    }

    final CanonicalScheduleBackupArtifact artifact;
    try {
      artifact = artifactCodec.decode(source);
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'The Schedule backup artifact is invalid.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return ValidationFailure(
        'The Schedule backup artifact could not be decoded.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final loaded = await repository.findById(artifact.schedule.id);
    if (loaded case Failure<Schedule?>()) {
      return _copyBackupRestoreFailure<Schedule?, CanonicalScheduleBackupRestorePreview>(
        loaded,
      );
    }

    final revisionSource = repository as ScheduleRevisionSource;
    final destinationRevision =
        revisionSource.currentRevisionFor(artifact.schedule.id);
    final expectedDestinationRevision =
        revisionSource.revisionForAbsentSchedule(artifact.schedule.id);
    final destination = (loaded as Success<Schedule?>).value;
    final status = destination != null
        ? CanonicalScheduleBackupRestoreStatus.destinationExists
        : expectedDestinationRevision != null
        ? CanonicalScheduleBackupRestoreStatus.ready
        : destinationRevision != null
        ? CanonicalScheduleBackupRestoreStatus.destinationDeleted
        : CanonicalScheduleBackupRestoreStatus.revisionUnavailable;

    return Success(
      CanonicalScheduleBackupRestorePreview._(
        scheduleId: artifact.schedule.id,
        scheduleName: artifact.schedule.name,
        sourceRevision: artifact.sourceRevision,
        exportedAtUtc: artifact.exportedAtUtc,
        fingerprint: artifact.fingerprint,
        status: status,
        destinationRevision: destinationRevision,
        expectedDestinationRevision: expectedDestinationRevision,
        artifact: artifact,
        repository: repository,
      ),
    );
  }

  /// Restores a previously prepared preview only after explicit confirmation.
  ///
  /// Before writing, this method re-reads the destination and requires the
  /// exact absent-state revision captured by [preview]. It then verifies the
  /// persisted canonical payload by reading it back.
  Future<Result<Schedule>> restoreFromPreview(
    CanonicalScheduleBackupRestorePreview preview, {
    required bool confirmed,
  }) async {
    if (!confirmed) {
      return const ValidationFailure(
        'Explicit confirmation is required before restoring a Schedule backup.',
      );
    }
    if (!identical(preview._repository, repository)) {
      return const ValidationFailure(
        'The restore preview belongs to a different Schedule repository.',
      );
    }
    final expectedRevision = preview._expectedDestinationRevision;
    if (!preview.canRestore || expectedRevision == null) {
      return ValidationFailure(
        switch (preview.status) {
          CanonicalScheduleBackupRestoreStatus.destinationExists =>
            'Schedule "${preview.scheduleId}" already exists. Restore did not overwrite it.',
          CanonicalScheduleBackupRestoreStatus.destinationDeleted =>
            'Schedule "${preview.scheduleId}" has a deletion tombstone and cannot be recreated.',
          CanonicalScheduleBackupRestoreStatus.revisionUnavailable =>
            'The destination has no trustworthy absent-state revision.',
          CanonicalScheduleBackupRestoreStatus.ready =>
            'The restore preview is missing its expected destination revision.',
        },
      );
    }
    if (repository is! ScheduleRevisionSource ||
        repository is! ConditionalScheduleWriter) {
      return const PersistenceFailure(
        'The configured Schedule repository no longer supports conditional restore.',
      );
    }

    final loaded = await repository.findById(preview.scheduleId);
    if (loaded case Failure<Schedule?>()) {
      return _copyBackupRestoreFailure<Schedule?, Schedule>(loaded);
    }
    if ((loaded as Success<Schedule?>).value != null) {
      return ValidationFailure<Schedule>(
        'Schedule "${preview.scheduleId}" now exists. Refresh the preview before restoring.',
      );
    }

    final revisionSource = repository as ScheduleRevisionSource;
    final currentAbsentRevision =
        revisionSource.revisionForAbsentSchedule(preview.scheduleId);
    if (currentAbsentRevision != expectedRevision) {
      return ValidationFailure<Schedule>(
        'The destination changed after the restore preview. Refresh the preview before restoring.',
      );
    }

    final saved = await (repository as ConditionalScheduleWriter).saveIfRevision(
      preview._artifact.schedule,
      expectedRevision,
    );
    if (saved case Failure<Schedule>()) {
      return _copyBackupRestoreFailure<Schedule, Schedule>(saved);
    }

    final verification = await repository.findById(preview.scheduleId);
    if (verification case Failure<Schedule?>()) {
      return PersistenceFailure<Schedule>(
        'The Schedule was created, but backup read-back verification could not complete. '
        'Inspect the destination before retrying.',
        cause: verification,
      );
    }
    final readBack = (verification as Success<Schedule?>).value;
    if (readBack == null ||
        artifactCodec.scheduleCodec.encode(readBack) !=
            artifactCodec.scheduleCodec.encode(preview._artifact.schedule)) {
      return const PersistenceFailure(
        'The Schedule was created, but its read-back does not match the backup artifact. '
        'Inspect the destination before retrying.',
      );
    }
    return Success((saved as Success<Schedule>).value);
  }

}

Result<TTarget> _copyBackupRestoreFailure<TSource, TTarget>(
  Result<TSource> result,
) {
  final failure = result as Failure<TSource>;
  return switch (failure) {
    ValidationFailure<TSource>() => ValidationFailure(
      failure.message,
      fieldErrors: failure.fieldErrors,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
    NetworkFailure<TSource>() => NetworkFailure(
      failure.message,
      statusCode: failure.statusCode,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
    ImportFailure<TSource>() => ImportFailure(
      failure.message,
      rowNumber: failure.rowNumber,
      column: failure.column,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
    PersistenceFailure<TSource>() => PersistenceFailure(
      failure.message,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
  };
}

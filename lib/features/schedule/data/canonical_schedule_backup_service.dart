import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/schedule.dart';
import '../../../domain/repositories/conditional_schedule_writer.dart';
import '../../../domain/repositories/schedule_repository.dart';
import '../../../domain/repositories/schedule_revision_source.dart';
import 'schedule_json_codec.dart';

/// A verified, versioned export of one persisted canonical Schedule.
///
/// This artifact contains a complete canonical Schedule aggregate, its source
/// revision and a SHA-256 digest of the canonical payload. It does not include
/// other application data, deleted Schedule tombstones, provider workbooks,
/// settings, transactions, Shift Pay data or organization membership state.
class CanonicalScheduleBackupArtifact {
  const CanonicalScheduleBackupArtifact({
    required this.schedule,
    required this.sourceRevision,
    required this.exportedAtUtc,
    required this.fingerprint,
  });

  final Schedule schedule;
  final String sourceRevision;
  final DateTime exportedAtUtc;
  final String fingerprint;
}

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
    required this._expectedDestinationRevision,
    required this._artifact,
    required this._repository,
  });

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

/// Encodes and verifies portable backup artifacts for one canonical Schedule.
class CanonicalScheduleBackupArtifactCodec {
  const CanonicalScheduleBackupArtifactCodec({
    this.scheduleCodec = const ScheduleJsonCodec(),
  });

  static const format = 'shift-tools.schedule-backup';
  static const version = 1;

  final ScheduleJsonCodec scheduleCodec;

  /// Encodes [schedule] without changing or mutating the source repository.
  ///
  /// [sourceRevision] must be the exact revision attached to the persisted
  /// snapshot that was read. The artifact digest is calculated over the
  /// canonical Schedule JSON, not over mutable metadata.
  String encode({
    required Schedule schedule,
    required String sourceRevision,
    required DateTime exportedAtUtc,
  }) {
    if (schedule.id.trim().isEmpty) {
      throw const FormatException('A backup Schedule ID is required.');
    }
    if (sourceRevision.trim().isEmpty) {
      throw const FormatException('A source Schedule revision is required.');
    }

    final canonicalPayload = scheduleCodec.encode(schedule);
    final fingerprint = sha256.convert(utf8.encode(canonicalPayload)).toString();

    return jsonEncode(<String, Object?>{
      'format': format,
      'version': version,
      'exported_at_utc': exportedAtUtc.toUtc().toIso8601String(),
      'source': <String, Object?>{
        'schedule_id': schedule.id,
        'revision': sourceRevision,
      },
      'schedule_fingerprint': fingerprint,
      'payload': jsonDecode(canonicalPayload),
    });
  }

  /// Decodes an artifact and verifies schema, identity and payload digest.
  ///
  /// Any mismatch fails closed; callers must not restore an unverified
  /// artifact or treat the metadata fingerprint as an authentication claim.
  CanonicalScheduleBackupArtifact decode(String source) {
    final root = _object(jsonDecode(source), r'$');
    final artifactFormat = _string(root, 'format', r'$.format');
    if (artifactFormat != format) {
      throw FormatException('Unsupported Schedule backup format "$artifactFormat".');
    }

    final artifactVersion = _integer(root, 'version', r'$.version');
    if (artifactVersion != version) {
      throw FormatException(
        'Unsupported Schedule backup version $artifactVersion; expected $version.',
      );
    }

    final exportedAtSource = _string(
      root,
      'exported_at_utc',
      r'$.exported_at_utc',
    );
    final exportedAtUtc = DateTime.tryParse(exportedAtSource);
    if (exportedAtUtc == null || !exportedAtUtc.isUtc) {
      throw const FormatException(
        r'$.exported_at_utc must be an ISO-8601 UTC timestamp.',
      );
    }

    final sourceMetadata = _object(root['source'], r'$.source');
    final scheduleId = _string(
      sourceMetadata,
      'schedule_id',
      r'$.source.schedule_id',
    );
    final sourceRevision = _string(
      sourceMetadata,
      'revision',
      r'$.source.revision',
    );
    if (scheduleId.trim().isEmpty || sourceRevision.trim().isEmpty) {
      throw const FormatException(
        'The Schedule backup source identity and revision are required.',
      );
    }

    final expectedFingerprint = _string(
      root,
      'schedule_fingerprint',
      r'$.schedule_fingerprint',
    );
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedFingerprint)) {
      throw const FormatException(
        r'$.schedule_fingerprint must be a lowercase SHA-256 digest.',
      );
    }

    final payload = _object(root['payload'], r'$.payload');
    final canonicalPayload = jsonEncode(payload);
    final schedule = scheduleCodec.decode(canonicalPayload);
    if (schedule.id != scheduleId) {
      throw const FormatException(
        'The backup Schedule ID does not match its source metadata.',
      );
    }

    final actualFingerprint =
        sha256.convert(utf8.encode(canonicalPayload)).toString();
    if (actualFingerprint != expectedFingerprint) {
      throw const FormatException(
        'The Schedule backup fingerprint does not match its payload.',
      );
    }

    return CanonicalScheduleBackupArtifact(
      schedule: schedule,
      sourceRevision: sourceRevision,
      exportedAtUtc: exportedAtUtc,
      fingerprint: actualFingerprint,
    );
  }

  Map<String, Object?> _object(Object? value, String path) {
    if (value is! Map) {
      throw FormatException('$path must be a JSON object.');
    }
    try {
      return Map<String, Object?>.from(value);
    } on Object {
      throw FormatException('$path must use string keys.');
    }
  }

  String _string(Map<String, Object?> value, String key, String path) {
    final item = value[key];
    if (item is! String) {
      throw FormatException('$path must be a string.');
    }
    return item;
  }

  int _integer(Map<String, Object?> value, String key, String path) {
    final item = value[key];
    if (item is! num || item.toInt() != item) {
      throw FormatException('$path must be an integer.');
    }
    return item.toInt();
  }
}

/// Creates and restores one canonical Schedule backup artifact.
///
/// Restore is create-only: a live destination is never overwritten, and a
/// tombstoned identity cannot be recreated through this workflow. A
/// revision-aware repository must supply the exact absent token captured by
/// the read immediately preceding the conditional create.
class CanonicalScheduleBackupService {
  const CanonicalScheduleBackupService({
    required this.repository,
    this.artifactCodec = const CanonicalScheduleBackupArtifactCodec(),
  });

  final ScheduleRepository repository;
  final CanonicalScheduleBackupArtifactCodec artifactCodec;

  /// Exports the currently persisted Schedule, not an unsaved editor snapshot.
  Future<Result<String>> exportPersistedSchedule(
    String scheduleId, {
    DateTime? exportedAtUtc,
  }) async {
    if (repository is! ScheduleRevisionSource) {
      return const PersistenceFailure(
        'The configured Schedule repository does not expose exact revisions.',
      );
    }

    final loaded = await repository.findById(scheduleId);
    if (loaded case Failure<Schedule?>()) {
      return _copyFailure<Schedule?, String>(loaded);
    }
    final schedule = (loaded as Success<Schedule?>).value;
    if (schedule == null) {
      return ValidationFailure<String>(
        'Schedule "$scheduleId" is absent or deleted; no backup was exported.',
      );
    }

    final sourceRevision =
        (repository as ScheduleRevisionSource).revisionForSnapshot(schedule);
    if (sourceRevision == null || sourceRevision.trim().isEmpty) {
      return const PersistenceFailure(
        'The persisted Schedule snapshot has no caller-owned source revision.',
      );
    }

    try {
      return Success(
        artifactCodec.encode(
          schedule: schedule,
          sourceRevision: sourceRevision,
          exportedAtUtc: exportedAtUtc ?? DateTime.now().toUtc(),
        ),
      );
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'Could not encode the canonical Schedule backup.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'Could not create the canonical Schedule backup.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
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
      return _copyFailure<Schedule?, CanonicalScheduleBackupRestorePreview>(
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
        _expectedDestinationRevision: expectedDestinationRevision,
        _artifact: artifact,
        _repository: repository,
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
      return _copyFailure<Schedule?, Schedule>(loaded);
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
      return _copyFailure<Schedule, Schedule>(saved);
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

  /// Restores an artifact only when its Schedule identity is still absent.
  ///
  /// The method never calls an unconditional save and never deletes or changes
  /// the artifact source. Reusing a tombstoned identity is rejected because a
  /// deleted Schedule intentionally has no absent-state revision.
  Future<Result<Schedule>> restoreOnlyIfAbsent(String source) async {
    if (repository is! ScheduleRevisionSource ||
        repository is! ConditionalScheduleWriter) {
      return const PersistenceFailure(
        'The configured Schedule repository does not support revision-aware restore.',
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

    final scheduleId = artifact.schedule.id;
    final loaded = await repository.findById(scheduleId);
    if (loaded case Failure<Schedule?>()) {
      return _copyFailure<Schedule?, Schedule>(loaded);
    }
    if ((loaded as Success<Schedule?>).value != null) {
      return ValidationFailure<Schedule>(
        'Schedule "$scheduleId" already exists. Restore did not overwrite it.',
      );
    }

    final revisionSource = repository as ScheduleRevisionSource;
    final expectedRevision =
        revisionSource.revisionForAbsentSchedule(scheduleId);
    if (expectedRevision == null || expectedRevision.trim().isEmpty) {
      return ValidationFailure<Schedule>(
        'Schedule "$scheduleId" is not confirmed absent or has a tombstone. '
        'Restore did not recreate it.',
      );
    }

    final saved = await (repository as ConditionalScheduleWriter).saveIfRevision(
      artifact.schedule,
      expectedRevision,
    );
    if (saved case Failure<Schedule>()) {
      return _copyFailure<Schedule, Schedule>(saved);
    }
    final restored = (saved as Success<Schedule>).value;

    final verification = await repository.findById(scheduleId);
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
            artifactCodec.scheduleCodec.encode(artifact.schedule)) {
      return const PersistenceFailure(
        'The Schedule was created, but its read-back does not match the backup artifact. '
        'Inspect the destination before retrying.',
      );
    }

    return Success(restored);
  }
}

Result<TTarget> _copyFailure<TSource, TTarget>(Result<TSource> result) {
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

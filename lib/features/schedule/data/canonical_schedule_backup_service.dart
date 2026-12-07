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

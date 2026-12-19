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

/// A portable snapshot of every canonical Schedule and deletion tombstone in
/// one enumerable local Schedule store.
///
/// The snapshot is consistent per Schedule revision, not a database-wide
/// transaction. Restore is create-only and resumable: each identity is
/// independently guarded by its exact destination revision and verified by
/// read-back. This format does not include employees/templates/config/pay,
/// credentials, provider source files or cloud storage.
class ScheduleWorkspaceBackupArtifact {
  const ScheduleWorkspaceBackupArtifact({
    required this.exportedAtUtc,
    required this.fingerprint,
    required this.entries,
  });

  final DateTime exportedAtUtc;
  final String fingerprint;
  final List<ScheduleWorkspaceBackupEntry> entries;
}

class ScheduleWorkspaceBackupEntry {
  const ScheduleWorkspaceBackupEntry({
    required this.id,
    required this.sourceRevision,
    required this.isDeleted,
    this.schedule,
    this.deletedFromRevision,
  });

  final String id;
  final String sourceRevision;
  final bool isDeleted;
  final Schedule? schedule;
  final String? deletedFromRevision;
}

/// Encodes and verifies versioned local workspace Schedule backups.
class ScheduleWorkspaceBackupCodec {
  const ScheduleWorkspaceBackupCodec({
    this.scheduleCodec = const ScheduleJsonCodec(),
  });

  static const format = 'shift-tools.schedule-workspace-backup';
  static const version = 1;

  final ScheduleJsonCodec scheduleCodec;

  String encode({
    required List<ScheduleCollectionEntry> entries,
    required DateTime exportedAtUtc,
  }) {
    final ids = <String>{};
    final ordered = entries.toList()..sort((a, b) => a.id.compareTo(b.id));
    final records = <Map<String, Object?>>[];
    for (final entry in ordered) {
      if (entry.id.trim().isEmpty ||
          entry.revision.trim().isEmpty ||
          !ids.add(entry.id)) {
        throw const FormatException(
          'Every workspace backup entry must have a unique ID and source revision.',
        );
      }
      if (entry.isDeleted) {
        final deletedFromRevision = entry.deletedFromRevision;
        if (entry.schedule != null ||
            deletedFromRevision == null ||
            deletedFromRevision.trim().isEmpty) {
          throw const FormatException(
            'A deleted Schedule entry must contain its source tombstone revision and no live payload.',
          );
        }
        records.add({
          'id': entry.id,
          'state': 'deleted',
          'source_revision': entry.revision,
          'deleted_from_revision': deletedFromRevision,
        });
      } else {
        final schedule = entry.schedule;
        if (schedule == null || schedule.id != entry.id) {
          throw const FormatException(
            'A live Schedule entry must contain the matching canonical Schedule payload.',
          );
        }
        records.add({
          'id': entry.id,
          'state': 'live',
          'source_revision': entry.revision,
          'schedule': jsonDecode(scheduleCodec.encode(schedule)),
        });
      }
    }

    final canonicalRecords = jsonEncode(records);
    final fingerprint =
        sha256.convert(utf8.encode(canonicalRecords)).toString();
    return jsonEncode({
      'format': format,
      'version': version,
      'exported_at_utc': exportedAtUtc.toUtc().toIso8601String(),
      'record_count': records.length,
      'records_sha256': fingerprint,
      'records': records,
    });
  }

  ScheduleWorkspaceBackupArtifact decode(String source) {
    final root = _object(jsonDecode(source), r'
      throw const FormatException('Unsupported workspace Schedule backup format.');
    }
    if (_integer(root, 'version', r'$.version') != version) {
      throw const FormatException('Unsupported workspace Schedule backup version.');
    }
    final exportedAtValue = _string(
      root,
      'exported_at_utc',
      r'$.exported_at_utc',
    );
    final exportedAtUtc = DateTime.tryParse(exportedAtValue);
    if (exportedAtUtc == null || !exportedAtUtc.isUtc) {
      throw const FormatException(
        r'$.exported_at_utc must be an ISO-8601 UTC timestamp.',
      );
    }
    final recordCount = _integer(root, 'record_count', r'$.record_count');
    final sourceRecords = root['records'];
    if (sourceRecords is! List || sourceRecords.length != recordCount) {
      throw const FormatException(
        r'$.records must be a list matching $.record_count.',
      );
    }

    final ids = <String>{};
    final entries = <ScheduleWorkspaceBackupEntry>[];
    final normalizedRecords = <Map<String, Object?>>[];
    for (var index = 0; index < sourceRecords.length; index++) {
      final path = r'$.records[' + index.toString() + ']';
      final record = _object(sourceRecords[index], path);
      final id = _string(record, 'id', '$path.id');
      final state = _string(record, 'state', '$path.state');
      final sourceRevision = _string(
        record,
        'source_revision',
        '$path.source_revision',
      );
      if (state == 'live') {
        _ensureKeys(
          record,
          {'id', 'state', 'source_revision', 'schedule'},
          path,
        );
      } else if (state == 'deleted') {
        _ensureKeys(
          record,
          {'id', 'state', 'source_revision', 'deleted_from_revision'},
          path,
        );
      }
      if (id.trim().isEmpty ||
          sourceRevision.trim().isEmpty ||
          !ids.add(id)) {
        throw FormatException('$path has a missing or duplicate identity/revision.');
      }
      if (state == 'live') {
        final schedule = scheduleCodec.decode(
          jsonEncode(_object(record['schedule'], '$path.schedule')),
        );
        if (schedule.id != id) {
          throw FormatException('$path Schedule ID does not match its record identity.');
        }
        final normalizedPayload = jsonDecode(scheduleCodec.encode(schedule));
        entries.add(
          ScheduleWorkspaceBackupEntry(
            id: id,
            sourceRevision: sourceRevision,
            isDeleted: false,
            schedule: schedule,
          ),
        );
        normalizedRecords.add({
          'id': id,
          'state': 'live',
          'source_revision': sourceRevision,
          'schedule': normalizedPayload,
        });
      } else if (state == 'deleted') {
        final deletedFromRevision = _string(
          record,
          'deleted_from_revision',
          '$path.deleted_from_revision',
        );
        if (deletedFromRevision.trim().isEmpty) {
          throw FormatException('$path has an empty deletion source revision.');
        }
        entries.add(
          ScheduleWorkspaceBackupEntry(
            id: id,
            sourceRevision: sourceRevision,
            isDeleted: true,
            deletedFromRevision: deletedFromRevision,
          ),
        );
        normalizedRecords.add({
          'id': id,
          'state': 'deleted',
          'source_revision': sourceRevision,
          'deleted_from_revision': deletedFromRevision,
        });
      } else {
        throw FormatException('$path contains an unsupported Schedule state.');
      }
    }

    final fingerprint =
        sha256.convert(utf8.encode(jsonEncode(normalizedRecords))).toString();
    final declaredFingerprint = _string(
      root,
      'records_sha256',
      r'$.records_sha256',
    );
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(declaredFingerprint) ||
        declaredFingerprint != fingerprint) {
      throw const FormatException(
        'The workspace Schedule backup fingerprint does not match its records.',
      );
    }

    return ScheduleWorkspaceBackupArtifact(
      exportedAtUtc: exportedAtUtc,
      fingerprint: fingerprint,
      entries: List.unmodifiable(entries),
    );
  }

  void _ensureKeys(
    Map<String, Object?> value,
    Set<String> expected,
    String path,
  ) {
    final unexpected = value.keys.where((key) => !expected.contains(key));
    final missing = expected.where((key) => !value.containsKey(key));
    if (unexpected.isNotEmpty || missing.isNotEmpty) {
      throw FormatException(
        '$path contains unsupported or missing fields.',
      );
    }
  }

  Map<String, Object?> _object(Object? value, String path) {
    if (value is! Map) throw FormatException('$path must be a JSON object.');
    try {
      return Map<String, Object?>.from(value);
    } on Object {
      throw FormatException('$path must use string keys.');
    }
  }

  String _string(Map<String, Object?> value, String key, String path) {
    final item = value[key];
    if (item is! String) throw FormatException('$path must be a string.');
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

enum ScheduleWorkspaceRestoreStatus {
  ready,
  readyTombstone,
  alreadyRestored,
  alreadyDeleted,
  destinationExists,
  destinationDeleted,
  revisionUnavailable,
}

enum ScheduleWorkspaceRestoreOutcome {
  restored,
  tombstoneRestored,
  alreadyRestored,
  alreadyDeleted,
  conflict,
  revisionChanged,
  revisionUnavailable,
  failed,
  readBackMismatch,
}

class ScheduleWorkspaceRestorePreviewItem {
  const ScheduleWorkspaceRestorePreviewItem._({
    required this.scheduleId,
    required this.isDeleted,
    required this.status,
    required this.destinationRevision,
    required this._expectedDestinationRevision,
    this.scheduleName,
  });

  final String scheduleId;
  final bool isDeleted;
  final String? scheduleName;
  final ScheduleWorkspaceRestoreStatus status;
  final String? destinationRevision;
  final String? _expectedDestinationRevision;
}

class ScheduleWorkspaceRestorePreview {
  const ScheduleWorkspaceRestorePreview._({
    required this.artifact,
    required this.items,
    required this._repository,
  });

  final ScheduleWorkspaceBackupArtifact artifact;
  final List<ScheduleWorkspaceRestorePreviewItem> items;
  final ScheduleRepository _repository;

  bool get canRestore => items.every(
    (item) =>
        item.status == ScheduleWorkspaceRestoreStatus.ready ||
        item.status == ScheduleWorkspaceRestoreStatus.readyTombstone ||
        item.status == ScheduleWorkspaceRestoreStatus.alreadyRestored ||
        item.status == ScheduleWorkspaceRestoreStatus.alreadyDeleted,
  );

  int get restorableCount => items
      .where(
        (item) =>
            item.status == ScheduleWorkspaceRestoreStatus.ready ||
            item.status == ScheduleWorkspaceRestoreStatus.readyTombstone,
      )
      .length;
}

class ScheduleWorkspaceRestoreItemResult {
  const ScheduleWorkspaceRestoreItemResult({
    required this.scheduleId,
    required this.outcome,
    this.message,
  });

  final String scheduleId;
  final ScheduleWorkspaceRestoreOutcome outcome;
  final String? message;
}

class ScheduleWorkspaceRestoreReport {
  const ScheduleWorkspaceRestoreReport({required this.items});

  final List<ScheduleWorkspaceRestoreItemResult> items;

  bool get isComplete => items.every(
    (item) =>
        item.outcome == ScheduleWorkspaceRestoreOutcome.restored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.tombstoneRestored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.alreadyRestored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
  );
}

/// Exports and restores all canonical Schedules in an enumerable local store.
///
/// Each Schedule is restored independently using its exact destination
/// revision. A workspace restore is deliberately resumable rather than
/// pretending SharedPreferences offers a multi-record transaction. Existing
/// destination records are never overwritten, and live records are never
/// deleted by restoring a backup.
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
    final loaded = await (repository as ScheduleCollectionReader).readAll();
    if (loaded is Failure<List<ScheduleCollectionEntry>>) {
      return PersistenceFailure(
        'Could not read every local Schedule and tombstone for backup.',
        cause: loaded,
      );
    }
    try {
      return Success(
        backupCodec.encode(
          entries:
              (loaded as Success<List<ScheduleCollectionEntry>>).value,
          exportedAtUtc: exportedAtUtc ?? DateTime.now().toUtc(),
        ),
      );
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'The local Schedule workspace could not be encoded safely.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'Could not create the local Schedule workspace backup.',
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
        repository is! ConditionalScheduleTombstoneWriter) {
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
        if (destination != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.destinationExists;
        } else if (absentRevision != null) {
          expected = absentRevision;
          status = ScheduleWorkspaceRestoreStatus.readyTombstone;
        } else if (currentRevision != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.alreadyDeleted;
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
          _expectedDestinationRevision: expected,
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
        repository is! ConditionalScheduleTombstoneWriter) {
      return const PersistenceFailure(
        'The configured Schedule repository no longer supports conditional workspace restore.',
      );
    }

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
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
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
        if (verification is Failure<Schedule?> ||
            (verification as Success<Schedule?>).value != null ||
            revisionSource.revisionForAbsentSchedule(entry.id) != null) {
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
                (verification as Success<Schedule?>).value!,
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
}
);
    _ensureKeys(
      root,
      {
        'format',
        'version',
        'exported_at_utc',
        'record_count',
        'records_sha256',
        'records',
      },
      r'
      throw const FormatException('Unsupported workspace Schedule backup format.');
    }
    if (_integer(root, 'version', r'$.version') != version) {
      throw const FormatException('Unsupported workspace Schedule backup version.');
    }
    final exportedAtValue = _string(
      root,
      'exported_at_utc',
      r'$.exported_at_utc',
    );
    final exportedAtUtc = DateTime.tryParse(exportedAtValue);
    if (exportedAtUtc == null || !exportedAtUtc.isUtc) {
      throw const FormatException(
        r'$.exported_at_utc must be an ISO-8601 UTC timestamp.',
      );
    }
    final recordCount = _integer(root, 'record_count', r'$.record_count');
    final sourceRecords = root['records'];
    if (sourceRecords is! List || sourceRecords.length != recordCount) {
      throw const FormatException(
        r'$.records must be a list matching $.record_count.',
      );
    }

    final ids = <String>{};
    final entries = <ScheduleWorkspaceBackupEntry>[];
    final normalizedRecords = <Map<String, Object?>>[];
    for (var index = 0; index < sourceRecords.length; index++) {
      final path = r'$.records[' + index.toString() + ']';
      final record = _object(sourceRecords[index], path);
      final id = _string(record, 'id', '$path.id');
      final state = _string(record, 'state', '$path.state');
      final sourceRevision = _string(
        record,
        'source_revision',
        '$path.source_revision',
      );
      if (id.trim().isEmpty ||
          sourceRevision.trim().isEmpty ||
          !ids.add(id)) {
        throw FormatException('$path has a missing or duplicate identity/revision.');
      }
      if (state == 'live') {
        final schedule = scheduleCodec.decode(
          jsonEncode(_object(record['schedule'], '$path.schedule')),
        );
        if (schedule.id != id) {
          throw FormatException('$path Schedule ID does not match its record identity.');
        }
        final normalizedPayload = jsonDecode(scheduleCodec.encode(schedule));
        entries.add(
          ScheduleWorkspaceBackupEntry(
            id: id,
            sourceRevision: sourceRevision,
            isDeleted: false,
            schedule: schedule,
          ),
        );
        normalizedRecords.add({
          'id': id,
          'state': 'live',
          'source_revision': sourceRevision,
          'schedule': normalizedPayload,
        });
      } else if (state == 'deleted') {
        final deletedFromRevision = _string(
          record,
          'deleted_from_revision',
          '$path.deleted_from_revision',
        );
        if (deletedFromRevision.trim().isEmpty) {
          throw FormatException('$path has an empty deletion source revision.');
        }
        entries.add(
          ScheduleWorkspaceBackupEntry(
            id: id,
            sourceRevision: sourceRevision,
            isDeleted: true,
            deletedFromRevision: deletedFromRevision,
          ),
        );
        normalizedRecords.add({
          'id': id,
          'state': 'deleted',
          'source_revision': sourceRevision,
          'deleted_from_revision': deletedFromRevision,
        });
      } else {
        throw FormatException('$path contains an unsupported Schedule state.');
      }
    }

    final fingerprint =
        sha256.convert(utf8.encode(jsonEncode(normalizedRecords))).toString();
    final declaredFingerprint = _string(
      root,
      'records_sha256',
      r'$.records_sha256',
    );
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(declaredFingerprint) ||
        declaredFingerprint != fingerprint) {
      throw const FormatException(
        'The workspace Schedule backup fingerprint does not match its records.',
      );
    }

    return ScheduleWorkspaceBackupArtifact(
      exportedAtUtc: exportedAtUtc,
      fingerprint: fingerprint,
      entries: List.unmodifiable(entries),
    );
  }

  Map<String, Object?> _object(Object? value, String path) {
    if (value is! Map) throw FormatException('$path must be a JSON object.');
    try {
      return Map<String, Object?>.from(value);
    } on Object {
      throw FormatException('$path must use string keys.');
    }
  }

  String _string(Map<String, Object?> value, String key, String path) {
    final item = value[key];
    if (item is! String) throw FormatException('$path must be a string.');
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

enum ScheduleWorkspaceRestoreStatus {
  ready,
  readyTombstone,
  alreadyRestored,
  alreadyDeleted,
  destinationExists,
  destinationDeleted,
  revisionUnavailable,
}

enum ScheduleWorkspaceRestoreOutcome {
  restored,
  tombstoneRestored,
  alreadyRestored,
  alreadyDeleted,
  conflict,
  revisionChanged,
  revisionUnavailable,
  failed,
  readBackMismatch,
}

class ScheduleWorkspaceRestorePreviewItem {
  const ScheduleWorkspaceRestorePreviewItem({
    required this.scheduleId,
    required this.isDeleted,
    required this.status,
    required this.destinationRevision,
    required this._expectedDestinationRevision,
    this.scheduleName,
  });

  final String scheduleId;
  final bool isDeleted;
  final String? scheduleName;
  final ScheduleWorkspaceRestoreStatus status;
  final String? destinationRevision;
  final String? _expectedDestinationRevision;
}

class ScheduleWorkspaceRestorePreview {
  const ScheduleWorkspaceRestorePreview._({
    required this.artifact,
    required this.items,
    required this._repository,
  });

  final ScheduleWorkspaceBackupArtifact artifact;
  final List<ScheduleWorkspaceRestorePreviewItem> items;
  final ScheduleRepository _repository;

  bool get canRestore => items.every(
    (item) =>
        item.status == ScheduleWorkspaceRestoreStatus.ready ||
        item.status == ScheduleWorkspaceRestoreStatus.readyTombstone ||
        item.status == ScheduleWorkspaceRestoreStatus.alreadyRestored ||
        item.status == ScheduleWorkspaceRestoreStatus.alreadyDeleted,
  );

  int get restorableCount => items
      .where(
        (item) =>
            item.status == ScheduleWorkspaceRestoreStatus.ready ||
            item.status == ScheduleWorkspaceRestoreStatus.readyTombstone,
      )
      .length;
}

class ScheduleWorkspaceRestoreItemResult {
  const ScheduleWorkspaceRestoreItemResult({
    required this.scheduleId,
    required this.outcome,
    this.message,
  });

  final String scheduleId;
  final ScheduleWorkspaceRestoreOutcome outcome;
  final String? message;
}

class ScheduleWorkspaceRestoreReport {
  const ScheduleWorkspaceRestoreReport({required this.items});

  final List<ScheduleWorkspaceRestoreItemResult> items;

  bool get isComplete => items.every(
    (item) =>
        item.outcome == ScheduleWorkspaceRestoreOutcome.restored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.tombstoneRestored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.alreadyRestored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
  );
}

/// Exports and restores all canonical Schedules in an enumerable local store.
///
/// Each Schedule is restored independently using its exact destination
/// revision. A workspace restore is deliberately resumable rather than
/// pretending SharedPreferences offers a multi-record transaction. Existing
/// destination records are never overwritten, and live records are never
/// deleted by restoring a backup.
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
    final loaded = await (repository as ScheduleCollectionReader).readAll();
    if (loaded is Failure<List<ScheduleCollectionEntry>>) {
      return PersistenceFailure(
        'Could not read every local Schedule and tombstone for backup.',
        cause: loaded,
      );
    }
    try {
      return Success(
        backupCodec.encode(
          entries:
              (loaded as Success<List<ScheduleCollectionEntry>>).value,
          exportedAtUtc: exportedAtUtc ?? DateTime.now().toUtc(),
        ),
      );
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'The local Schedule workspace could not be encoded safely.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'Could not create the local Schedule workspace backup.',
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
        repository is! ConditionalScheduleTombstoneWriter) {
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
        if (destination != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.destinationExists;
        } else if (absentRevision != null) {
          expected = absentRevision;
          status = ScheduleWorkspaceRestoreStatus.readyTombstone;
        } else if (currentRevision != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.alreadyDeleted;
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
        ScheduleWorkspaceRestorePreviewItem(
          scheduleId: entry.id,
          isDeleted: entry.isDeleted,
          scheduleName: entry.schedule?.name,
          status: status,
          destinationRevision: currentRevision,
          _expectedDestinationRevision: expected,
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
        repository is! ConditionalScheduleTombstoneWriter) {
      return const PersistenceFailure(
        'The configured Schedule repository no longer supports conditional workspace restore.',
      );
    }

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
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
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
        if (verification is Failure<Schedule?> ||
            (verification as Success<Schedule?>).value != null ||
            revisionSource.revisionForAbsentSchedule(entry.id) != null) {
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
                (verification as Success<Schedule?>).value!,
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
}
,
    );
    if (_string(root, 'format', r'$.format') != format) {
      throw const FormatException('Unsupported workspace Schedule backup format.');
    }
    if (_integer(root, 'version', r'$.version') != version) {
      throw const FormatException('Unsupported workspace Schedule backup version.');
    }
    final exportedAtValue = _string(
      root,
      'exported_at_utc',
      r'$.exported_at_utc',
    );
    final exportedAtUtc = DateTime.tryParse(exportedAtValue);
    if (exportedAtUtc == null || !exportedAtUtc.isUtc) {
      throw const FormatException(
        r'$.exported_at_utc must be an ISO-8601 UTC timestamp.',
      );
    }
    final recordCount = _integer(root, 'record_count', r'$.record_count');
    final sourceRecords = root['records'];
    if (sourceRecords is! List || sourceRecords.length != recordCount) {
      throw const FormatException(
        r'$.records must be a list matching $.record_count.',
      );
    }

    final ids = <String>{};
    final entries = <ScheduleWorkspaceBackupEntry>[];
    final normalizedRecords = <Map<String, Object?>>[];
    for (var index = 0; index < sourceRecords.length; index++) {
      final path = r'$.records[' + index.toString() + ']';
      final record = _object(sourceRecords[index], path);
      final id = _string(record, 'id', '$path.id');
      final state = _string(record, 'state', '$path.state');
      final sourceRevision = _string(
        record,
        'source_revision',
        '$path.source_revision',
      );
      if (id.trim().isEmpty ||
          sourceRevision.trim().isEmpty ||
          !ids.add(id)) {
        throw FormatException('$path has a missing or duplicate identity/revision.');
      }
      if (state == 'live') {
        final schedule = scheduleCodec.decode(
          jsonEncode(_object(record['schedule'], '$path.schedule')),
        );
        if (schedule.id != id) {
          throw FormatException('$path Schedule ID does not match its record identity.');
        }
        final normalizedPayload = jsonDecode(scheduleCodec.encode(schedule));
        entries.add(
          ScheduleWorkspaceBackupEntry(
            id: id,
            sourceRevision: sourceRevision,
            isDeleted: false,
            schedule: schedule,
          ),
        );
        normalizedRecords.add({
          'id': id,
          'state': 'live',
          'source_revision': sourceRevision,
          'schedule': normalizedPayload,
        });
      } else if (state == 'deleted') {
        final deletedFromRevision = _string(
          record,
          'deleted_from_revision',
          '$path.deleted_from_revision',
        );
        if (deletedFromRevision.trim().isEmpty) {
          throw FormatException('$path has an empty deletion source revision.');
        }
        entries.add(
          ScheduleWorkspaceBackupEntry(
            id: id,
            sourceRevision: sourceRevision,
            isDeleted: true,
            deletedFromRevision: deletedFromRevision,
          ),
        );
        normalizedRecords.add({
          'id': id,
          'state': 'deleted',
          'source_revision': sourceRevision,
          'deleted_from_revision': deletedFromRevision,
        });
      } else {
        throw FormatException('$path contains an unsupported Schedule state.');
      }
    }

    final fingerprint =
        sha256.convert(utf8.encode(jsonEncode(normalizedRecords))).toString();
    final declaredFingerprint = _string(
      root,
      'records_sha256',
      r'$.records_sha256',
    );
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(declaredFingerprint) ||
        declaredFingerprint != fingerprint) {
      throw const FormatException(
        'The workspace Schedule backup fingerprint does not match its records.',
      );
    }

    return ScheduleWorkspaceBackupArtifact(
      exportedAtUtc: exportedAtUtc,
      fingerprint: fingerprint,
      entries: List.unmodifiable(entries),
    );
  }

  Map<String, Object?> _object(Object? value, String path) {
    if (value is! Map) throw FormatException('$path must be a JSON object.');
    try {
      return Map<String, Object?>.from(value);
    } on Object {
      throw FormatException('$path must use string keys.');
    }
  }

  String _string(Map<String, Object?> value, String key, String path) {
    final item = value[key];
    if (item is! String) throw FormatException('$path must be a string.');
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

enum ScheduleWorkspaceRestoreStatus {
  ready,
  readyTombstone,
  alreadyRestored,
  alreadyDeleted,
  destinationExists,
  destinationDeleted,
  revisionUnavailable,
}

enum ScheduleWorkspaceRestoreOutcome {
  restored,
  tombstoneRestored,
  alreadyRestored,
  alreadyDeleted,
  conflict,
  revisionChanged,
  revisionUnavailable,
  failed,
  readBackMismatch,
}

class ScheduleWorkspaceRestorePreviewItem {
  const ScheduleWorkspaceRestorePreviewItem({
    required this.scheduleId,
    required this.isDeleted,
    required this.status,
    required this.destinationRevision,
    required this._expectedDestinationRevision,
    this.scheduleName,
  });

  final String scheduleId;
  final bool isDeleted;
  final String? scheduleName;
  final ScheduleWorkspaceRestoreStatus status;
  final String? destinationRevision;
  final String? _expectedDestinationRevision;
}

class ScheduleWorkspaceRestorePreview {
  const ScheduleWorkspaceRestorePreview._({
    required this.artifact,
    required this.items,
    required this._repository,
  });

  final ScheduleWorkspaceBackupArtifact artifact;
  final List<ScheduleWorkspaceRestorePreviewItem> items;
  final ScheduleRepository _repository;

  bool get canRestore => items.every(
    (item) =>
        item.status == ScheduleWorkspaceRestoreStatus.ready ||
        item.status == ScheduleWorkspaceRestoreStatus.readyTombstone ||
        item.status == ScheduleWorkspaceRestoreStatus.alreadyRestored ||
        item.status == ScheduleWorkspaceRestoreStatus.alreadyDeleted,
  );

  int get restorableCount => items
      .where(
        (item) =>
            item.status == ScheduleWorkspaceRestoreStatus.ready ||
            item.status == ScheduleWorkspaceRestoreStatus.readyTombstone,
      )
      .length;
}

class ScheduleWorkspaceRestoreItemResult {
  const ScheduleWorkspaceRestoreItemResult({
    required this.scheduleId,
    required this.outcome,
    this.message,
  });

  final String scheduleId;
  final ScheduleWorkspaceRestoreOutcome outcome;
  final String? message;
}

class ScheduleWorkspaceRestoreReport {
  const ScheduleWorkspaceRestoreReport({required this.items});

  final List<ScheduleWorkspaceRestoreItemResult> items;

  bool get isComplete => items.every(
    (item) =>
        item.outcome == ScheduleWorkspaceRestoreOutcome.restored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.tombstoneRestored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.alreadyRestored ||
        item.outcome == ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
  );
}

/// Exports and restores all canonical Schedules in an enumerable local store.
///
/// Each Schedule is restored independently using its exact destination
/// revision. A workspace restore is deliberately resumable rather than
/// pretending SharedPreferences offers a multi-record transaction. Existing
/// destination records are never overwritten, and live records are never
/// deleted by restoring a backup.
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
    final loaded = await (repository as ScheduleCollectionReader).readAll();
    if (loaded is Failure<List<ScheduleCollectionEntry>>) {
      return PersistenceFailure(
        'Could not read every local Schedule and tombstone for backup.',
        cause: loaded,
      );
    }
    try {
      return Success(
        backupCodec.encode(
          entries:
              (loaded as Success<List<ScheduleCollectionEntry>>).value,
          exportedAtUtc: exportedAtUtc ?? DateTime.now().toUtc(),
        ),
      );
    } on FormatException catch (error, stackTrace) {
      return ValidationFailure(
        'The local Schedule workspace could not be encoded safely.',
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'Could not create the local Schedule workspace backup.',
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
        repository is! ConditionalScheduleTombstoneWriter) {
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
        if (destination != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.destinationExists;
        } else if (absentRevision != null) {
          expected = absentRevision;
          status = ScheduleWorkspaceRestoreStatus.readyTombstone;
        } else if (currentRevision != null) {
          expected = null;
          status = ScheduleWorkspaceRestoreStatus.alreadyDeleted;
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
        ScheduleWorkspaceRestorePreviewItem(
          scheduleId: entry.id,
          isDeleted: entry.isDeleted,
          scheduleName: entry.schedule?.name,
          status: status,
          destinationRevision: currentRevision,
          _expectedDestinationRevision: expected,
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
        repository is! ConditionalScheduleTombstoneWriter) {
      return const PersistenceFailure(
        'The configured Schedule repository no longer supports conditional workspace restore.',
      );
    }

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
        outcomes.add(
          ScheduleWorkspaceRestoreItemResult(
            scheduleId: entry.id,
            outcome: ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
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
        if (verification is Failure<Schedule?> ||
            (verification as Success<Schedule?>).value != null ||
            revisionSource.revisionForAbsentSchedule(entry.id) != null) {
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
                (verification as Success<Schedule?>).value!,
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
}

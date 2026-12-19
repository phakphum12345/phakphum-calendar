import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../domain/entities/schedule.dart';
import '../../../domain/repositories/schedule_collection_reader.dart';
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
    final root = _object(jsonDecode(source), 'root');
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
      'root',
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

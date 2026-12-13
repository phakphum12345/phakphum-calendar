import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/shift.dart';
import 'roster_revision_service.dart';

/// Durable local cache for revision snapshots and resumable sync progress.
///
/// Records are scoped to the signed-in Google account and source file. A
/// revision is written before the checkpoint advances, so an interrupted sync
/// never marks an unpersisted revision as complete.
class TimelineArchiveService {
  const TimelineArchiveService();

  static const _indexPrefix = 'timeline_archive_index_v1_';
  static const _recordPrefix = 'timeline_archive_record_v1_';
  static const _checkpointPrefix = 'timeline_archive_checkpoint_v1_';

  String _scope(String accountId, String fileId) {
    final bytes = utf8.encode('${accountId.trim().toLowerCase()}|$fileId');
    return sha256.convert(bytes).toString();
  }

  String _recordKey(String scope, String revisionId) {
    final revisionHash = sha256.convert(utf8.encode(revisionId)).toString();
    return '$_recordPrefix${scope}_$revisionHash';
  }

  Future<void> putRevision({
    required String accountId,
    required String fileId,
    required RosterRevisionDocument document,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scope = _scope(accountId, fileId);
    final key = _recordKey(scope, document.revisionId);
    final record = <String, Object?>{
      'revisionId': document.revisionId,
      'modifiedAt': document.modifiedAt.toUtc().toIso8601String(),
      'snapshots': [
        for (final snapshot in document.snapshots)
          {
            'title': snapshot.title,
            'spreadsheetId': snapshot.spreadsheetId,
            'sheetId': snapshot.sheetId,
            'hidden': snapshot.hidden,
            'rows': [
              for (final row in snapshot.rows)
                [for (final value in row) _jsonSafe(value)],
            ],
            'backgroundColors': snapshot.backgroundColors,
          },
      ],
    };
    if (!await prefs.setString(key, jsonEncode(record))) {
      throw StateError(
        'Could not persist Timeline revision ${document.revisionId}.',
      );
    }

    final indexKey = '$_indexPrefix$scope';
    final ids = (prefs.getStringList(indexKey) ?? <String>[]).toSet()
      ..add(document.revisionId);
    if (!await prefs.setStringList(indexKey, ids.toList()..sort())) {
      throw StateError('Could not update Timeline archive index.');
    }
  }

  Future<List<RosterRevisionDocument>> readRevisions({
    required String accountId,
    required String fileId,
    void Function(String revisionId, Object error)? onRevisionSkipped,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scope = _scope(accountId, fileId);
    final ids = prefs.getStringList('$_indexPrefix$scope') ?? const <String>[];
    // SharedPreferences remains on the UI isolate. Native platforms batch
    // raw reads then decode the JSON/model graph in a worker isolate. On Web,
    // both storage reads and decoding are interleaved with browser event-loop
    // yields; building a giant raw-record list synchronously would still jank.
    final List<_TimelineArchiveReadResult> decoded;
    if (kIsWeb) {
      final results = <_TimelineArchiveReadResult>[];
      for (final id in ids) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        results.add(
          _decodeTimelineRevisionRecord(
            _RawTimelineRevision(
              revisionId: id,
              raw: prefs.getString(_recordKey(scope, id)),
            ),
          ),
        );
      }
      decoded = results;
    } else {
      final rawRecords = [
        for (final id in ids)
          _RawTimelineRevision(
            revisionId: id,
            raw: prefs.getString(_recordKey(scope, id)),
          ),
      ];
      decoded = await compute(
        _decodeTimelineRevisionRecords,
        rawRecords,
        debugLabel: 'timeline-archive-decode',
      );
    }
    final documents = <RosterRevisionDocument>[];
    for (final result in decoded) {
      final document = result.document;
      if (document != null) {
        documents.add(document);
        continue;
      }
      final message = result.errorMessage ?? 'Unknown archive decoding error.';
      final error = switch (result.errorType) {
        'FormatException' => FormatException(message),
        _ => StateError(message),
      };
      onRevisionSkipped?.call(result.revisionId, error);
    }
    documents.sort((a, b) => a.modifiedAt.compareTo(b.modifiedAt));
    return documents;
  }

  /// Reads the stable account scope and migrates legacy email-scoped revisions
  /// forward without deleting or modifying the legacy records.
  Future<List<RosterRevisionDocument>> readRevisionsWithLegacyAccountScope({
    required String accountId,
    required String fileId,
    String? legacyAccountId,
    void Function(Object error)? onMigrationError,
    void Function(String revisionId, Object error)? onRevisionSkipped,
  }) async {
    final current = await readRevisions(
      accountId: accountId,
      fileId: fileId,
      onRevisionSkipped: onRevisionSkipped,
    );
    final legacyId = legacyAccountId?.trim() ?? '';
    if (legacyId.isEmpty ||
        legacyId.toLowerCase() == accountId.trim().toLowerCase()) {
      return current;
    }

    final legacy = await readRevisions(
      accountId: legacyId,
      fileId: fileId,
      onRevisionSkipped: onRevisionSkipped,
    );
    final merged = <String, RosterRevisionDocument>{
      for (final revision in legacy) revision.revisionId: revision,
      for (final revision in current) revision.revisionId: revision,
    };
    final currentIds = current.map((revision) => revision.revisionId).toSet();
    for (final revision in legacy) {
      if (currentIds.contains(revision.revisionId)) continue;
      try {
        await putRevision(accountId: accountId, fileId: fileId, document: revision);
      } on Object catch (error) {
        onMigrationError?.call(error);
      }
    }
    final result = merged.values.toList()
      ..sort((left, right) => left.modifiedAt.compareTo(right.modifiedAt));
    return result;
  }

  Future<void> saveCheckpoint({
    required String accountId,
    required String fileId,
    required int nextIndex,
    required int total,
    required bool complete,
    String? lastError,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scope = _scope(accountId, fileId);
    final payload = jsonEncode({
      'nextIndex': nextIndex < 0 ? 0 : nextIndex,
      'total': total < 0 ? 0 : total,
      'complete': complete,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'lastError': ?lastError,
    });
    if (!await prefs.setString('$_checkpointPrefix$scope', payload)) {
      throw StateError('Could not persist Timeline sync checkpoint.');
    }
  }

  Future<Map<String, dynamic>?> readCheckpoint({
    required String accountId,
    required String fileId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_checkpointPrefix${_scope(accountId, fileId)}');
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
  }

  Object? _jsonSafe(Object? value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    return value.toString();
  }
}

class _RawTimelineRevision {
  const _RawTimelineRevision({required this.revisionId, required this.raw});

  final String revisionId;
  final String? raw;
}

class _TimelineArchiveReadResult {
  const _TimelineArchiveReadResult({
    required this.revisionId,
    this.document,
    this.errorType,
    this.errorMessage,
  });

  final String revisionId;
  final RosterRevisionDocument? document;
  final String? errorType;
  final String? errorMessage;
}

List<_TimelineArchiveReadResult> _decodeTimelineRevisionRecords(
  List<_RawTimelineRevision> records,
) {
  return [
    for (final record in records)
      if (record.raw == null)
        _TimelineArchiveReadResult(
          revisionId: record.revisionId,
          errorType: 'StateError',
          errorMessage:
              'Timeline revision record is missing from the local archive.',
        )
      else
        _decodeTimelineRevisionRecord(record),
  ];
}

_TimelineArchiveReadResult _decodeTimelineRevisionRecord(
  _RawTimelineRevision record,
) {
  if (record.raw == null) {
    return _TimelineArchiveReadResult(
      revisionId: record.revisionId,
      errorType: 'StateError',
      errorMessage:
          'Timeline revision record is missing from the local archive.',
    );
  }
  try {
    final map = jsonDecode(record.raw!) as Map<String, dynamic>;
    final snapshots = (map['snapshots'] as List<dynamic>? ?? const [])
        .map((item) {
      final value = item as Map<String, dynamic>;
      return SheetSnapshot(
        title: value['title'] as String? ?? '',
        spreadsheetId: value['spreadsheetId'] as String?,
        sheetId: value['sheetId'] as int?,
        hidden: value['hidden'] as bool? ?? false,
        rows: (value['rows'] as List<dynamic>? ?? const [])
            .map((row) => List<Object?>.from(row as List<dynamic>))
            .toList(),
        backgroundColors:
            (value['backgroundColors'] as List<dynamic>? ?? const [])
                .map(
                  (row) => (row as List<dynamic>)
                      .map((cell) => cell as int?)
                      .toList(),
                )
                .toList(),
      );
    }).toList();
    return _TimelineArchiveReadResult(
      revisionId: record.revisionId,
      document: RosterRevisionDocument(
        revisionId: map['revisionId'] as String,
        modifiedAt: DateTime.parse(map['modifiedAt'] as String),
        snapshots: snapshots,
      ),
    );
  } on Object catch (error) {
    return _TimelineArchiveReadResult(
      revisionId: record.revisionId,
      errorType: error.runtimeType.toString(),
      errorMessage: error.toString(),
    );
  }
}

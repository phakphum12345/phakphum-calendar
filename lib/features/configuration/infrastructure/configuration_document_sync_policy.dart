import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Result of comparing a local configuration snapshot with its remote document.
enum ConfigurationReconciliationAction {
  useEmpty,
  adoptRemote,
  refreshRemote,
  keepLocalPending,
  stageFirstMigration,
  conflict,
}

/// A deterministic, side-effect-free reconciliation result.
///
/// This policy deliberately never uploads, overwrites, or deletes data. The
/// caller must persist the decision and obtain explicit approval before a
/// first migration or conflict resolution.
class ConfigurationReconciliation {
  const ConfigurationReconciliation({
    required this.action,
    required this.localDigest,
    required this.remoteDigest,
    required this.remoteVersion,
    this.reason,
  });

  final ConfigurationReconciliationAction action;
  final String? localDigest;
  final String? remoteDigest;
  final int remoteVersion;
  final String? reason;
}

/// Pure policy for the first-read and cache-refresh part of CFG-04.
///
/// Payload digests are computed from recursively key-sorted JSON so map
/// insertion order does not create false conflicts. List order is preserved.
class ConfigurationDocumentSyncPolicy {
  const ConfigurationDocumentSyncPolicy();

  String digest(Map<String, Object?> payload) =>
      sha256.convert(utf8.encode(_canonicalJson(payload))).toString();

  ConfigurationReconciliation reconcile({
    required Map<String, Object?>? localPayload,
    required Map<String, Object?>? remotePayload,
    required int remoteVersion,
    required int lastConfirmedRemoteVersion,
    required String? lastConfirmedRemoteDigest,
    required bool hasPendingLocalChanges,
  }) {
    if (remoteVersion < 0 || lastConfirmedRemoteVersion < 0) {
      throw ArgumentError('Configuration versions cannot be negative.');
    }

    final localDigest = localPayload == null ? null : digest(localPayload);
    final remoteDigest = remotePayload == null ? null : digest(remotePayload);
    final remoteExists = remoteVersion > 0 && remotePayload != null;
    final localExists = localPayload != null;

    if (!localExists && !remoteExists) {
      return ConfigurationReconciliation(
        action: ConfigurationReconciliationAction.useEmpty,
        localDigest: null,
        remoteDigest: null,
        remoteVersion: remoteVersion,
      );
    }

    if (!remoteExists && localExists) {
      return ConfigurationReconciliation(
        action: ConfigurationReconciliationAction.stageFirstMigration,
        localDigest: localDigest,
        remoteDigest: null,
        remoteVersion: remoteVersion,
        reason: 'Local data exists but the server has no document. '
            'Preserve it and wait for explicit migration approval.',
      );
    }

    if (remoteExists && !localExists) {
      return ConfigurationReconciliation(
        action: ConfigurationReconciliationAction.adoptRemote,
        localDigest: null,
        remoteDigest: remoteDigest,
        remoteVersion: remoteVersion,
      );
    }

    if (hasPendingLocalChanges) {
      final remoteUnchanged = remoteVersion == lastConfirmedRemoteVersion &&
          remoteDigest == lastConfirmedRemoteDigest;
      return ConfigurationReconciliation(
        action: remoteUnchanged
            ? ConfigurationReconciliationAction.keepLocalPending
            : ConfigurationReconciliationAction.conflict,
        localDigest: localDigest,
        remoteDigest: remoteDigest,
        remoteVersion: remoteVersion,
        reason: remoteUnchanged
            ? 'Local edits are pending; retain them until explicitly saved.'
            : 'Both local pending edits and remote changes exist.',
      );
    }

    if (localDigest == remoteDigest) {
      return ConfigurationReconciliation(
        action: ConfigurationReconciliationAction.refreshRemote,
        localDigest: localDigest,
        remoteDigest: remoteDigest,
        remoteVersion: remoteVersion,
      );
    }

    final localMatchesLastRemote =
        lastConfirmedRemoteDigest != null &&
        localDigest == lastConfirmedRemoteDigest;
    final remoteMatchesLastRemote =
        lastConfirmedRemoteDigest != null &&
        remoteDigest == lastConfirmedRemoteDigest;

    if (localMatchesLastRemote) {
      return ConfigurationReconciliation(
        action: ConfigurationReconciliationAction.refreshRemote,
        localDigest: localDigest,
        remoteDigest: remoteDigest,
        remoteVersion: remoteVersion,
        reason: 'The local cache matches the previously confirmed remote '
            'snapshot; the server has a newer version.',
      );
    }

    if (remoteMatchesLastRemote) {
      return ConfigurationReconciliation(
        action: ConfigurationReconciliationAction.keepLocalPending,
        localDigest: localDigest,
        remoteDigest: remoteDigest,
        remoteVersion: remoteVersion,
        reason: 'Local data changed since the last confirmed server snapshot.',
      );
    }

    return ConfigurationReconciliation(
      action: ConfigurationReconciliationAction.conflict,
      localDigest: localDigest,
      remoteDigest: remoteDigest,
      remoteVersion: remoteVersion,
      reason: 'Local and remote snapshots both differ from the last confirmed '
          'snapshot. Neither side may be overwritten automatically.',
    );
  }

  /// Returns the exact first-migration write arguments after user approval.
  ///
  /// Requiring explicit approval here makes accidental migration from a
  /// startup read path impossible. The server's expected version is always 0.
  Map<String, Object?> explicitFirstMigration({
    required Map<String, Object?> localPayload,
    required int remoteVersion,
    required bool explicitlyApproved,
  }) {
    if (!explicitlyApproved) {
      throw StateError('Explicit user approval is required for migration.');
    }
    if (remoteVersion != 0) {
      throw StateError(
        'First migration is only valid when the remote version is 0.',
      );
    }
    if (localPayload.isEmpty) {
      throw StateError('An empty local payload cannot be migrated.');
    }
    // Deep copy through JSON to prevent caller mutation after approval.
    return Map<String, Object?>.from(
      jsonDecode(jsonEncode(localPayload)) as Map,
    );
  }
}

String _canonicalJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return '{${keys.map((key) =>
        '${jsonEncode(key)}:${_canonicalJson(value[key])}').join(',')}}';
  }
  if (value is List) {
    return '[${value.map(_canonicalJson).join(',')}]';
  }
  return jsonEncode(value);
}

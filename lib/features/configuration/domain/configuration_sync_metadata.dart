import 'dart:convert';

/// Durable state of one scoped configuration document's local synchronization.
enum ConfigurationSyncState {
  notStarted,
  pendingUpload,
  synchronized,
  conflict,
  ambiguousWrite,
}

/// Metadata is deliberately stored separately from the user-authored payload.
class ConfigurationSyncMetadata {
  const ConfigurationSyncMetadata({
    required this.ownerNamespace,
    required this.scopeType,
    required this.scopeId,
    required this.configKey,
    required this.payloadFormatVersion,
    required this.remoteVersion,
    required this.state,
    required this.updatedAt,
    this.confirmedPayloadDigest,
    this.pendingPayloadDigest,
    this.lastRequestId,
    this.lastErrorCode,
  });

  final String ownerNamespace;
  final String scopeType;
  final String scopeId;
  final String configKey;
  final int payloadFormatVersion;
  final int remoteVersion;
  final ConfigurationSyncState state;
  final String? confirmedPayloadDigest;
  final String? pendingPayloadDigest;
  final String? lastRequestId;
  final String? lastErrorCode;
  final DateTime updatedAt;

  bool get hasPendingChanges =>
      state == ConfigurationSyncState.pendingUpload ||
      state == ConfigurationSyncState.conflict ||
      state == ConfigurationSyncState.ambiguousWrite;

  Map<String, Object?> toJson() => {
    'formatVersion': 1,
    'ownerNamespace': ownerNamespace,
    'scopeType': scopeType,
    'scopeId': scopeId,
    'configKey': configKey,
    'payloadFormatVersion': payloadFormatVersion,
    'remoteVersion': remoteVersion,
    'state': state.name,
    'confirmedPayloadDigest': confirmedPayloadDigest,
    'pendingPayloadDigest': pendingPayloadDigest,
    'lastRequestId': lastRequestId,
    'lastErrorCode': lastErrorCode,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory ConfigurationSyncMetadata.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Configuration sync metadata must be an object.');
    }
    final map = value.map((key, item) => MapEntry(key.toString(), item));
    final stateName = map['state'];
    final state = ConfigurationSyncState.values
        .where((item) => item.name == stateName)
        .firstOrNull;
    final timestamp = map['updatedAt'];
    if (map['formatVersion'] != 1 ||
        state == null ||
        timestamp is! String ||
        map['ownerNamespace'] is! String ||
        map['scopeType'] is! String ||
        map['scopeId'] is! String ||
        map['configKey'] is! String ||
        map['payloadFormatVersion'] is! int ||
        map['remoteVersion'] is! int ||
        (map['confirmedPayloadDigest'] != null &&
            map['confirmedPayloadDigest'] is! String) ||
        (map['pendingPayloadDigest'] != null &&
            map['pendingPayloadDigest'] is! String) ||
        (map['lastRequestId'] != null && map['lastRequestId'] is! String) ||
        (map['lastErrorCode'] != null && map['lastErrorCode'] is! String)) {
      throw const FormatException('Invalid configuration sync metadata.');
    }
    final updatedAt = DateTime.tryParse(timestamp);
    if (updatedAt == null ||
        (map['ownerNamespace'] as String).trim().isEmpty ||
        (map['scopeId'] as String).trim().isEmpty ||
        (map['configKey'] as String).trim().isEmpty ||
        (map['payloadFormatVersion'] as int) < 1 ||
        (map['remoteVersion'] as int) < 0) {
      throw const FormatException('Invalid configuration sync metadata values.');
    }
    return ConfigurationSyncMetadata(
      ownerNamespace: map['ownerNamespace'] as String,
      scopeType: map['scopeType'] as String,
      scopeId: map['scopeId'] as String,
      configKey: map['configKey'] as String,
      payloadFormatVersion: map['payloadFormatVersion'] as int,
      remoteVersion: map['remoteVersion'] as int,
      state: state,
      confirmedPayloadDigest: map['confirmedPayloadDigest'] as String?,
      pendingPayloadDigest: map['pendingPayloadDigest'] as String?,
      lastRequestId: map['lastRequestId'] as String?,
      lastErrorCode: map['lastErrorCode'] as String?,
      updatedAt: updatedAt.toUtc(),
    );
  }

  String encode() => jsonEncode(toJson());

  factory ConfigurationSyncMetadata.decode(String source) =>
      ConfigurationSyncMetadata.fromJson(jsonDecode(source));
}

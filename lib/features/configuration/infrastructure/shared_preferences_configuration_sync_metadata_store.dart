import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/configuration_sync_metadata.dart';

/// Persistence boundary for local synchronization metadata.
abstract interface class ConfigurationSyncMetadataStore {
  Future<ConfigurationSyncMetadata?> read({
    required String ownerNamespace,
    required String scopeType,
    required String scopeId,
    required String configKey,
  });

  Future<void> write(ConfigurationSyncMetadata metadata);
}

/// Stores each scoped document's metadata as one preference value.
///
/// The key is a digest of the full identity. Raw user and organization IDs,
/// authentication tokens and configuration payloads are never used as keys.
class SharedPreferencesConfigurationSyncMetadataStore
    implements ConfigurationSyncMetadataStore {
  SharedPreferencesConfigurationSyncMetadataStore({
    SharedPreferences? preferences,
  }) : _providedPreferences = preferences;

  static const keyPrefix = 'shift_tools.configuration_sync_metadata.v1.';
  final SharedPreferences? _providedPreferences;
  Future<SharedPreferences>? _preferencesFuture;

  Future<SharedPreferences> get _preferences async =>
      _providedPreferences ?? (_preferencesFuture ??= SharedPreferences.getInstance());

  String _key({
    required String ownerNamespace,
    required String scopeType,
    required String scopeId,
    required String configKey,
  }) {
    final owner = ownerNamespace.trim();
    final type = scopeType.trim();
    final scope = scopeId.trim();
    final key = configKey.trim();
    if (owner.isEmpty || type.isEmpty || scope.isEmpty || key.isEmpty) {
      throw ArgumentError('Configuration metadata requires complete scope identity.');
    }
    final identity = [owner, type, scope, key].join('\u0000');
    return '$keyPrefix${sha256.convert(utf8.encode(identity))}';
  }

  @override
  Future<ConfigurationSyncMetadata?> read({
    required String ownerNamespace,
    required String scopeType,
    required String scopeId,
    required String configKey,
  }) async {
    final preferences = await _preferences;
    final source = preferences.getString(_key(
      ownerNamespace: ownerNamespace,
      scopeType: scopeType,
      scopeId: scopeId,
      configKey: configKey,
    ));
    if (source == null) return null;
    final metadata = ConfigurationSyncMetadata.decode(source);
    if (metadata.ownerNamespace != ownerNamespace.trim() ||
        metadata.scopeType != scopeType.trim() ||
        metadata.scopeId != scopeId.trim() ||
        metadata.configKey != configKey.trim()) {
      throw const FormatException('Configuration metadata scope mismatch.');
    }
    return metadata;
  }

  @override
  Future<void> write(ConfigurationSyncMetadata metadata) async {
    final key = _key(
      ownerNamespace: metadata.ownerNamespace,
      scopeType: metadata.scopeType,
      scopeId: metadata.scopeId,
      configKey: metadata.configKey,
    );
    final preferences = await _preferences;
    final encoded = metadata.encode();
    await preferences.setString(key, encoded);
    final readBack = preferences.getString(key);
    if (readBack != encoded) {
      throw StateError('Configuration sync metadata read-back failed.');
    }
    final verified = ConfigurationSyncMetadata.decode(readBack!);
    if (verified.ownerNamespace != metadata.ownerNamespace ||
        verified.scopeType != metadata.scopeType ||
        verified.scopeId != metadata.scopeId ||
        verified.configKey != metadata.configKey ||
        verified.remoteVersion != metadata.remoteVersion ||
        verified.state != metadata.state) {
      throw StateError('Configuration sync metadata verification failed.');
    }
  }
}

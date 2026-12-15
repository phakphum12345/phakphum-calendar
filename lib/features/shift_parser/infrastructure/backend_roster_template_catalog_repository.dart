import 'dart:async';
import 'dart:convert';

import '../../configuration/domain/configuration_sync_metadata.dart';
import '../../configuration/infrastructure/configuration_document_api_client.dart';
import '../../configuration/infrastructure/configuration_document_sync_policy.dart';
import '../../configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import '../domain/roster_template_catalog.dart';
import '../domain/roster_template_catalog_repository.dart';
import 'shared_preferences_roster_template_catalog_repository.dart';

/// Remote-backed personal or organization roster catalog with an isolated offline cache.
///
/// The existing local catalog is preserved on a missing remote document. Its
/// first upload is exposed only through [migrateLocalData] with explicit
/// approval; ordinary reads and catalog edits never silently migrate it.
class BackendRosterTemplateCatalogRepository
    implements RosterTemplateCatalogRepository {
  BackendRosterTemplateCatalogRepository({
    required this.api,
    required this.ownerNamespace,
    required this.ownerNamespaceProvider,
    required this.localRepository,
    this.scopeType = 'personal',
    String? scopeId,
    ConfigurationSyncMetadataStore? metadataStore,
    this.codec = const RosterTemplateCatalogCodec(),
    this.policy = const ConfigurationDocumentSyncPolicy(),
    DateTime Function()? clock,
  }) : scopeId = (scopeId ?? ownerNamespace).trim(),
       _metadataStore = metadataStore ??
           SharedPreferencesConfigurationSyncMetadataStore(),
       clock = clock ?? DateTime.now {
    if (scopeType != 'personal' && scopeType != 'organization') {
      throw ArgumentError.value(scopeType, 'scopeType');
    }
    if (this.scopeId.isEmpty) {
      throw ArgumentError.value(this.scopeId, 'scopeId');
    }
  }

  static const configKey = 'roster.template-catalog.v1';
  static final Map<String, Future<void>> _mutationTails = {};

  final ConfigurationDocumentApiClient api;
  final String ownerNamespace;
  final String? Function() ownerNamespaceProvider;
  final RosterTemplateCatalogRepository localRepository;
  final String scopeType;
  final String scopeId;
  final ConfigurationSyncMetadataStore _metadataStore;
  final RosterTemplateCatalogCodec codec;
  final ConfigurationDocumentSyncPolicy policy;
  final DateTime Function() clock;

  String? get _currentOwner {
    final value = ownerNamespaceProvider()?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  @override
  Future<RosterTemplateCatalog> load() async {
    _ensureOwner();
    final local = await localRepository.load();
    _ensureOwner();
    if (!api.isConfigured) return local;

    final ConfigurationDocument remote;
    try {
      remote = await _getRemote();
      _ensureOwner();
      _validateRemote(remote);
    } on ConfigurationApiException catch (error) {
      // A revoked organization membership is an authorization decision, not
      // an offline condition. Never expose an organization cache after 403.
      if (error.statusCode == 401 ||
          (scopeType == 'organization' && error.statusCode == 403)) {
        rethrow;
      }
      if (local.templates.isNotEmpty) {
        await _recordPending(local, error);
        return local;
      }
      rethrow;
    }

    final metadata = await _readMetadata();
    if (metadata?.state == ConfigurationSyncState.ambiguousWrite ||
        metadata?.state == ConfigurationSyncState.conflict) {
      // Keep the exact pending/conflict state until the user explicitly
      // compares snapshots or runs the GET-only ambiguous-write recovery.
      return local;
    }
    final remotePayload = remote.payload;
    final remoteCatalog = remotePayload == null
        ? RosterTemplateCatalog(const [])
        : codec.decode(jsonEncode(remotePayload));
    final localPayload = local.templates.isEmpty ? null : _payload(local);
    final decision = policy.reconcile(
      localPayload: localPayload,
      remotePayload: remotePayload,
      remoteVersion: remote.version,
      lastConfirmedRemoteVersion: metadata?.remoteVersion ?? 0,
      lastConfirmedRemoteDigest: metadata?.confirmedPayloadDigest,
      hasPendingLocalChanges:
          metadata?.state == ConfigurationSyncState.pendingUpload ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite ||
          metadata?.state == ConfigurationSyncState.conflict,
    );

    switch (decision.action) {
      case ConfigurationReconciliationAction.useEmpty:
        await _writeMetadata(
          remote.version,
          null,
          ConfigurationSyncState.synchronized,
        );
        return local;
      case ConfigurationReconciliationAction.stageFirstMigration:
        // The local digest is pending data, not a server-confirmed digest.
        // Keeping confirmedPayloadDigest null prevents ordinary saves from
        // misclassifying the version-zero remote document as a conflict.
        await _writeMetadata(
          remote.version,
          null,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: decision.localDigest,
          errorCode: 'migration_approval_required',
        );
        return local;
      case ConfigurationReconciliationAction.adoptRemote:
        await localRepository.save(remoteCatalog);
        _ensureOwner();
        await _writeMetadata(
          remote.version,
          decision.remoteDigest,
          ConfigurationSyncState.synchronized,
        );
        return remoteCatalog;
      case ConfigurationReconciliationAction.refreshRemote:
        if (decision.remoteDigest != decision.localDigest) {
          await localRepository.save(remoteCatalog);
          _ensureOwner();
        }
        await _writeMetadata(
          remote.version,
          decision.remoteDigest,
          ConfigurationSyncState.synchronized,
        );
        return remoteCatalog;
      case ConfigurationReconciliationAction.keepLocalPending:
        await _writeMetadata(
          metadata?.remoteVersion ?? remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: decision.localDigest,
          errorCode: metadata?.lastErrorCode,
        );
        return local;
      case ConfigurationReconciliationAction.conflict:
        await _writeMetadata(
          remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: decision.localDigest,
          errorCode: 'configuration_conflict',
        );
        // Keep the local snapshot visible so the reviewer can compare both
        // sides and choose an explicit resolution in the review UI.
        return local;
    }
  }

  @override
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog catalog) async {
    _ensureOwner();
    return _withLock(() async {
      _ensureOwner();
      final savedLocal = await localRepository.save(catalog);
      _ensureOwner();
      if (!api.isConfigured) return savedLocal;

      final metadata = await _readMetadata();
      if (metadata?.state == ConfigurationSyncState.conflict ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite) {
        throw StateError(
          'Roster catalog synchronization requires conflict or ambiguous-write resolution.',
        );
      }
      if (metadata?.state == ConfigurationSyncState.pendingUpload &&
          metadata?.remoteVersion == 0 &&
          metadata?.confirmedPayloadDigest == null &&
          metadata?.lastErrorCode != null) {
        // Preserve local edits while an existing catalog awaits explicit migration.
        // Keep the durable pending digest aligned with the exact local snapshot.
        final payload = _payload(savedLocal);
        await _writeMetadata(
          metadata?.remoteVersion ?? 0,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: policy.digest(payload),
          errorCode: metadata?.lastErrorCode,
        );
        return savedLocal;
      }

      try {
        final remote = await _getRemote();
        _ensureOwner();
        _validateRemote(remote);
        final remoteDigest = remote.payload == null
            ? null
            : policy.digest(remote.payload!);
        if (metadata != null &&
            metadata.confirmedPayloadDigest != null &&
            (remote.version != metadata.remoteVersion ||
                remoteDigest != metadata.confirmedPayloadDigest)) {
          await _writeMetadata(
            remote.version,
            metadata.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            pendingDigest: policy.digest(_payload(savedLocal)),
            errorCode: 'configuration_conflict',
          );
          throw StateError('Remote roster catalog changed. Reload before saving.');
        }

        final payload = _payload(savedLocal);
        await _writeMetadata(
          remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: policy.digest(payload),
        );
        final savedRemote = await _saveRemote(
          expectedVersion: remote.version,
          payload: payload,
        );
        _ensureOwner();
        _validateSaved(savedRemote, payload, expectedVersion: remote.version);
        await _writeMetadata(
          savedRemote.version,
          policy.digest(payload),
          ConfigurationSyncState.synchronized,
        );
        return savedLocal;
      } on ConfigurationApiException catch (error) {
        if (error.statusCode == 409) {
          await _writeMetadata(
            metadata?.remoteVersion ?? 0,
            metadata?.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            pendingDigest: policy.digest(_payload(savedLocal)),
            errorCode: 'configuration_conflict',
          );
        } else {
          await _recordPending(
            savedLocal,
            error,
            ambiguous: error.statusCode == 0,
          );
        }
        rethrow;
      }
    });
  }

  Future<ConfigurationSyncMetadata?> loadSyncMetadata() async {
    _ensureOwner();
    final metadata = await _readMetadata();
    _ensureOwner();
    return metadata;
  }

  /// Reads the latest server snapshot for an explicit user comparison.
  Future<RosterTemplateCatalog> loadRemoteSnapshot() async {
    _ensureOwner();
    final remote = await _getRemote();
    _ensureOwner();
    _validateRemote(remote);
    final metadata = await _readMetadata();
    if (metadata?.state == ConfigurationSyncState.conflict ||
        metadata?.state == ConfigurationSyncState.ambiguousWrite) {
      await _writeMetadata(
        remote.version,
        metadata?.confirmedPayloadDigest,
        metadata!.state,
        pendingDigest: metadata.pendingPayloadDigest,
        errorCode: metadata.lastErrorCode,
      );
    }
    return remote.payload == null
        ? RosterTemplateCatalog(const [])
        : codec.decode(jsonEncode(remote.payload));
  }

  /// Resolves conflict only after a user selects the authoritative snapshot.
  Future<void> resolveConflict({required bool useRemote}) async {
    _ensureOwner();
    await _withLock(() async {
      final metadata = await _readMetadata();
      if (metadata?.state != ConfigurationSyncState.conflict &&
          metadata?.state != ConfigurationSyncState.ambiguousWrite) {
        throw StateError('There is no roster catalog conflict to resolve.');
      }
      final remote = await _getRemote();
      _ensureOwner();
      _validateRemote(remote);
      if (remote.version != metadata!.remoteVersion) {
        await _writeMetadata(
          remote.version,
          metadata.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: metadata.pendingPayloadDigest,
          errorCode: 'configuration_changed_after_review',
        );
        throw StateError(
          'The remote roster catalog changed after comparison. Reload both snapshots before resolving.',
        );
      }
      if (useRemote) {
        final remoteCatalog = remote.payload == null
            ? RosterTemplateCatalog(const [])
            : codec.decode(jsonEncode(remote.payload));
        await localRepository.save(remoteCatalog);
        _ensureOwner();
        await _writeMetadata(
          remote.version,
          remote.payload == null ? null : policy.digest(remote.payload!),
          ConfigurationSyncState.synchronized,
        );
        return;
      }

      final local = await localRepository.load();
      _ensureOwner();
      final payload = _payload(local);
      try {
        final saved = await _saveRemote(
          expectedVersion: remote.version,
          payload: payload,
        );
        _ensureOwner();
        _validateSaved(saved, payload, expectedVersion: remote.version);
        await _writeMetadata(
          saved.version,
          policy.digest(payload),
          ConfigurationSyncState.synchronized,
        );
      } on ConfigurationApiException catch (error) {
        if (error.statusCode == 409) {
          await _writeMetadata(
            remote.version,
            metadata.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            pendingDigest: policy.digest(payload),
            errorCode: 'configuration_conflict',
          );
        } else {
          await _recordPending(
            local,
            error,
            ambiguous: error.statusCode == 0,
          );
        }
        rethrow;
      }
    });
  }

  /// Reconciles an ambiguous write with a read-only GET; it never retries PUT.
  Future<bool> recoverAmbiguousWrite() async {
    _ensureOwner();
    final metadata = await _readMetadata();
    if (metadata?.state != ConfigurationSyncState.ambiguousWrite ||
        metadata?.pendingPayloadDigest == null) {
      throw StateError('There is no ambiguous roster catalog write to recover.');
    }
    final remote = await _getRemote();
    _ensureOwner();
    _validateRemote(remote);
    final remoteDigest = remote.payload == null
        ? null
        : policy.digest(remote.payload!);
    if (remoteDigest != metadata!.pendingPayloadDigest) return false;
    final local = await localRepository.load();
    _ensureOwner();
    if (policy.digest(_payload(local)) != metadata.pendingPayloadDigest) {
      return false;
    }
    await _writeMetadata(
      remote.version,
      remoteDigest,
      ConfigurationSyncState.synchronized,
    );
    return true;
  }

  /// Uploads the complete preserved local catalog after explicit approval.
  Future<void> migrateLocalData({
    required bool explicitlyApproved,
    required RosterTemplateCatalog expectedCatalog,
  }) async {
    if (!explicitlyApproved) {
      throw StateError('Explicit user approval is required for roster catalog migration.');
    }
    _ensureOwner();
    await _withLock(() async {
      final local = await localRepository.load();
      _ensureOwner();
      if (local.templates.isEmpty) {
        throw StateError('There is no local roster catalog to migrate.');
      }
      if (policy.digest(_payload(local)) !=
          policy.digest(_payload(expectedCatalog))) {
        throw StateError(
          'The local roster catalog changed after preview. Reload and review it before approving migration.',
        );
      }
      final remote = await _getRemote();
      _ensureOwner();
      _validateRemote(remote);
      if (remote.version != 0 || remote.payload != null) {
        throw StateError(
          'The remote roster catalog already exists; first migration is no longer valid.',
        );
      }
      final payload = policy.explicitFirstMigration(
        localPayload: _payload(local),
        remoteVersion: remote.version,
        explicitlyApproved: explicitlyApproved,
      );
      try {
        final saved = await _saveRemote(
          expectedVersion: 0,
          payload: payload,
        );
        _ensureOwner();
        _validateSaved(saved, payload, expectedVersion: 0);
        await _writeMetadata(
          saved.version,
          policy.digest(payload),
          ConfigurationSyncState.synchronized,
        );
      } on ConfigurationApiException catch (error) {
        await _recordPending(
          local,
          error,
          ambiguous: error.statusCode == 0,
        );
        rethrow;
      }
    });
  }

  Map<String, Object?> _payload(RosterTemplateCatalog catalog) =>
      jsonDecode(codec.encode(catalog)) as Map<String, Object?>;

  Future<ConfigurationDocument> _getRemote() {
    if (scopeType == 'personal') return api.personal(configKey);
    return api.organization(organizationId: scopeId, configKey: configKey);
  }

  Future<ConfigurationDocument> _saveRemote({
    required int expectedVersion,
    required Map<String, Object?> payload,
  }) {
    if (scopeType == 'personal') {
      return api.savePersonal(
        configKey: configKey,
        expectedVersion: expectedVersion,
        payload: payload,
      );
    }
    return api.saveOrganization(
      organizationId: scopeId,
      configKey: configKey,
      expectedVersion: expectedVersion,
      payload: payload,
    );
  }

  Future<ConfigurationSyncMetadata?> _readMetadata() => _metadataStore.read(
    ownerNamespace: ownerNamespace,
    scopeType: scopeType,
    scopeId: scopeId,
    configKey: configKey,
  );

  Future<void> _writeMetadata(
    int version,
    String? confirmedDigest,
    ConfigurationSyncState state, {
    String? pendingDigest,
    String? errorCode,
  }) => _metadataStore.write(ConfigurationSyncMetadata(
    ownerNamespace: ownerNamespace,
    scopeType: scopeType,
    scopeId: scopeId,
    configKey: configKey,
    payloadFormatVersion: RosterTemplateCatalogCodec.formatVersion,
    remoteVersion: version,
    state: state,
    confirmedPayloadDigest: confirmedDigest,
    pendingPayloadDigest: pendingDigest,
    lastErrorCode: errorCode,
    updatedAt: clock().toUtc(),
  ));

  Future<void> _recordPending(
    RosterTemplateCatalog catalog,
    ConfigurationApiException error, {
    bool ambiguous = false,
  }) async {
    final old = await _readMetadata();
    await _writeMetadata(
      old?.remoteVersion ?? 0,
      old?.confirmedPayloadDigest,
      ambiguous
          ? ConfigurationSyncState.ambiguousWrite
          : ConfigurationSyncState.pendingUpload,
      pendingDigest: policy.digest(_payload(catalog)),
      errorCode: ambiguous ? 'ambiguous_write' : error.code,
    );
  }

  void _validateRemote(ConfigurationDocument document) {
    if (document.scopeType != scopeType ||
        (scopeType == 'organization' && document.scopeId != scopeId) ||
        document.configKey != configKey ||
        document.version < 0 ||
        (document.version == 0 && document.payload != null) ||
        (document.version > 0 && document.payload == null)) {
      throw const FormatException('Invalid remote roster template catalog document.');
    }
    if (document.payload != null) codec.decode(jsonEncode(document.payload));
  }

  void _validateSaved(
    ConfigurationDocument document,
    Map<String, Object?> expectedPayload, {
    required int expectedVersion,
  }) {
    _validateRemote(document);
    if (document.version != expectedVersion + 1 ||
        document.payload == null ||
        policy.digest(document.payload!) != policy.digest(expectedPayload)) {
      throw const FormatException('Roster catalog server read-back does not match the saved snapshot.');
    }
  }

  void _ensureOwner() {
    if (_currentOwner != ownerNamespace.trim()) {
      throw StateError(
        'The authenticated account changed during roster catalog synchronization.',
      );
    }
  }

  Future<T> _withLock<T>(Future<T> Function() action) async {
    final key = '${ownerNamespace.trim()}|$scopeType|$scopeId';
    final previous = _mutationTails[key] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = completer.future;
    _mutationTails[key] = next;
    await previous;
    try {
      return await action();
    } finally {
      completer.complete();
      if (identical(_mutationTails[key], next)) _mutationTails.remove(key);
    }
  }
}

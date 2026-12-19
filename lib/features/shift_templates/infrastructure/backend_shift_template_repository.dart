import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/shift_template.dart';
import '../../../domain/repositories/shift_template_repository.dart';
import '../../configuration/domain/configuration_sync_metadata.dart';
import '../../configuration/infrastructure/configuration_document_api_client.dart';
import '../../configuration/infrastructure/configuration_document_sync_policy.dart';
import '../../configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'shift_template_json_codec.dart';
import 'shared_preferences_shift_template_repository.dart';

/// Account-scoped offline cache backed by Laravel's versioned configuration API.
///
/// Existing unscoped preferences are deliberately not imported here: their
/// owner cannot be proven. They remain untouched for an explicit migration UI.
class BackendShiftTemplateRepository implements ShiftTemplateRepository {
  BackendShiftTemplateRepository({
    required this.api,
    required this.ownerNamespaceProvider,
    SharedPreferences? preferences,
    ConfigurationSyncMetadataStore? metadataStore,
    this.codec = const ShiftTemplateJsonCodec(),
    this.policy = const ConfigurationDocumentSyncPolicy(),
    ShiftTemplateRepository? legacyRepository,
    DateTime Function()? clock,
  }) : _providedPreferences = preferences,
       _metadataStore = metadataStore ??
           SharedPreferencesConfigurationSyncMetadataStore(),
       _legacyRepository = legacyRepository ?? SharedPreferencesShiftTemplateRepository(),
       clock = clock ?? DateTime.now;

  static const configKey = 'shift.templates.v1';
  static const _cachePrefix = 'shift_tools.shift_templates.account.v1.';
  static const _legacyMigrationMarkerPrefix =
      'shift_tools.shift_templates.legacy_migrated.v1.';
  static final Map<String, Future<void>> _mutationTails = <String, Future<void>>{};

  final ConfigurationDocumentApiClient api;
  final String? Function() ownerNamespaceProvider;
  final SharedPreferences? _providedPreferences;
  final ConfigurationSyncMetadataStore _metadataStore;
  final ShiftTemplateRepository _legacyRepository;
  final ShiftTemplateJsonCodec codec;
  final ConfigurationDocumentSyncPolicy policy;
  final DateTime Function() clock;

  Future<SharedPreferences>? _preferencesFuture;

  Future<SharedPreferences> get _preferences async =>
      _providedPreferences ??
      (_preferencesFuture ??= SharedPreferences.getInstance());

  String? get _owner {
    final value = ownerNamespaceProvider()?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  String _cacheKey(String owner) =>
      '$_cachePrefix${sha256.convert(utf8.encode(owner))}';

  @override
  Future<Result<List<ShiftTemplate>>> findAll({bool activeOnly = true}) async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure(
        'กรุณาเข้าสู่ระบบก่อนโหลดการตั้งค่าเวรส่วนตัว',
      );
    }
    final local = await _readCache(owner);
    if (local case Failure<List<ShiftTemplate>>()) return local;
    final localValues = (local as Success<List<ShiftTemplate>>).value;

    if (!api.isConfigured) {
      return Success(_filter(localValues, activeOnly));
    }

    final ConfigurationDocument remote;
    try {
      remote = await api.personal(configKey);
      _ensureOwner(owner);
      _validateRemote(remote);
    } on ConfigurationApiException catch (error, stackTrace) {
      if (localValues.isNotEmpty) {
        await _recordPending(owner, localValues, error);
        return Success(_filter(localValues, activeOnly));
      }
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ไม่สามารถตรวจสอบการตั้งค่าเวรจากเซิร์ฟเวอร์ได้',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final metadata = await _readMetadata(owner);
    if (metadata?.state == ConfigurationSyncState.ambiguousWrite ||
        metadata?.state == ConfigurationSyncState.conflict) {
      // Ordinary reads must not resolve or downgrade an uncertain write.
      // Recovery/comparison has dedicated, read-only user-invoked paths.
      return Success(_filter(localValues, activeOnly));
    }
    final remotePayload = remote.payload;
    final remoteValues = remotePayload == null
        ? const <ShiftTemplate>[]
        : codec.decode(jsonEncode(remotePayload));
    final localPayload = localValues.isEmpty ? null : _payload(localValues);
    final confirmedDigest = metadata?.confirmedPayloadDigest;
    final decision = policy.reconcile(
      localPayload: localPayload,
      remotePayload: remotePayload,
      remoteVersion: remote.version,
      lastConfirmedRemoteVersion: metadata?.remoteVersion ?? 0,
      lastConfirmedRemoteDigest: confirmedDigest,
      hasPendingLocalChanges:
          metadata?.state == ConfigurationSyncState.pendingUpload ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite ||
          metadata?.state == ConfigurationSyncState.conflict,
    );

    switch (decision.action) {
      case ConfigurationReconciliationAction.useEmpty:
        await _writeMetadata(owner, remote.version, null,
            ConfigurationSyncState.synchronized);
        return const Success(<ShiftTemplate>[]);
      case ConfigurationReconciliationAction.stageFirstMigration:
        // The local digest is pending data, not a server-confirmed digest.
        // Keep the confirmed digest null until an approved migration succeeds.
        await _writeMetadata(
          owner,
          remote.version,
          null,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: decision.localDigest,
          errorCode: 'migration_approval_required',
        );
        return Success(_filter(localValues, activeOnly));
      case ConfigurationReconciliationAction.adoptRemote:
        await _writeCache(owner, remoteValues);
        _ensureOwner(owner);
        await _writeMetadata(owner, remote.version, decision.remoteDigest,
            ConfigurationSyncState.synchronized);
        return Success(_filter(remoteValues, activeOnly));
      case ConfigurationReconciliationAction.refreshRemote:
        if (decision.remoteDigest != decision.localDigest) {
          await _writeCache(owner, remoteValues);
          _ensureOwner(owner);
        }
        await _writeMetadata(owner, remote.version, decision.remoteDigest,
            ConfigurationSyncState.synchronized);
        return Success(_filter(remoteValues, activeOnly));
      case ConfigurationReconciliationAction.keepLocalPending:
        await _writeMetadata(
          owner,
          metadata?.remoteVersion ?? remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: decision.localDigest,
          errorCode: metadata?.lastErrorCode,
        );
        return Success(_filter(localValues, activeOnly));
      case ConfigurationReconciliationAction.conflict:
        await _writeMetadata(
          owner,
          remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: decision.localDigest,
          errorCode: 'configuration_conflict',
        );
        return const PersistenceFailure(
          'การตั้งค่าเวรในเครื่องและเซิร์ฟเวอร์ไม่ตรงกัน ข้อมูลทั้งสองฝั่งยังคงอยู่และต้องตรวจสอบก่อนบันทึก',
        );
    }
  }

  @override
  Future<Result<ShiftTemplate?>> findById(String id) async {
    final result = await findAll(activeOnly: false);
    return switch (result) {
      Success<List<ShiftTemplate>>(value: final values) =>
        Success(values.where((item) => item.id == id).firstOrNull),
      Failure<List<ShiftTemplate>>() =>
        PersistenceFailure(result.message, cause: result),
    };
  }

  @override
  Future<Result<ShiftTemplate>> save(ShiftTemplate template) async {
    if (template.id.trim().isEmpty ||
        template.code.trim().isEmpty ||
        template.name.trim().isEmpty) {
      return const ValidationFailure('Shift template data is incomplete.');
    }
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure(
        'กรุณาเข้าสู่ระบบก่อนบันทึกการตั้งค่าเวรส่วนตัว',
      );
    }
    return _withLock(owner, () async {
      final loaded = await _readCache(owner);
      if (loaded case Failure<List<ShiftTemplate>>()) {
        return PersistenceFailure(loaded.message, cause: loaded);
      }
      final values = List<ShiftTemplate>.of(
        (loaded as Success<List<ShiftTemplate>>).value,
      );
      final location = _normalizeLocation(template.location);
      if (values.any((item) =>
          item.id != template.id &&
          _normalizeLocation(item.location) == location &&
          item.code.trim().toLowerCase() == template.code.trim().toLowerCase())) {
        return ValidationFailure(
          'Shift code "${template.code}" is already in use.',
        );
      }
      final index = values.indexWhere((item) => item.id == template.id);
      if (index == -1) {
        values.add(template);
      } else {
        values[index] = template;
      }
      await _writeCache(owner, values);
      _ensureOwner(owner);
      final synced = await _syncExplicitEdit(owner, values);
      return synced
          ? Success(template)
          : const PersistenceFailure(
              'บันทึกไว้ในเครื่องแล้ว แต่ยังซิงค์เซิร์ฟเวอร์ไม่สำเร็จ โปรดตรวจสอบสถานะก่อนลองอีกครั้ง',
            );
    });
  }

  @override
  Future<Result<void>> delete(String id) async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure(
        'กรุณาเข้าสู่ระบบก่อนแก้ไขการตั้งค่าเวรส่วนตัว',
      );
    }
    return _withLock(owner, () async {
      final loaded = await _readCache(owner);
      if (loaded case Failure<List<ShiftTemplate>>()) {
        return PersistenceFailure(loaded.message, cause: loaded);
      }
      final values = (loaded as Success<List<ShiftTemplate>>)
          .value.where((item) => item.id != id).toList();
      await _writeCache(owner, values);
      _ensureOwner(owner);
      final synced = await _syncExplicitEdit(owner, values);
      return synced
          ? const Success<void>(null)
          : const PersistenceFailure<void>(
              'ลบจากรายการในเครื่องแล้ว แต่เซิร์ฟเวอร์ยังไม่ยืนยันการเปลี่ยนแปลง',
            );
    });
  }

  String _legacyMigrationMarkerKey(String owner) =>
      '$_legacyMigrationMarkerPrefix${sha256.convert(utf8.encode(owner))}';

  /// Returns the exact account-local snapshot that an approved first migration
  /// would upload. Existing unscoped data is only read as a candidate.
  Future<Result<List<ShiftTemplate>>> loadMigrationCandidate() async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนตรวจสอบข้อมูลที่ต้องย้าย');
    }
    try {
      final store = await _preferences;
      if (store.getBool(_legacyMigrationMarkerKey(owner)) == true) {
        return const Success(<ShiftTemplate>[]);
      }
      final local = await _readCache(owner);
      _ensureOwner(owner);
      if (local case Failure<List<ShiftTemplate>>()) return local;
      final values = (local as Success<List<ShiftTemplate>>).value;
      final legacy = await _legacyRepository.findAll(activeOnly: false);
      _ensureOwner(owner);
      if (legacy case Failure<List<ShiftTemplate>>()) return legacy;
      final legacyValues = (legacy as Success<List<ShiftTemplate>>).value;
      if (values.isNotEmpty &&
          legacyValues.isNotEmpty &&
          policy.digest(_payload(values)) != policy.digest(_payload(legacyValues))) {
        return const ValidationFailure(
          'ข้อมูลเวรในบัญชีและข้อมูลเดิมในอุปกรณ์ไม่ตรงกัน ต้องตรวจสอบทั้งสองชุดก่อนย้าย',
        );
      }
      return Success(_filter(values.isNotEmpty ? values : legacyValues, false));
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ไม่สามารถอ่านข้อมูลเวรเดิมเพื่อแสดงตัวอย่างการย้ายได้',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Uploads the preserved local snapshot only after an explicit user approval.
  Future<Result<void>> migrateLocalData({
    required bool explicitlyApproved,
    required List<ShiftTemplate> expectedTemplates,
  }) async {
    if (!explicitlyApproved) {
      return const ValidationFailure('ต้องได้รับอนุมัติการย้ายข้อมูลจากผู้ใช้ก่อน');
    }
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนย้ายข้อมูล');
    }
    return _withLock(owner, () async {
      final local = await _readCache(owner);
      if (local case Failure<List<ShiftTemplate>>()) {
        return PersistenceFailure(local.message, cause: local);
      }
      var values = (local as Success<List<ShiftTemplate>>).value;
      final legacy = await _legacyRepository.findAll(activeOnly: false);
      if (legacy case Failure<List<ShiftTemplate>>()) {
        return PersistenceFailure(legacy.message, cause: legacy);
      }
      _ensureOwner(owner);
      final legacyValues = (legacy as Success<List<ShiftTemplate>>).value;
      if (values.isNotEmpty &&
          legacyValues.isNotEmpty &&
          policy.digest(_payload(values)) != policy.digest(_payload(legacyValues))) {
        return const PersistenceFailure(
          'ข้อมูลเวรในบัญชีและข้อมูลเดิมในอุปกรณ์ไม่ตรงกัน ต้องตรวจสอบทั้งสองชุดก่อนย้าย',
        );
      }
      if (values.isEmpty) {
        values = legacyValues;
        if (values.isNotEmpty) await _writeCache(owner, values);
      }
      if (values.isEmpty) {
        return const ValidationFailure('ไม่มีข้อมูลในเครื่องให้ย้าย');
      }
      if (policy.digest(_payload(values)) !=
          policy.digest(_payload(expectedTemplates))) {
        return const ValidationFailure(
          'ข้อมูลในเครื่องเปลี่ยนหลังจากแสดงตัวอย่าง กรุณาโหลดและตรวจสอบรายการใหม่ก่อนอนุมัติ',
        );
      }
      try {
        final remote = await api.personal(configKey);
        _ensureOwner(owner);
        _validateRemote(remote);
        if (remote.version != 0 || remote.payload != null) {
          return const PersistenceFailure(
            'เซิร์ฟเวอร์มีข้อมูลอยู่แล้ว จึงไม่สามารถใช้การย้ายครั้งแรกได้',
          );
        }
        final payload = policy.explicitFirstMigration(
          localPayload: _payload(values),
          remoteVersion: remote.version,
          explicitlyApproved: explicitlyApproved,
        );
        final saved = await api.savePersonal(
          configKey: configKey,
          expectedVersion: 0,
          payload: payload,
        );
        _ensureOwner(owner);
        _validateSaved(saved, payload, expectedVersion: 0);
        await _writeMetadata(owner, saved.version, policy.digest(payload),
            ConfigurationSyncState.synchronized);
        final preferences = await _preferences;
        final markerKey = _legacyMigrationMarkerKey(owner);
        final markerSaved = await preferences.setBool(markerKey, true);
        if (!markerSaved || preferences.getBool(markerKey) != true) {
          return const PersistenceFailure(
            'เซิร์ฟเวอร์ยืนยันการย้ายข้อมูลแล้ว แต่บันทึกสถานะการย้ายในอุปกรณ์ไม่สำเร็จ โปรดโหลดสถานะใหม่ก่อนดำเนินการซ้ำ',
          );
        }
        return const Success<void>(null);
      } on ConfigurationApiException catch (error, stackTrace) {
        await _recordPending(owner, values, error,
            ambiguous: error.statusCode == 0);
        return NetworkFailure(
          error.message,
          statusCode: error.statusCode == 0 ? null : error.statusCode,
          cause: error,
          stackTrace: stackTrace,
        );
      } on Object catch (error, stackTrace) {
        return PersistenceFailure(
          'ไม่สามารถย้ายข้อมูลเวรไปยังเซิร์ฟเวอร์ได้',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  /// Reads the immutable server revision history for an explicit user review.
  Future<Result<List<ConfigurationDocumentRevision>>> loadRevisionHistory() async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนดูประวัติการตั้งค่าเวร');
    }
    try {
      final revisions = await api.personalRevisions(configKey);
      _ensureOwner(owner);
      return Success(List.unmodifiable(revisions));
    } on ConfigurationApiException catch (error, stackTrace) {
      return NetworkFailure(error.message, statusCode: error.statusCode == 0 ? null : error.statusCode, cause: error, stackTrace: stackTrace);
    } on Object catch (error, stackTrace) {
      return PersistenceFailure('ไม่สามารถโหลดประวัติการตั้งค่าเวรได้', cause: error, stackTrace: stackTrace);
    }
  }

  /// Restores an immutable version by writing it as a new CAS revision.
  Future<Result<void>> restoreRevision({
    required int version,
    required bool explicitlyApproved,
  }) async {
    if (!explicitlyApproved) {
      return const ValidationFailure('ต้องยืนยันการกู้คืนเวอร์ชันก่อนบันทึก');
    }
    if (version < 1) {
      return const ValidationFailure('เวอร์ชันที่เลือกไม่ถูกต้อง');
    }
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนกู้คืนการตั้งค่าเวร');
    }
    return _withLock(owner, () async {
      Map<String, Object?>? intendedPayload;
      List<ShiftTemplate>? previousValues;
      int? expectedRemoteVersion;
      var writeAttempted = false;
      ConfigurationSyncMetadata? metadata;
      try {
        metadata = await _readMetadata(owner);
        if (metadata?.hasPendingChanges == true) {
          return const ValidationFailure(
            'ยังมีการแก้ไขหรือ Conflict ที่รอการตรวจสอบ ต้องจัดการรายการนั้นก่อนกู้คืน',
          );
        }

        final remote = await api.personal(configKey);
        _ensureOwner(owner);
        _validateRemote(remote);
        if (remote.version < 1 || remote.payload == null) {
          return const ValidationFailure('ไม่พบเอกสารตั้งค่าเวรบนเซิร์ฟเวอร์');
        }
        expectedRemoteVersion = remote.version;
        final remoteDigest = policy.digest(remote.payload!);
        if (metadata != null &&
            metadata.state == ConfigurationSyncState.synchronized &&
            (metadata.remoteVersion != remote.version ||
                metadata.confirmedPayloadDigest != remoteDigest)) {
          await _writeMetadata(
            owner,
            remote.version,
            metadata.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            errorCode: 'configuration_changed_before_revision_restore',
          );
          return const ValidationFailure(
            'ข้อมูลบนเซิร์ฟเวอร์เปลี่ยนไปจากเวอร์ชันที่อุปกรณ์ยืนยัน กรุณาโหลดข้อมูลใหม่ก่อนกู้คืน',
          );
        }

        final revisions = await api.personalRevisions(configKey);
        _ensureOwner(owner);
        final selected = revisions.where((item) => item.version == version).firstOrNull;
        if (selected == null || selected.version >= remote.version) {
          return const ValidationFailure(
            'ไม่พบเวอร์ชันเก่าที่เลือก หรือเวอร์ชันดังกล่าวเป็นเวอร์ชันปัจจุบันแล้ว',
          );
        }
        final restored = codec.decode(jsonEncode(selected.payload));
        final previous = await _readCache(owner);
        if (previous case Failure<List<ShiftTemplate>>()) {
          return PersistenceFailure(previous.message, cause: previous);
        }
        previousValues = (previous as Success<List<ShiftTemplate>>).value;
        final restoredPayload = _payload(restored);
        intendedPayload = restoredPayload;
        await _writeCache(owner, restored);
        _ensureOwner(owner);
        await _writeMetadata(
          owner,
          remote.version,
          metadata?.confirmedPayloadDigest ?? remoteDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: policy.digest(restoredPayload),
          errorCode: 'revision_restore_pending',
        );

        // From this point a timeout may mean the server committed the PUT.
        writeAttempted = true;
        final saved = await api.savePersonal(
          configKey: configKey,
          expectedVersion: remote.version,
          schemaVersion: selected.schemaVersion,
          payload: restoredPayload,
          effectiveFrom: selected.effectiveFrom,
          effectiveTo: selected.effectiveTo,
        );
        _ensureOwner(owner);
        _validateSaved(saved, restoredPayload, expectedVersion: remote.version);
        await _writeMetadata(
          owner,
          saved.version,
          policy.digest(restoredPayload),
          ConfigurationSyncState.synchronized,
        );
        return const Success<void>(null);
      } on ConfigurationApiException catch (error, stackTrace) {
        final pendingPayload = intendedPayload;
        if (writeAttempted && pendingPayload != null) {
          final ambiguous = error.statusCode == 0;
          await _writeMetadata(
            owner,
            expectedRemoteVersion ?? metadata?.remoteVersion ?? 0,
            metadata?.confirmedPayloadDigest,
            error.statusCode == 409
                ? ConfigurationSyncState.conflict
                : ambiguous
                ? ConfigurationSyncState.ambiguousWrite
                : ConfigurationSyncState.pendingUpload,
            pendingDigest: policy.digest(pendingPayload),
            errorCode: error.statusCode == 409
                ? 'configuration_conflict'
                : ambiguous
                ? 'ambiguous_revision_restore'
                : error.code,
          );
        } else if (previousValues != null) {
          await _writeCache(owner, previousValues);
        }
        return NetworkFailure<void>(
          error.message,
          statusCode: error.statusCode == 0 ? null : error.statusCode,
          cause: error,
          stackTrace: stackTrace,
        );
      } on Object catch (error, stackTrace) {
        final pendingPayload = intendedPayload;
        if (writeAttempted && pendingPayload != null) {
          await _writeMetadata(
            owner,
            expectedRemoteVersion ?? metadata?.remoteVersion ?? 0,
            metadata?.confirmedPayloadDigest,
            ConfigurationSyncState.ambiguousWrite,
            pendingDigest: policy.digest(pendingPayload),
            errorCode: 'revision_restore_readback_uncertain',
          );
        } else if (previousValues != null) {
          await _writeCache(owner, previousValues);
        }
        return PersistenceFailure(
          'ไม่สามารถกู้คืนเวอร์ชันการตั้งค่าเวรได้',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  Future<ConfigurationSyncMetadata?> loadSyncMetadata() async {
    final owner = _owner;
    if (owner == null) return null;
    try {
      final metadata = await _readMetadata(owner);
      _ensureOwner(owner);
      return metadata;
    } on Object {
      return null;
    }
  }

  /// Reads the latest remote snapshot for an explicit conflict comparison.
  Future<Result<List<ShiftTemplate>>> loadRemoteSnapshot() async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนตรวจสอบการตั้งค่าเวร');
    }
    try {
      final remote = await api.personal(configKey);
      _ensureOwner(owner);
      _validateRemote(remote);
      final metadata = await _readMetadata(owner);
      if (metadata?.state == ConfigurationSyncState.conflict ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite) {
        await _writeMetadata(
          owner,
          remote.version,
          metadata?.confirmedPayloadDigest,
          metadata!.state,
          pendingDigest: metadata.pendingPayloadDigest,
          errorCode: metadata.lastErrorCode,
        );
      }
      final values = remote.payload == null
          ? const <ShiftTemplate>[]
          : codec.decode(jsonEncode(remote.payload));
      return Success(_filter(values, false));
    } on ConfigurationApiException catch (error, stackTrace) {
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ไม่สามารถอ่านข้อมูลเวรจากเซิร์ฟเวอร์เพื่อเปรียบเทียบได้',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Resolves a conflict only after an explicit user choice.
  /// Keeping local performs one fresh CAS write; using remote replaces only
  /// the account-scoped cache after validating the current remote document.
  Future<Result<void>> resolveConflict({required bool useRemote}) async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนแก้ไข Conflict');
    }
    return _withLock(owner, () async {
      final metadata = await _readMetadata(owner);
      if (metadata?.state != ConfigurationSyncState.conflict &&
          metadata?.state != ConfigurationSyncState.ambiguousWrite) {
        return const ValidationFailure('ไม่มี Conflict หรือ Ambiguous Write ที่รอการตัดสินใจ');
      }
      try {
        final remote = await api.personal(configKey);
        _ensureOwner(owner);
        _validateRemote(remote);
        if (remote.version != metadata!.remoteVersion) {
          await _writeMetadata(
            owner,
            remote.version,
            metadata.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            pendingDigest: metadata.pendingPayloadDigest,
            errorCode: 'configuration_changed_after_review',
          );
          return const ValidationFailure(
            'ข้อมูลเซิร์ฟเวอร์เปลี่ยนหลังจากเปิดหน้าตรวจเทียบ กรุณาโหลดและเปรียบเทียบใหม่',
          );
        }
        if (useRemote) {
          final remoteValues = remote.payload == null
              ? const <ShiftTemplate>[]
              : codec.decode(jsonEncode(remote.payload));
          await _writeCache(owner, remoteValues);
          _ensureOwner(owner);
          await _writeMetadata(
            owner,
            remote.version,
            remote.payload == null ? null : policy.digest(remote.payload!),
            ConfigurationSyncState.synchronized,
          );
          return const Success<void>(null);
        }

        if (remote.version == 0 &&
            remote.payload == null &&
            metadata.lastErrorCode == 'migration_approval_required') {
          return const ValidationFailure(
            'ข้อมูลนี้ยังอยู่ในขั้นรออนุมัติย้ายข้อมูลครั้งแรก กรุณาใช้ขั้นตอนย้ายข้อมูลแทนการแก้ Conflict',
          );
        }
        final local = await _readCache(owner);
        if (local case Failure<List<ShiftTemplate>>()) {
          return PersistenceFailure(local.message, cause: local);
        }
        final localValues = (local as Success<List<ShiftTemplate>>).value;
        final payload = _payload(localValues);
        final saved = await api.savePersonal(
          configKey: configKey,
          expectedVersion: remote.version,
          payload: payload,
        );
        _ensureOwner(owner);
        _validateSaved(saved, payload, expectedVersion: remote.version);
        await _writeMetadata(
          owner,
          saved.version,
          policy.digest(payload),
          ConfigurationSyncState.synchronized,
        );
        return const Success<void>(null);
      } on ConfigurationApiException catch (error, stackTrace) {
        if (error.statusCode == 409) {
          final latest = await _readMetadata(owner);
          await _writeMetadata(
            owner,
            latest?.remoteVersion ?? 0,
            latest?.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            pendingDigest: latest?.pendingPayloadDigest,
            errorCode: 'configuration_conflict',
          );
        } else if (error.statusCode == 0) {
          final local = await _readCache(owner);
          if (local case Success<List<ShiftTemplate>>(value: final values)) {
            await _recordPending(owner, values, error, ambiguous: true);
          }
        }
        return NetworkFailure<void>(
          error.message,
          statusCode: error.statusCode == 0 ? null : error.statusCode,
          cause: error,
          stackTrace: stackTrace,
        );
      } on Object catch (error, stackTrace) {
        return PersistenceFailure(
          'ไม่สามารถแก้ Conflict ของการตั้งค่าเวรได้',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  /// Reconciles an ambiguous PUT by reading the server; it never retries a write.
  Future<Result<void>> recoverAmbiguousWrite() async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนตรวจสอบผลการบันทึก');
    }
    final metadata = await _readMetadata(owner);
    if (metadata?.state != ConfigurationSyncState.ambiguousWrite ||
        metadata?.pendingPayloadDigest == null) {
      return const ValidationFailure('ไม่มีการบันทึกที่ไม่ทราบผลให้ตรวจสอบ');
    }
    try {
      final remote = await api.personal(configKey);
      _ensureOwner(owner);
      _validateRemote(remote);
      final remoteDigest = remote.payload == null
          ? null
          : policy.digest(remote.payload!);
      if (remoteDigest != metadata!.pendingPayloadDigest) {
        return const ValidationFailure(
          'เซิร์ฟเวอร์ยังไม่ยืนยันข้อมูลชุดที่ค้างอยู่ ระบบจะไม่ส่งซ้ำอัตโนมัติ กรุณาเปรียบเทียบข้อมูลทั้งสองฝั่ง',
        );
      }
      final local = await _readCache(owner);
      if (local case Failure<List<ShiftTemplate>>()) {
        return PersistenceFailure(local.message, cause: local);
      }
      final localDigest = policy.digest(
        _payload((local as Success<List<ShiftTemplate>>).value),
      );
      if (localDigest != metadata.pendingPayloadDigest) {
        return const ValidationFailure(
          'ข้อมูลในเครื่องเปลี่ยนไปจากรายการที่ส่งครั้งก่อน ต้องตรวจสอบก่อนยืนยัน',
        );
      }
      await _writeMetadata(
        owner,
        remote.version,
        remoteDigest,
        ConfigurationSyncState.synchronized,
      );
      return const Success<void>(null);
    } on ConfigurationApiException catch (error, stackTrace) {
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ไม่สามารถตรวจสอบผลการบันทึกที่ไม่ทราบผลได้',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<bool> _syncExplicitEdit(
    String owner,
    List<ShiftTemplate> values,
  ) async {
    if (!api.isConfigured) return true;
    try {
      final metadata = await _readMetadata(owner);
      if (metadata?.state == ConfigurationSyncState.pendingUpload &&
          metadata?.remoteVersion == 0 &&
          metadata?.confirmedPayloadDigest == null &&
          metadata?.lastErrorCode != null) {
        // The local snapshot is durably saved. Remote upload is intentionally
        // deferred until the user approves the first migration.
        await _writeMetadata(
          owner,
          metadata?.remoteVersion ?? 0,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: policy.digest(_payload(values)),
          errorCode: metadata?.lastErrorCode,
        );
        return true;
      }
      if (metadata?.state == ConfigurationSyncState.conflict ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite) {
        return false;
      }
      final remote = await api.personal(configKey);
      _ensureOwner(owner);
      _validateRemote(remote);
      final currentDigest = remote.payload == null
          ? null
          : policy.digest(remote.payload!);
      if (metadata != null &&
          metadata.confirmedPayloadDigest != null &&
          (remote.version != metadata.remoteVersion ||
              currentDigest != metadata.confirmedPayloadDigest)) {
        await _writeMetadata(
          owner,
          remote.version,
          metadata.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: policy.digest(_payload(values)),
          errorCode: 'configuration_conflict',
        );
        return false;
      }
      if (remote.version == 0 && remote.payload == null &&
          metadata?.lastErrorCode == 'migration_approval_required') {
        return false;
      }
      final payload = _payload(values);
      await _writeMetadata(
        owner,
        remote.version,
        metadata?.confirmedPayloadDigest,
        ConfigurationSyncState.pendingUpload,
        pendingDigest: policy.digest(payload),
      );
      final saved = await api.savePersonal(
        configKey: configKey,
        expectedVersion: remote.version,
        payload: payload,
      );
      _ensureOwner(owner);
      _validateSaved(saved, payload, expectedVersion: remote.version);
      await _writeMetadata(owner, saved.version, policy.digest(payload),
          ConfigurationSyncState.synchronized);
      return true;
    } on ConfigurationApiException catch (error) {
      if (error.statusCode == 409) {
        final previous = await _readMetadata(owner);
        await _writeMetadata(
          owner,
          previous?.remoteVersion ?? 0,
          previous?.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: policy.digest(_payload(values)),
          errorCode: 'configuration_conflict',
        );
      } else {
        await _recordPending(owner, values, error,
            ambiguous: error.statusCode == 0);
      }
      return false;
    } on Object catch (error) {
      await _recordPending(
        owner,
        values,
        ConfigurationApiException(0, 'local_sync_error', '$error'),
      );
      return false;
    }
  }

  Future<Result<List<ShiftTemplate>>> _readCache(String owner) async {
    try {
      final source = (await _preferences).getString(_cacheKey(owner));
      return Success(source == null ? const [] : codec.decode(source));
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'Could not load the account-scoped shift-template cache.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _writeCache(String owner, List<ShiftTemplate> values) async {
    final store = await _preferences;
    final key = _cacheKey(owner);
    final encoded = codec.encode(values);
    await store.setString(key, encoded);
    final readBack = store.getString(key);
    if (readBack != encoded) {
      throw StateError('Shift-template cache read-back failed.');
    }
    codec.decode(readBack!);
  }

  Map<String, Object?> _payload(List<ShiftTemplate> values) =>
      jsonDecode(codec.encode(values)) as Map<String, Object?>;

  Future<ConfigurationSyncMetadata?> _readMetadata(String owner) =>
      _metadataStore.read(
        ownerNamespace: owner,
        scopeType: 'personal',
        scopeId: owner,
        configKey: configKey,
      );

  Future<void> _writeMetadata(
    String owner,
    int version,
    String? confirmedDigest,
    ConfigurationSyncState state, {
    String? pendingDigest,
    String? errorCode,
  }) =>
      _metadataStore.write(ConfigurationSyncMetadata(
        ownerNamespace: owner,
        scopeType: 'personal',
        scopeId: owner,
        configKey: configKey,
        payloadFormatVersion: ShiftTemplateJsonCodec.formatVersion,
        remoteVersion: version,
        state: state,
        confirmedPayloadDigest: confirmedDigest,
        pendingPayloadDigest: pendingDigest,
        lastErrorCode: errorCode,
        updatedAt: clock().toUtc(),
      ));

  Future<void> _recordPending(
    String owner,
    List<ShiftTemplate> values,
    ConfigurationApiException error, {
    bool ambiguous = false,
  }) async {
    final old = await _readMetadata(owner);
    await _writeMetadata(
      owner,
      old?.remoteVersion ?? 0,
      old?.confirmedPayloadDigest,
      ambiguous
          ? ConfigurationSyncState.ambiguousWrite
          : ConfigurationSyncState.pendingUpload,
      pendingDigest: policy.digest(_payload(values)),
      errorCode: ambiguous ? 'ambiguous_write' : error.code,
    );
  }

  void _validateRemote(ConfigurationDocument document) {
    if (document.scopeType != 'personal' ||
        document.configKey != configKey ||
        document.version < 0 ||
        (document.version == 0 && document.payload != null) ||
        (document.version > 0 && document.payload == null)) {
      throw const FormatException('เซิร์ฟเวอร์ส่งเอกสารตั้งค่าเวรที่ไม่สอดคล้องกัน');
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
      throw const FormatException('Server read-back does not match the saved shift templates.');
    }
  }

  void _ensureOwner(String expected) {
    if (_owner != expected) {
      throw StateError('The signed-in account changed during shift-template sync.');
    }
  }

  List<ShiftTemplate> _filter(List<ShiftTemplate> values, bool activeOnly) =>
      List.unmodifiable(values.where((item) => !activeOnly || item.active));

  String _normalizeLocation(String? value) => value?.trim().toLowerCase() ?? '';

  Future<T> _withLock<T>(String owner, Future<T> Function() action) async {
    final previous = _mutationTails[owner] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = completer.future;
    _mutationTails[owner] = next;
    await previous;
    try {
      return await action();
    } finally {
      completer.complete();
      if (identical(_mutationTails[owner], next)) {
        _mutationTails.remove(owner);
      }
    }
  }
}

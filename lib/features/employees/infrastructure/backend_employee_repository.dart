import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/employee.dart';
import '../../../domain/repositories/employee_repository.dart';
import '../../configuration/domain/configuration_sync_metadata.dart';
import '../../configuration/infrastructure/configuration_document_api_client.dart';
import '../../configuration/infrastructure/configuration_document_sync_policy.dart';
import '../../configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'employee_json_codec.dart';
import 'shared_preferences_employee_repository.dart';

/// Account-scoped employee directory backed by Laravel configuration documents.
///
/// The legacy unscoped SharedPreferences directory is never read during normal
/// startup. It remains available as an explicit migration candidate so changing
/// accounts or enabling the backend cannot silently publish another user's data.
class BackendEmployeeRepository implements EmployeeRepository {
  BackendEmployeeRepository({
    required this.api,
    required this.ownerNamespaceProvider,
    EmployeeRepository? legacyRepository,
    SharedPreferences? preferences,
    ConfigurationSyncMetadataStore? metadataStore,
    this.codec = const EmployeeJsonCodec(),
    this.policy = const ConfigurationDocumentSyncPolicy(),
    DateTime Function()? clock,
  }) : _legacyRepository =
           legacyRepository ?? SharedPreferencesEmployeeRepository(),
       _providedPreferences = preferences,
       _metadataStore =
           metadataStore ?? SharedPreferencesConfigurationSyncMetadataStore(),
       clock = clock ?? DateTime.now;

  static const configKey = 'employee.directory.v1';
  static const _cachePrefix = 'shift_tools.employee_directory.account.v1.';

  final ConfigurationDocumentApiClient api;
  final String? Function() ownerNamespaceProvider;
  final EmployeeRepository _legacyRepository;
  final SharedPreferences? _providedPreferences;
  final ConfigurationSyncMetadataStore _metadataStore;
  final EmployeeJsonCodec codec;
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
      _cachePrefix + sha256.convert(utf8.encode(owner)).toString();

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure(
        'กรุณาเข้าสู่ระบบก่อนโหลดทำเนียบพนักงานส่วนตัว',
      );
    }
    final cached = await _readCache(owner);
    _ensureOwner(owner);
    if (cached case Failure<List<Employee>>()) return cached;
    final local = (cached as Success<List<Employee>>).value;
    final hasLocalCache = await _hasCache(owner);
    _ensureOwner(owner);
    if (!api.isConfigured) return Success(_filter(local, activeOnly));

    final ConfigurationDocument remote;
    try {
      remote = await api.personal(configKey);
      _ensureOwner(owner);
      if (remote.schemaVersion != EmployeeJsonCodec.formatVersion ||
          remote.configKey != configKey ||
          remote.scopeType != 'personal' ||
          (remote.version == 0 && remote.payload != null) ||
          (remote.version > 0 && remote.payload == null)) {
        throw const FormatException('Invalid remote employee directory document.');
      }
    } on ConfigurationApiException catch (error, stackTrace) {
      // Authentication and authorization failures must never make a stale
      // account cache look like data confirmed for the current identity.
      if (error.statusCode == 401 || error.statusCode == 403) {
        return NetworkFailure(
          error.message,
          statusCode: error.statusCode,
          cause: error,
          stackTrace: stackTrace,
        );
      }
      if (local.isNotEmpty) return Success(_filter(local, activeOnly));
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ไม่สามารถตรวจสอบทำเนียบพนักงานจากเซิร์ฟเวอร์ได้',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final metadata = await _readMetadata(owner);
    _ensureOwner(owner);
    if (metadata?.state == ConfigurationSyncState.conflict ||
        metadata?.state == ConfigurationSyncState.ambiguousWrite) {
      return Success(_filter(local, activeOnly));
    }

    final remoteEmployees = remote.payload == null
        ? const <Employee>[]
        : codec.decode(jsonEncode(remote.payload));
    final localPayload = hasLocalCache ? _payload(local) : null;
    final decision = policy.reconcile(
      localPayload: localPayload,
      remotePayload: remote.payload,
      remoteVersion: remote.version,
      lastConfirmedRemoteVersion: metadata?.remoteVersion ?? 0,
      lastConfirmedRemoteDigest: metadata?.confirmedPayloadDigest,
      hasPendingLocalChanges:
          metadata?.state == ConfigurationSyncState.pendingUpload,
    );

    switch (decision.action) {
      case ConfigurationReconciliationAction.useEmpty:
        await _writeMetadata(
          owner,
          remote.version,
          null,
          ConfigurationSyncState.synchronized,
        );
        return const Success(<Employee>[]);
      case ConfigurationReconciliationAction.stageFirstMigration:
        await _writeMetadata(
          owner,
          remote.version,
          null,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: decision.localDigest,
          errorCode: 'migration_approval_required',
        );
        return Success(_filter(local, activeOnly));
      case ConfigurationReconciliationAction.adoptRemote:
      case ConfigurationReconciliationAction.refreshRemote:
        if (decision.remoteDigest != decision.localDigest) {
          await _writeCache(owner, remoteEmployees);
          _ensureOwner(owner);
        }
        await _writeMetadata(
          owner,
          remote.version,
          decision.remoteDigest,
          ConfigurationSyncState.synchronized,
        );
        return Success(_filter(remoteEmployees, activeOnly));
      case ConfigurationReconciliationAction.keepLocalPending:
        await _writeMetadata(
          owner,
          metadata?.remoteVersion ?? remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: decision.localDigest,
          errorCode: 'local_changes_pending',
        );
        return Success(_filter(local, activeOnly));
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
          'ทำเนียบพนักงานในเครื่องและเซิร์ฟเวอร์ไม่ตรงกัน ข้อมูลทั้งสองฝั่งยังคงอยู่',
        );
    }
  }

  @override
  Future<Result<Employee?>> findById(String id) async {
    final result = await findAll(activeOnly: false);
    return switch (result) {
      Success<List<Employee>>(value: final values) =>
        Success(values.where((item) => item.id == id).firstOrNull),
      Failure<List<Employee>>() =>
        PersistenceFailure(result.message, cause: result),
    };
  }

  @override
  Future<Result<List<Employee>>> search(String query) async {
    final result = await findAll(activeOnly: false);
    return switch (result) {
      Success<List<Employee>>(value: final values) =>
        Success(List.unmodifiable(values.where((item) => item.matches(query)))),
      Failure<List<Employee>>() =>
        PersistenceFailure(result.message, cause: result),
    };
  }

  @override
  Future<Result<Employee>> save(Employee employee) async {
    final validation = _validate([employee]);
    if (validation != null) {
      return ValidationFailure<Employee>(
        validation.message,
        fieldErrors: validation.fieldErrors,
      );
    }
    final loaded = await findAll(activeOnly: false);
    if (loaded case Failure<List<Employee>>()) {
      return PersistenceFailure(loaded.message, cause: loaded);
    }
    final values = List<Employee>.of(
      (loaded as Success<List<Employee>>).value,
    );
    if (values.any((item) =>
        item.id != employee.id &&
        item.employeeCode.trim().toLowerCase() ==
            employee.employeeCode.trim().toLowerCase())) {
      return ValidationFailure(
        'Employee code is already in use.',
        fieldErrors: const {'employeeCode': 'duplicate'},
      );
    }
    final index = values.indexWhere((item) => item.id == employee.id);
    if (index < 0) {
      values.add(employee);
    } else {
      values[index] = employee;
    }
    final saved = await saveAll(values);
    return switch (saved) {
      Success<List<Employee>>() => Success(employee),
      Failure<List<Employee>>() =>
        PersistenceFailure(saved.message, cause: saved),
    };
  }

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async {
    final validation = _validate(employees);
    if (validation != null) return validation;
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure(
        'กรุณาเข้าสู่ระบบก่อนบันทึกทำเนียบพนักงาน',
      );
    }
    try {
      await _writeCache(owner, employees);
      _ensureOwner(owner);
      if (!api.isConfigured) return Success(List.unmodifiable(employees));

      final remote = await api.personal(configKey);
      _ensureOwner(owner);
      if (remote.schemaVersion != EmployeeJsonCodec.formatVersion ||
          remote.scopeType != 'personal' ||
          (remote.version == 0 && remote.payload != null) ||
          (remote.version > 0 && remote.payload == null)) {
        throw const FormatException('Invalid remote employee directory document.');
      }

      final metadata = await _readMetadata(owner);
      _ensureOwner(owner);
      if (remote.version == 0) {
        await _writeMetadata(
          owner,
          0,
          null,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: policy.digest(_payload(employees)),
          errorCode: 'migration_approval_required',
        );
        return const PersistenceFailure(
          'ยังไม่มีทำเนียบพนักงานบนเซิร์ฟเวอร์ ต้องใช้ขั้นตอนตรวจสอบและยืนยันการย้ายข้อมูลก่อน',
        );
      }

      final remoteDigest = policy.digest(remote.payload!);
      if (metadata != null &&
          metadata.state != ConfigurationSyncState.synchronized &&
          metadata.state != ConfigurationSyncState.pendingUpload) {
        return const PersistenceFailure(
          'ทำเนียบพนักงานมีสถานะขัดแย้งหรือผลการบันทึกไม่ชัดเจน ต้องตรวจสอบก่อน',
        );
      }
      if (metadata == null &&
          policy.digest(_payload(employees)) != remoteDigest) {
        await _writeMetadata(
          owner,
          remote.version,
          null,
          ConfigurationSyncState.conflict,
          pendingDigest: policy.digest(_payload(employees)),
          errorCode: 'unreconciled_remote_document',
        );
        return const PersistenceFailure(
          'พบทำเนียบพนักงานบนเซิร์ฟเวอร์ก่อนการโหลดข้อมูล ต้องโหลดและตรวจสอบก่อนบันทึก',
        );
      }
      if (metadata != null &&
          metadata.confirmedPayloadDigest != null &&
          metadata.confirmedPayloadDigest != remoteDigest) {
        await _writeMetadata(
          owner,
          remote.version,
          metadata.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: policy.digest(_payload(employees)),
          errorCode: 'remote_changed',
        );
        return const PersistenceFailure(
          'ข้อมูลบนเซิร์ฟเวอร์เปลี่ยนไปแล้ว ข้อมูลในเครื่องยังคงอยู่และต้องตรวจสอบก่อน',
        );
      }

      final result = await api.savePersonal(
        configKey: configKey,
        expectedVersion: remote.version,
        payload: _payload(employees),
        schemaVersion: EmployeeJsonCodec.formatVersion,
      );
      _ensureOwner(owner);
      final readBack = await api.personal(configKey);
      _ensureOwner(owner);
      final expectedDigest = policy.digest(_payload(employees));
      if (readBack.version != result.version ||
          readBack.payload == null ||
          policy.digest(readBack.payload!) != expectedDigest) {
        await _writeMetadata(
          owner,
          remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.ambiguousWrite,
          pendingDigest: expectedDigest,
          errorCode: 'read_back_mismatch',
        );
        return const PersistenceFailure(
          'บันทึกแล้วแต่ตรวจสอบข้อมูลกลับไม่ตรงกัน ข้อมูลในเครื่องยังคงอยู่',
        );
      }
      await _writeMetadata(
        owner,
        readBack.version,
        expectedDigest,
        ConfigurationSyncState.synchronized,
      );
      return Success(List.unmodifiable(employees));
    } on ConfigurationApiException catch (error, stackTrace) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        return NetworkFailure(
          error.message,
          statusCode: error.statusCode,
          cause: error,
          stackTrace: stackTrace,
        );
      }
      _ensureOwner(owner);
      await _recordPending(owner, employees, error);
      if (error.statusCode == 409) {
        return const PersistenceFailure(
          'ทำเนียบพนักงานบนเซิร์ฟเวอร์เปลี่ยนไปแล้ว ข้อมูลในเครื่องยังคงอยู่และต้องตรวจสอบก่อน',
        );
      }
      return Success(List.unmodifiable(employees));
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'บันทึกทำเนียบพนักงานไม่สำเร็จ แต่ข้อมูลในเครื่องยังคงอยู่',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<Result<void>> delete(String id) async {
    final loaded = await findAll(activeOnly: false);
    if (loaded case Failure<List<Employee>>()) {
      return PersistenceFailure(loaded.message, cause: loaded);
    }
    final employees = (loaded as Success<List<Employee>>).value
        .where((item) => item.id != id)
        .toList(growable: false);
    final saved = await saveAll(employees);
    return switch (saved) {
      Success<List<Employee>>() => const Success(null),
      Failure<List<Employee>>() => PersistenceFailure(
          saved.message,
          cause: saved,
        ),
    };
  }

  /// Reads the old device-wide directory for a user-reviewed migration preview.
  Future<Result<List<Employee>>> loadLegacyMigrationCandidate() =>
      _legacyRepository.findAll(activeOnly: false);

  /// Returns the account cache first, otherwise the old device-wide directory.
  /// The caller must display the source and obtain confirmation before migration.
  Future<Result<List<Employee>>> loadMigrationCandidate() async {
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนตรวจสอบข้อมูลเดิม');
    }
    final cached = await _readCache(owner);
    _ensureOwner(owner);
    if (cached case Failure<List<Employee>>()) return cached;
    final values = (cached as Success<List<Employee>>).value;
    final legacy = await _legacyRepository.findAll(activeOnly: false);
    _ensureOwner(owner);
    if (legacy case Failure<List<Employee>>()) {
      return PersistenceFailure(legacy.message, cause: legacy);
    }
    final legacyValues = (legacy as Success<List<Employee>>).value;
    if (values.isNotEmpty &&
        legacyValues.isNotEmpty &&
        codec.encode(values) != codec.encode(legacyValues)) {
      return const PersistenceFailure(
        'พบข้อมูลทั้งในสำเนาของบัญชีและข้อมูลเดิมในอุปกรณ์ที่ไม่ตรงกัน ต้องตรวจสอบและรวมข้อมูลก่อนย้าย',
      );
    }
    return Success(values.isNotEmpty ? values : legacyValues);
  }

  /// Migrates the exact previewed local snapshot to an empty remote document.
  Future<Result<List<Employee>>> migrateLocalData({
    required List<Employee> expectedEmployees,
    required bool explicitlyApproved,
  }) async {
    if (!explicitlyApproved) {
      return const ValidationFailure('ต้องยืนยันการย้ายทำเนียบพนักงานก่อนดำเนินการ');
    }
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนย้ายข้อมูล');
    }
    final cached = await _readCache(owner);
    _ensureOwner(owner);
    if (cached case Failure<List<Employee>>()) {
      return PersistenceFailure(cached.message, cause: cached);
    }
    final cachedValues = (cached as Success<List<Employee>>).value;
    final legacy = await _legacyRepository.findAll(activeOnly: false);
    _ensureOwner(owner);
    if (legacy case Failure<List<Employee>>()) {
      return PersistenceFailure(legacy.message, cause: legacy);
    }
    final legacyValues = (legacy as Success<List<Employee>>).value;
    if (cachedValues.isNotEmpty &&
        legacyValues.isNotEmpty &&
        codec.encode(cachedValues) != codec.encode(legacyValues)) {
      return const PersistenceFailure(
        'พบข้อมูลทั้งในสำเนาของบัญชีและข้อมูลเดิมในอุปกรณ์ที่ไม่ตรงกัน ต้องตรวจสอบและรวมข้อมูลก่อนย้าย',
      );
    }
    final source = cachedValues.isNotEmpty ? cachedValues : legacyValues;
    if (codec.encode(source) != codec.encode(expectedEmployees)) {
      return const PersistenceFailure(
        'ข้อมูลทำเนียบพนักงานเปลี่ยนหลังจากแสดงตัวอย่าง กรุณาตรวจสอบใหม่',
      );
    }
    if (source.isEmpty) {
      return const ValidationFailure('ไม่มีข้อมูลพนักงานสำหรับย้าย');
    }
    try {
      final remote = await api.personal(configKey);
      _ensureOwner(owner);
      if (remote.version != 0 || remote.payload != null) {
        return const PersistenceFailure(
          'มีทำเนียบพนักงานบนเซิร์ฟเวอร์อยู่แล้ว จึงไม่สามารถย้ายทับได้',
        );
      }
      final payload = _payload(source);
      final saved = await api.savePersonal(
        configKey: configKey,
        expectedVersion: 0,
        payload: payload,
        schemaVersion: EmployeeJsonCodec.formatVersion,
      );
      _ensureOwner(owner);
      final readBack = await api.personal(configKey);
      _ensureOwner(owner);
      final digest = policy.digest(payload);
      if (readBack.version != saved.version ||
          readBack.payload == null ||
          policy.digest(readBack.payload!) != digest) {
        await _writeMetadata(
          owner,
          0,
          null,
          ConfigurationSyncState.ambiguousWrite,
          pendingDigest: digest,
          errorCode: 'migration_read_back_mismatch',
        );
        return const PersistenceFailure(
          'ย้ายข้อมูลแล้วแต่ตรวจสอบกลับไม่ตรงกัน ข้อมูลต้นฉบับยังคงอยู่',
        );
      }
      await _writeCache(owner, source);
      await _writeMetadata(
        owner,
        readBack.version,
        digest,
        ConfigurationSyncState.synchronized,
      );
      return Success(List.unmodifiable(source));
    } on ConfigurationApiException catch (error, stackTrace) {
      await _recordPending(owner, source, error);
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ย้ายทำเนียบพนักงานไม่สำเร็จ ข้อมูลต้นฉบับยังคงอยู่',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Migrates the exact previewed legacy snapshot only after explicit approval.
  Future<Result<List<Employee>>> migrateLegacyData({
    required List<Employee> expectedEmployees,
    required bool explicitlyApproved,
  }) async {
    if (!explicitlyApproved) {
      return const ValidationFailure(
        'ต้องยืนยันการย้ายทำเนียบพนักงานก่อนดำเนินการ',
      );
    }
    final owner = _owner;
    if (owner == null) {
      return const PersistenceFailure('กรุณาเข้าสู่ระบบก่อนย้ายข้อมูล');
    }
    final current = await _legacyRepository.findAll(activeOnly: false);
    if (current case Failure<List<Employee>>()) {
      return PersistenceFailure(current.message, cause: current);
    }
    final currentValues = (current as Success<List<Employee>>).value;
    if (codec.encode(currentValues) != codec.encode(expectedEmployees)) {
      return const PersistenceFailure(
        'ข้อมูลทำเนียบพนักงานเปลี่ยนหลังจากแสดงตัวอย่าง กรุณาตรวจสอบใหม่',
      );
    }
    try {
      final remote = await api.personal(configKey);
      _ensureOwner(owner);
      if (remote.version != 0 || remote.payload != null) {
        return const PersistenceFailure(
          'มีทำเนียบพนักงานบนเซิร์ฟเวอร์อยู่แล้ว จึงไม่สามารถย้ายทับได้',
        );
      }
      if (currentValues.isEmpty) {
        return const ValidationFailure('ไม่มีข้อมูลพนักงานสำหรับย้าย');
      }
      final payload = _payload(currentValues);
      final saved = await api.savePersonal(
        configKey: configKey,
        expectedVersion: 0,
        payload: payload,
        schemaVersion: EmployeeJsonCodec.formatVersion,
      );
      _ensureOwner(owner);
      final readBack = await api.personal(configKey);
      _ensureOwner(owner);
      final digest = policy.digest(payload);
      if (readBack.version != saved.version ||
          readBack.payload == null ||
          policy.digest(readBack.payload!) != digest) {
        await _writeMetadata(
          owner,
          0,
          null,
          ConfigurationSyncState.ambiguousWrite,
          pendingDigest: digest,
          errorCode: 'migration_read_back_mismatch',
        );
        return const PersistenceFailure(
          'ย้ายข้อมูลแล้วแต่ตรวจสอบกลับไม่ตรงกัน ข้อมูลต้นฉบับยังคงอยู่',
        );
      }
      await _writeCache(owner, currentValues);
      await _writeMetadata(
        owner,
        readBack.version,
        digest,
        ConfigurationSyncState.synchronized,
      );
      return Success(List.unmodifiable(currentValues));
    } on ConfigurationApiException catch (error, stackTrace) {
      await _recordPending(owner, currentValues, error);
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ย้ายทำเนียบพนักงานไม่สำเร็จ ข้อมูลต้นฉบับยังคงอยู่',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<Result<List<Employee>>> _readCache(String owner) async {
    try {
      final preferences = await _preferences;
      final source = preferences.getString(_cacheKey(owner));
      if (source == null) return const Success(<Employee>[]);
      return Success(codec.decode(source));
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'อ่านสำเนาทำเนียบพนักงานในเครื่องไม่สำเร็จ',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<bool> _hasCache(String owner) async {
    final preferences = await _preferences;
    return preferences.containsKey(_cacheKey(owner));
  }

  Future<void> _writeCache(String owner, List<Employee> employees) async {
    final preferences = await _preferences;
    final key = _cacheKey(owner);
    final encoded = codec.encode(employees);
    await preferences.setString(key, encoded);
    final readBack = preferences.getString(key);
    if (readBack != encoded) {
      throw StateError('Employee directory cache read-back failed.');
    }
    codec.decode(readBack!);
  }

  Map<String, Object?> _payload(List<Employee> employees) => {
    'formatVersion': EmployeeJsonCodec.formatVersion,
    'employees': jsonDecode(codec.encode(employees))['employees'],
  };

  Future<ConfigurationSyncMetadata?> _readMetadata(String owner) =>
      _metadataStore.read(
        ownerNamespace: owner,
        scopeType: 'personal',
        scopeId: owner,
        configKey: configKey,
      );

  Future<void> _writeMetadata(
    String owner,
    int remoteVersion,
    String? confirmedDigest,
    ConfigurationSyncState state, {
    String? pendingDigest,
    String? errorCode,
  }) => _metadataStore.write(ConfigurationSyncMetadata(
    ownerNamespace: owner,
    scopeType: 'personal',
    scopeId: owner,
    configKey: configKey,
    payloadFormatVersion: EmployeeJsonCodec.formatVersion,
    remoteVersion: remoteVersion,
    state: state,
    confirmedPayloadDigest: confirmedDigest,
    pendingPayloadDigest: pendingDigest,
    lastErrorCode: errorCode,
    updatedAt: clock().toUtc(),
  ));

  Future<void> _recordPending(
    String owner,
    List<Employee> employees,
    ConfigurationApiException error,
  ) async {
    final metadata = await _readMetadata(owner);
    _ensureOwner(owner);
    await _writeMetadata(
      owner,
      metadata?.remoteVersion ?? 0,
      metadata?.confirmedPayloadDigest,
      error.statusCode == 0
          ? ConfigurationSyncState.ambiguousWrite
          : error.statusCode == 409
              ? ConfigurationSyncState.conflict
              : ConfigurationSyncState.pendingUpload,
      pendingDigest: policy.digest(_payload(employees)),
      errorCode: error.statusCode == 409
          ? 'configuration_conflict'
          : error.statusCode == 0
              ? 'network_ambiguous'
              : error.code,
    );
  }

  ValidationFailure<List<Employee>>? _validate(List<Employee> employees) {
    final ids = <String>{};
    final codes = <String>{};
    for (final employee in employees) {
      if (employee.id.trim().isEmpty ||
          employee.employeeCode.trim().isEmpty ||
          employee.firstName.trim().isEmpty ||
          employee.department.id.trim().isEmpty) {
        return const ValidationFailure('Employee data is incomplete.');
      }
      if (!ids.add(employee.id)) {
        return const ValidationFailure('Employee IDs must be unique.');
      }
      if (!codes.add(employee.employeeCode.trim().toLowerCase())) {
        return const ValidationFailure('Employee codes must be unique.');
      }
    }
    return null;
  }

  List<Employee> _filter(List<Employee> values, bool activeOnly) =>
      List.unmodifiable(
        values.where((employee) => !activeOnly || employee.active),
      );

  void _ensureOwner(String expected) {
    if (_owner != expected) {
      throw StateError('Google account changed during employee directory operation.');
    }
  }
}

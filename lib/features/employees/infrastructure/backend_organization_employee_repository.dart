import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/employee.dart';
import '../../../domain/repositories/employee_repository.dart';
import '../../configuration/domain/configuration_sync_metadata.dart';
import '../../configuration/infrastructure/configuration_document_api_client.dart';
import '../../configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import '../../configuration/infrastructure/configuration_document_sync_policy.dart';
import 'employee_json_codec.dart';

/// Organization-owned employee directory using the existing versioned
/// Laravel configuration-document API.
///
/// The local repository must be namespaced by both the authenticated account
/// and organization. Backend membership checks remain authoritative; a 401 or
/// 403 is never converted into a successful cache read.
class BackendOrganizationEmployeeRepository implements EmployeeRepository {
  BackendOrganizationEmployeeRepository({
    required this.api,
    required this.organizationId,
    required this.ownerNamespaceProvider,
    required this.membershipVerifier,
    required this.localRepository,
    required this.metadataStore,
    this.codec = const EmployeeJsonCodec(),
    this.policy = const ConfigurationDocumentSyncPolicy(),
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    if (organizationId.trim().isEmpty) {
      throw ArgumentError.value(organizationId, 'organizationId');
    }
  }

  static const configKey = 'employee.directory.v1';

  final ConfigurationDocumentApiClient api;
  final String organizationId;
  final String? Function() ownerNamespaceProvider;
  final Future<bool> Function(String organizationId) membershipVerifier;
  final EmployeeRepository localRepository;
  final ConfigurationSyncMetadataStore metadataStore;
  final EmployeeJsonCodec codec;
  final ConfigurationDocumentSyncPolicy policy;
  final DateTime Function() clock;

  String? get _owner {
    final value = ownerNamespaceProvider()?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Future<String> _requireOwner() async {
    final owner = _owner;
    if (owner == null) throw StateError('Sign in before opening the organization directory.');
    if (!await membershipVerifier(organizationId)) {
      throw StateError('This account is not an active member of the selected organization.');
    }
    _ensureOwner(owner);
    return owner;
  }

  void _ensureOwner(String expected) {
    if (_owner != expected) {
      throw StateError('The signed-in account changed during the organization directory operation.');
    }
  }

  Future<ConfigurationSyncMetadata?> _readMetadata(String owner) =>
      metadataStore.read(
        ownerNamespace: owner,
        scopeType: 'organization',
        scopeId: organizationId,
        configKey: configKey,
      );

  Future<void> _writeMetadata(
    String owner,
    int version,
    String? confirmedDigest,
    ConfigurationSyncState state, {
    String? pendingDigest,
    String? errorCode,
  }) => metadataStore.write(ConfigurationSyncMetadata(
    ownerNamespace: owner,
    scopeType: 'organization',
    scopeId: organizationId,
    configKey: configKey,
    payloadFormatVersion: EmployeeJsonCodec.formatVersion,
    remoteVersion: version,
    state: state,
    confirmedPayloadDigest: confirmedDigest,
    pendingPayloadDigest: pendingDigest,
    lastErrorCode: errorCode,
    updatedAt: clock().toUtc(),
  ));

  Map<String, Object?> _payload(List<Employee> employees) =>
      jsonDecode(codec.encode(employees)) as Map<String, Object?>;

  void _validateRemote(ConfigurationDocument document) {
    if (document.scopeType != 'organization' ||
        document.scopeId != organizationId ||
        document.configKey != configKey ||
        document.schemaVersion != EmployeeJsonCodec.formatVersion ||
        document.version < 0 ||
        (document.version == 0 && document.payload != null) ||
        (document.version > 0 && document.payload == null)) {
      throw const FormatException('Invalid organization employee directory document.');
    }
  }

  List<Employee> _decodeRemote(ConfigurationDocument document) {
    final payload = document.payload;
    if (payload == null) return const [];
    final root = Map<String, Object?>.from(payload);
    if (root['formatVersion'] != EmployeeJsonCodec.formatVersion) {
      throw const FormatException('Unsupported organization employee directory format.');
    }
    return codec.decode(jsonEncode(root));
  }

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async {
    try {
      final owner = await _requireOwner();
      final localResult = await localRepository.findAll(activeOnly: false);
      _ensureOwner(owner);
      if (localResult case Failure<List<Employee>>()) {
        return PersistenceFailure(localResult.message, cause: localResult);
      }
      final local = (localResult as Success<List<Employee>>).value;
      if (!api.isConfigured) return Success(_filter(local, activeOnly));

      final remote = await api.organization(
        organizationId: organizationId,
        configKey: configKey,
      );
      _ensureOwner(owner);
      _validateRemote(remote);
      final metadata = await _readMetadata(owner);
      _ensureOwner(owner);
      if (metadata?.state == ConfigurationSyncState.conflict ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite) {
        return const PersistenceFailure(
          'ทำเนียบพนักงานองค์กรมีรายการขัดแย้งหรือผลบันทึกไม่ชัดเจน ต้องตรวจสอบก่อน',
        );
      }

      final remoteEmployees = _decodeRemote(remote);
      final remoteDigest = remote.payload == null
          ? null
          : policy.digest(remote.payload!);
      final localPayload = local.isEmpty ? null : _payload(local);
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
        case ConfigurationReconciliationAction.adoptRemote:
        case ConfigurationReconciliationAction.refreshRemote:
          if (decision.remoteDigest != decision.localDigest) {
            final saved = await localRepository.saveAll(remoteEmployees);
            _ensureOwner(owner);
            if (saved case Failure<List<Employee>>()) {
              return PersistenceFailure(saved.message, cause: saved);
            }
          }
          await _writeMetadata(
            owner,
            remote.version,
            remoteDigest,
            ConfigurationSyncState.synchronized,
          );
          return Success(_filter(remoteEmployees, activeOnly));
        case ConfigurationReconciliationAction.stageFirstMigration:
        case ConfigurationReconciliationAction.keepLocalPending:
          await _writeMetadata(
            owner,
            remote.version,
            metadata?.confirmedPayloadDigest,
            ConfigurationSyncState.pendingUpload,
            pendingDigest: decision.localDigest,
            errorCode: 'migration_approval_required',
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
            'ข้อมูลทำเนียบพนักงานองค์กรในเครื่องและเซิร์ฟเวอร์ไม่ตรงกัน ข้อมูลทั้งสองฝั่งยังคงอยู่',
          );
      }
    } on ConfigurationApiException catch (error, stackTrace) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        return NetworkFailure(
          error.message,
          statusCode: error.statusCode,
          cause: error,
          stackTrace: stackTrace,
        );
      }
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'ไม่สามารถตรวจสอบทำเนียบพนักงานองค์กรได้',
        cause: error,
        stackTrace: stackTrace,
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
    final loaded = await findAll(activeOnly: false);
    if (loaded case Failure<List<Employee>>()) {
      return PersistenceFailure(loaded.message, cause: loaded);
    }
    final values = List<Employee>.of((loaded as Success<List<Employee>>).value);
    final duplicate = values.any((item) =>
        item.id != employee.id &&
        item.employeeCode.trim().toLowerCase() ==
            employee.employeeCode.trim().toLowerCase());
    if (duplicate) {
      return const ValidationFailure(
        'รหัสพนักงานนี้มีอยู่ในองค์กรแล้ว',
        fieldErrors: {'employeeCode': 'duplicate'},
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
    try {
      final owner = await _requireOwner();
      final before = await localRepository.findAll(activeOnly: false);
      _ensureOwner(owner);
      if (before case Failure<List<Employee>>()) {
        return PersistenceFailure(before.message, cause: before);
      }
      final previousLocal = (before as Success<List<Employee>>).value;
      final localSaved = await localRepository.saveAll(employees);
      _ensureOwner(owner);
      if (localSaved case Failure<List<Employee>>()) {
        return PersistenceFailure(localSaved.message, cause: localSaved);
      }
      if (!api.isConfigured) return Success(List.unmodifiable(employees));

      final metadata = await _readMetadata(owner);
      _ensureOwner(owner);
      if (metadata?.state == ConfigurationSyncState.conflict ||
          metadata?.state == ConfigurationSyncState.ambiguousWrite) {
        return const PersistenceFailure('ต้องแก้ไขข้อขัดแย้งของทำเนียบองค์กรก่อนบันทึก');
      }

      final remote = await api.organization(
        organizationId: organizationId,
        configKey: configKey,
      );
      _ensureOwner(owner);
      _validateRemote(remote);
      if (remote.version == 0 && previousLocal.isNotEmpty) {
        await _writeMetadata(
          owner,
          0,
          null,
          ConfigurationSyncState.pendingUpload,
          pendingDigest: policy.digest(_payload(employees)),
          errorCode: 'migration_approval_required',
        );
        return const PersistenceFailure(
          'พบข้อมูลเดิมในเครื่อง แต่ยังไม่มีข้อมูลบนเซิร์ฟเวอร์ ต้องตรวจสอบและยืนยันการย้ายก่อน',
        );
      }
      final remoteDigest = remote.payload == null
          ? null
          : policy.digest(remote.payload!);
      if (metadata?.confirmedPayloadDigest != null &&
          (metadata!.remoteVersion != remote.version ||
              metadata.confirmedPayloadDigest != remoteDigest)) {
        await _writeMetadata(
          owner,
          remote.version,
          metadata.confirmedPayloadDigest,
          ConfigurationSyncState.conflict,
          pendingDigest: policy.digest(_payload(employees)),
          errorCode: 'remote_changed',
        );
        return const PersistenceFailure(
          'ข้อมูลทำเนียบองค์กรบนเซิร์ฟเวอร์เปลี่ยนไปแล้ว ต้องโหลดและตรวจสอบก่อน',
        );
      }
      if (remote.version > 0 &&
          metadata?.confirmedPayloadDigest == null &&
          remoteDigest != policy.digest(_payload(previousLocal))) {
        await _writeMetadata(
          owner,
          remote.version,
          null,
          ConfigurationSyncState.conflict,
          pendingDigest: policy.digest(_payload(employees)),
          errorCode: 'unreviewed_remote_document',
        );
        return const PersistenceFailure(
          'พบข้อมูลบนเซิร์ฟเวอร์ที่ยังไม่ได้ตรวจสอบ กรุณาโหลดข้อมูลก่อนบันทึก',
        );
      }

      final payload = _payload(employees);
      final saved = await api.saveOrganization(
        organizationId: organizationId,
        configKey: configKey,
        expectedVersion: remote.version,
        payload: payload,
        schemaVersion: EmployeeJsonCodec.formatVersion,
      );
      _ensureOwner(owner);
      final readBack = await api.organization(
        organizationId: organizationId,
        configKey: configKey,
      );
      _ensureOwner(owner);
      final digest = policy.digest(payload);
      if (readBack.version != saved.version ||
          readBack.payload == null ||
          policy.digest(readBack.payload!) != digest) {
        await _writeMetadata(
          owner,
          remote.version,
          metadata?.confirmedPayloadDigest,
          ConfigurationSyncState.ambiguousWrite,
          pendingDigest: digest,
          errorCode: 'read_back_mismatch',
        );
        return const PersistenceFailure(
          'บันทึกแล้วแต่ตรวจสอบข้อมูลกลับไม่ตรงกัน ข้อมูลในเครื่องยังคงอยู่',
        );
      }
      await _writeMetadata(
        owner,
        readBack.version,
        digest,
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
      if (error.statusCode == 409) {
        final owner = _owner;
        if (owner != null) {
          final metadata = await _readMetadata(owner);
          _ensureOwner(owner);
          await _writeMetadata(
            owner,
            metadata?.remoteVersion ?? 0,
            metadata?.confirmedPayloadDigest,
            ConfigurationSyncState.conflict,
            pendingDigest: policy.digest(_payload(employees)),
            errorCode: 'configuration_conflict',
          );
        }
        return const PersistenceFailure(
          'ข้อมูลทำเนียบองค์กรเปลี่ยนไปพร้อมกับการบันทึก ข้อมูลในเครื่องยังคงอยู่และต้องตรวจสอบก่อน',
        );
      }
      return NetworkFailure(
        error.message,
        statusCode: error.statusCode == 0 ? null : error.statusCode,
        cause: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'บันทึกทำเนียบพนักงานองค์กรไม่สำเร็จ ข้อมูลในเครื่องยังคงอยู่',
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
      Failure<List<Employee>>() =>
        PersistenceFailure(saved.message, cause: saved),
    };
  }

  ValidationFailure<List<Employee>>? _validate(List<Employee> employees) {
    final ids = <String>{};
    final codes = <String>{};
    for (final employee in employees) {
      if (employee.id.trim().isEmpty ||
          employee.employeeCode.trim().isEmpty ||
          employee.firstName.trim().isEmpty ||
          employee.department.id.trim().isEmpty) {
        return const ValidationFailure('ข้อมูลพนักงานไม่ครบถ้วน');
      }
      if (!ids.add(employee.id)) {
        return const ValidationFailure('รหัสประจำตัวพนักงานซ้ำกัน');
      }
      if (!codes.add(employee.employeeCode.trim().toLowerCase())) {
        return const ValidationFailure('รหัสพนักงานซ้ำกัน');
      }
    }
    return null;
  }

  List<Employee> _filter(List<Employee> values, bool activeOnly) =>
      List.unmodifiable(values.where((employee) => !activeOnly || employee.active));
}

/// Namespaces the existing atomic employee cache by account and organization.
/// Raw identifiers are hashed and never written into preference keys.
String organizationEmployeeCacheNamespace(String owner, String organizationId) {
  final digest = sha256.convert(utf8.encode('$owner\u0000$organizationId'));
  return 'organization.$digest';
}

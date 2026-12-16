import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/repositories/employee_repository.dart';
import 'package:phakphum_calendar/features/configuration/domain/configuration_sync_metadata.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/backend_organization_employee_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const employee = Employee(
    id: 'employee-1',
    employeeCode: 'E001',
    firstName: 'Somchai',
    lastName: 'Example',
    nickname: 'Chai',
    department: Department(id: 'dept-1', code: 'D1', name: 'Clinic'),
    position: 'Nurse',
  );

  Map<String, Object?> document({
    required int version,
    Map<String, Object?>? payload,
  }) => {
    'id': 'organization-directory-1',
    'scope_type': 'organization',
    'scope_id': 'organization-1',
    'config_key': BackendOrganizationEmployeeRepository.configKey,
    'schema_version': 1,
    'version': version,
    'payload': payload,
    'effective_from': null,
    'effective_to': null,
  };

  setUp(() {
    _MemoryEmployeeRepository.reset();
    _MemoryConfigurationSyncMetadataStore.reset();
  });

  BackendOrganizationEmployeeRepository createRepository({
    required ConfigurationDocumentApiClient client,
    required Future<bool> Function(String) membershipVerifier,
  }) => BackendOrganizationEmployeeRepository(
    api: client,
    organizationId: 'organization-1',
    ownerNamespaceProvider: () => 'account-1',
    membershipVerifier: membershipVerifier,
    localRepository: _MemoryEmployeeRepository(),
    metadataStore: _MemoryConfigurationSyncMetadataStore(),
  );

  test('creates first organization directory through version-zero CAS and read-back', () async {
    var version = 0;
    Map<String, Object?>? payload;
    var puts = 0;
    final client = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        if (request.method == 'PUT') {
          puts++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['expected_version'], version);
          version++;
          payload = Map<String, Object?>.from(body['payload'] as Map);
        }
        return http.Response(
          jsonEncode({'data': document(version: version, payload: payload)}),
          200,
        );
      }),
    );
    final repository = createRepository(
      client: client,
      membershipVerifier: (_) async => true,
    );

    final saved = await repository.save(employee);
    expect(saved, isA<Success<Employee>>());
    expect(puts, 1);
    expect(version, 1);

    final loaded = await repository.findAll(activeOnly: false);
    expect(loaded, isA<Success<List<Employee>>>());
    expect((loaded as Success<List<Employee>>).value, [employee]);
    client.close();
  });

  test('does not return stale organization cache after membership revocation', () async {
    final local = _MemoryEmployeeRepository();
    await local.save(employee);
    final client = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'membership_revoked',
              'message': 'Membership revoked.',
            },
          }),
          403,
        );
      }),
    );
    final repository = BackendOrganizationEmployeeRepository(
      api: client,
      organizationId: 'organization-1',
      ownerNamespaceProvider: () => 'account-1',
      membershipVerifier: (_) async => true,
      localRepository: local,
      metadataStore: _MemoryConfigurationSyncMetadataStore(),
    );

    final result = await repository.findAll(activeOnly: false);
    expect(result, isA<NetworkFailure<List<Employee>>>());
    expect((result as NetworkFailure<List<Employee>>).statusCode, 403);
    client.close();
  });

  test('fails closed when the account changes during membership verification', () async {
    var owner = 'account-1';
    final client = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        fail('No API request should be made after an account switch.');
      }),
    );
    final repository = BackendOrganizationEmployeeRepository(
      api: client,
      organizationId: 'organization-1',
      ownerNamespaceProvider: () => owner,
      membershipVerifier: (_) async {
        owner = 'account-2';
        return true;
      },
      localRepository: _MemoryEmployeeRepository(),
      metadataStore: _MemoryConfigurationSyncMetadataStore(),
    );

    final result = await repository.findAll(activeOnly: false);

    expect(result, isA<PersistenceFailure<List<Employee>>>());
    client.close();
  });

  test('does not expose organization cache when membership verification is offline', () async {
    final local = _MemoryEmployeeRepository();
    await local.save(employee);
    final client = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        fail('The backend must not be queried when membership cannot be verified.');
      }),
    );
    final repository = BackendOrganizationEmployeeRepository(
      api: client,
      organizationId: 'organization-1',
      ownerNamespaceProvider: () => 'account-1',
      membershipVerifier: (_) async => throw StateError('offline'),
      localRepository: local,
      metadataStore: _MemoryConfigurationSyncMetadataStore(),
    );

    final result = await repository.findAll(activeOnly: false);

    expect(result, isA<PersistenceFailure<List<Employee>>>());
    client.close();
  });

  test('blocks access when the membership verifier denies the organization', () async {
    final client = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        fail('No API request should be made after membership denial.');
      }),
    );
    final repository = createRepository(
      client: client,
      membershipVerifier: (_) async => false,
    );

    final result = await repository.findAll(activeOnly: false);
    expect(result, isA<PersistenceFailure<List<Employee>>>());
    client.close();
  });
}

class _MemoryEmployeeRepository implements EmployeeRepository {
  static List<Employee> _employees = [];

  static void reset() => _employees = [];

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async =>
      Success(List.unmodifiable(
        _employees.where((item) => !activeOnly || item.active),
      ));

  @override
  Future<Result<Employee?>> findById(String id) async =>
      Success(_employees.where((item) => item.id == id).firstOrNull);

  @override
  Future<Result<List<Employee>>> search(String query) async =>
      Success(List.unmodifiable(_employees.where((item) => item.matches(query))));

  @override
  Future<Result<Employee>> save(Employee employee) async {
    final values = List<Employee>.of(_employees)
      ..removeWhere((item) => item.id == employee.id)
      ..add(employee);
    final result = await saveAll(values);
    return result.fold(
      onSuccess: (_) => Success(employee),
      onFailure: (failure) => PersistenceFailure(
        failure.message,
        cause: failure,
        stackTrace: failure.stackTrace,
      ),
    );
  }

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async {
    _employees = List<Employee>.of(employees);
    return Success(List.unmodifiable(_employees));
  }

  @override
  Future<Result<void>> delete(String id) async {
    _employees = _employees.where((item) => item.id != id).toList();
    return const Success(null);
  }
}

class _MemoryConfigurationSyncMetadataStore
    implements ConfigurationSyncMetadataStore {
  static final Map<String, ConfigurationSyncMetadata> _values = {};

  static void reset() => _values.clear();

  String _key({
    required String ownerNamespace,
    required String scopeType,
    required String scopeId,
    required String configKey,
  }) => [ownerNamespace, scopeType, scopeId, configKey].join('|');

  @override
  Future<ConfigurationSyncMetadata?> read({
    required String ownerNamespace,
    required String scopeType,
    required String scopeId,
    required String configKey,
  }) async => _values[_key(
    ownerNamespace: ownerNamespace,
    scopeType: scopeType,
    scopeId: scopeId,
    configKey: configKey,
  )];

  @override
  Future<void> write(ConfigurationSyncMetadata metadata) async {
    _values[_key(
      ownerNamespace: metadata.ownerNamespace,
      scopeType: metadata.scopeType,
      scopeId: metadata.scopeId,
      configKey: metadata.configKey,
    )] = metadata;
  }
}

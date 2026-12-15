import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/repositories/employee_repository.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/backend_employee_repository.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/employee_json_codec.dart';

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
    'id': 'employee-directory-1',
    'scope_type': 'personal',
    'scope_id': 'account-1',
    'config_key': BackendEmployeeRepository.configKey,
    'schema_version': 1,
    'version': version,
    'payload': payload,
    'effective_from': null,
    'effective_to': null,
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BackendEmployeeRepository', () {
    test('keeps the old device directory as a migration candidate only', () async {
      var puts = 0;
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((request) async {
          if (request.method == 'PUT') puts++;
          return http.Response(
            jsonEncode({'data': document(version: 0)}),
            200,
          );
        }),
      );
      final legacy = _MemoryEmployeeRepository([employee]);
      final repository = BackendEmployeeRepository(
        api: client,
        ownerNamespaceProvider: () => 'account-1',
        legacyRepository: legacy,
      );

      final loaded = await repository.findAll(activeOnly: false);
      final candidate = await repository.loadLegacyMigrationCandidate();

      expect(loaded, isA<Success<List<Employee>>>());
      expect((loaded as Success<List<Employee>>).value, isEmpty);
      expect(candidate, isA<Success<List<Employee>>>());
      expect((candidate as Success<List<Employee>>).value, [employee]);
      expect(puts, 0);
      client.close();
    });

    test('requires approval and an unchanged snapshot before migration', () async {
      var puts = 0;
      final payload = {
        'formatVersion': 1,
        'employees': [
          {
            'id': employee.id,
            'employeeCode': employee.employeeCode,
            'firstName': employee.firstName,
            'lastName': employee.lastName,
            'nickname': employee.nickname,
            'alternateNames': employee.alternateNames,
            'position': employee.position,
            'active': employee.active,
            'department': {
              'id': employee.department.id,
              'code': employee.department.code,
              'name': employee.department.name,
            },
          },
        ],
      };
      var remoteVersion = 0;
      Map<String, Object?>? remotePayload;
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((request) async {
          if (request.method == 'PUT') {
            puts++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['expected_version'], 0);
            remoteVersion = 1;
            remotePayload = Map<String, Object?>.from(body['payload'] as Map);
          }
          return http.Response(
            jsonEncode({
              'data': document(
                version: remoteVersion,
                payload: remotePayload,
              ),
            }),
            200,
          );
        }),
      );
      final repository = BackendEmployeeRepository(
        api: client,
        ownerNamespaceProvider: () => 'account-1',
        legacyRepository: _MemoryEmployeeRepository([employee]),
      );

      final denied = await repository.migrateLocalData(
        expectedEmployees: [employee],
        explicitlyApproved: false,
      );
      expect(denied, isA<ValidationFailure<List<Employee>>>());
      expect(puts, 0);

      final changed = await repository.migrateLocalData(
        expectedEmployees: const [],
        explicitlyApproved: true,
      );
      expect(changed, isA<PersistenceFailure<List<Employee>>>());
      expect(puts, 0);

      final migrated = await repository.migrateLocalData(
        expectedEmployees: [employee],
        explicitlyApproved: true,
      );
      expect(migrated, isA<Success<List<Employee>>>());
      expect((migrated as Success<List<Employee>>).value, [employee]);
      expect(puts, 1);
      expect(remotePayload!['employees'], (jsonDecode(jsonEncode(payload)) as Map)['employees']);
      client.close();
    });

    test('persists an intentionally empty directory instead of restoring deleted rows', () async {
      var version = 0;
      Map<String, Object?>? remotePayload;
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
            remotePayload = Map<String, Object?>.from(body['payload'] as Map);
          }
          return http.Response(
            jsonEncode({
              'data': document(version: version, payload: remotePayload),
            }),
            200,
          );
        }),
      );
      final repository = BackendEmployeeRepository(
        api: client,
        ownerNamespaceProvider: () => 'account-1',
        legacyRepository: _MemoryEmployeeRepository([employee]),
      );

      final initial = await repository.findAll(activeOnly: false);
      expect((initial as Success<List<Employee>>).value, isEmpty);
      final migrationCandidate = await repository.loadMigrationCandidate();
      final migrated = await repository.migrateLocalData(
        expectedEmployees:
            (migrationCandidate as Success<List<Employee>>).value,
        explicitlyApproved: true,
      );
      expect(migrated, isA<Success<List<Employee>>>());

      final deleted = await repository.saveAll(const []);
      expect(deleted, isA<Success<List<Employee>>>());
      final reloaded = await repository.findAll(activeOnly: false);
      expect((reloaded as Success<List<Employee>>).value, isEmpty);
      expect(puts, 2);
      expect(remotePayload!['employees'], isEmpty);
      client.close();
    });

    test('does not show stale cache after authentication or authorization failure', () async {
      final offlineClient = ConfigurationDocumentApiClient(
        baseUrl: '',
        idTokenProvider: () async => null,
      );
      final offlineRepository = BackendEmployeeRepository(
        api: offlineClient,
        ownerNamespaceProvider: () => 'account-1',
      );
      final saved = await offlineRepository.saveAll([employee]);
      expect(saved, isA<Success<List<Employee>>>());
      offlineClient.close();

      for (final statusCode in [401, 403]) {
        final client = ConfigurationDocumentApiClient(
          baseUrl: 'https://calendar.example.test',
          idTokenProvider: () async => 'token',
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({'message': 'Not authorized'}),
              statusCode,
            ),
          ),
        );
        final repository = BackendEmployeeRepository(
          api: client,
          ownerNamespaceProvider: () => 'account-1',
        );
        final loaded = await repository.findAll(activeOnly: false);
        expect(loaded, isA<NetworkFailure<List<Employee>>>());
        expect(
          (loaded as NetworkFailure<List<Employee>>).statusCode,
          statusCode,
        );
        client.close();
      }
    });

    test('does not report a backend save as successful after 401 or 403', () async {
      for (final statusCode in [401, 403]) {
        final client = ConfigurationDocumentApiClient(
          baseUrl: 'https://calendar.example.test',
          idTokenProvider: () async => 'token',
          httpClient: MockClient((request) async {
            if (request.method == 'GET') {
              final payload = Map<String, Object?>.from(
                jsonDecode(const EmployeeJsonCodec().encode([employee])) as Map,
              );
              return http.Response(
                jsonEncode({'data': document(version: 1, payload: payload)}),
                200,
              );
            }
            return http.Response(
              jsonEncode({'message': 'Not authorized'}),
              statusCode,
            );
          }),
        );
        final repository = BackendEmployeeRepository(
          api: client,
          ownerNamespaceProvider: () => 'account-1',
        );
        final saved = await repository.saveAll([employee]);
        expect(saved, isA<NetworkFailure<List<Employee>>>());
        expect(
          (saved as NetworkFailure<List<Employee>>).statusCode,
          statusCode,
        );
        client.close();
      }
    });

    test('separates local caches by authenticated account', () async {
      var owner = 'account-a';
      final client = ConfigurationDocumentApiClient(
        baseUrl: '',
        idTokenProvider: () async => null,
      );
      final repository = BackendEmployeeRepository(
        api: client,
        ownerNamespaceProvider: () => owner,
      );

      final saved = await repository.saveAll([employee]);
      expect(saved, isA<Success<List<Employee>>>());

      owner = 'account-b';
      final otherAccount = await repository.findAll(activeOnly: false);
      expect(otherAccount, isA<Success<List<Employee>>>());
      expect((otherAccount as Success<List<Employee>>).value, isEmpty);
      client.close();
    });
  });
}

class _MemoryEmployeeRepository implements EmployeeRepository {
  _MemoryEmployeeRepository(this.values);

  List<Employee> values;

  @override
  Future<Result<void>> delete(String id) async {
    values = values.where((item) => item.id != id).toList();
    return const Success(null);
  }

  @override
  Future<Result<List<Employee>>> findAll({bool activeOnly = true}) async =>
      Success(List.unmodifiable(
        values.where((item) => !activeOnly || item.active),
      ));

  @override
  Future<Result<Employee?>> findById(String id) async =>
      Success(values.where((item) => item.id == id).firstOrNull);

  @override
  Future<Result<List<Employee>>> search(String query) async =>
      Success(values.where((item) => item.matches(query)).toList());

  @override
  Future<Result<Employee>> save(Employee employee) async {
    values = [...values.where((item) => item.id != employee.id), employee];
    return Success(employee);
  }

  @override
  Future<Result<List<Employee>>> saveAll(List<Employee> employees) async {
    values = List.of(employees);
    return Success(List.unmodifiable(values));
  }
}

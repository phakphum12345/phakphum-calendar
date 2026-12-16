import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/backend_organization_employee_repository.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/shared_preferences_employee_repository.dart';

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
    SharedPreferences.setMockInitialValues({});
  });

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
    final repository = BackendOrganizationEmployeeRepository(
      api: client,
      organizationId: 'organization-1',
      ownerNamespaceProvider: () => 'account-1',
      membershipVerifier: (_) async => true,
      localRepository: SharedPreferencesEmployeeRepository(),
      metadataStore: SharedPreferencesConfigurationSyncMetadataStore(),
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
    final local = SharedPreferencesEmployeeRepository();
    await local.save(employee);
    final client = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({'error': {'code': 'membership_revoked', 'message': 'Membership revoked.'}}),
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
      metadataStore: SharedPreferencesConfigurationSyncMetadataStore(),
    );

    final result = await repository.findAll(activeOnly: false);
    expect(result, isA<NetworkFailure<List<Employee>>>());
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
    final repository = BackendOrganizationEmployeeRepository(
      api: client,
      organizationId: 'organization-1',
      ownerNamespaceProvider: () => 'account-1',
      membershipVerifier: (_) async => false,
      localRepository: SharedPreferencesEmployeeRepository(),
      metadataStore: SharedPreferencesConfigurationSyncMetadataStore(),
    );

    final result = await repository.findAll(activeOnly: false);
    expect(result, isA<PersistenceFailure<List<Employee>>>());
    client.close();
  });
}

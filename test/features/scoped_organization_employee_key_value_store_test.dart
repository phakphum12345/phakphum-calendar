import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/scoped_organization_employee_key_value_store.dart';
import 'package:phakphum_calendar/features/employees/infrastructure/shared_preferences_employee_repository.dart';

void main() {
  test('organization cache is isolated by account and organization', () async {
    final backing = _MemoryKeyValueStore();
    final accountAOrg1 = ScopedOrganizationEmployeeKeyValueStore(
      ownerNamespace: 'account-a',
      organizationId: 'organization-1',
      delegate: backing,
    );
    final accountAOrg2 = ScopedOrganizationEmployeeKeyValueStore(
      ownerNamespace: 'account-a',
      organizationId: 'organization-2',
      delegate: backing,
    );
    final accountBOrg1 = ScopedOrganizationEmployeeKeyValueStore(
      ownerNamespace: 'account-b',
      organizationId: 'organization-1',
      delegate: backing,
    );

    await accountAOrg1.setString('active', 'a');
    await accountAOrg2.setString('active', 'b');
    await accountBOrg1.setString('active', 'c');

    expect(await accountAOrg1.getString('active'), 'a');
    expect(await accountAOrg2.getString('active'), 'b');
    expect(await accountBOrg1.getString('active'), 'c');
    expect(backing.values.keys, hasLength(3));
    expect(
      backing.values.keys.join('|'),
      isNot(contains('account-a')),
    );
    expect(
      backing.values.keys.join('|'),
      isNot(contains('organization-1')),
    );
  });
}

class _MemoryKeyValueStore implements EmployeeKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

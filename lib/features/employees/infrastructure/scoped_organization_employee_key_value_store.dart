import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'shared_preferences_employee_repository.dart';

/// Isolates organization employee records by both account and organization.
///
/// The raw account and organization identifiers are never persisted as
/// preference keys. A fresh repository must be created when either identity
/// changes; the backend repository still rechecks the account after awaits.
class ScopedOrganizationEmployeeKeyValueStore
    implements EmployeeKeyValueStore {
  ScopedOrganizationEmployeeKeyValueStore({
    required this.ownerNamespace,
    required this.organizationId,
    EmployeeKeyValueStore? delegate,
  }) : _delegate = delegate ?? SharedPreferencesEmployeeKeyValueStore() {
    if (ownerNamespace.trim().isEmpty || organizationId.trim().isEmpty) {
      throw ArgumentError('Account and organization scope are required.');
    }
  }

  final String ownerNamespace;
  final String organizationId;
  final EmployeeKeyValueStore _delegate;

  static const _prefix = 'shift_tools.organization_employees.v1';

  String _key(String key) {
    final identity = [
      ownerNamespace.trim(),
      organizationId.trim(),
      key,
    ].join('\u0000');
    final digest = sha256.convert(utf8.encode(identity));
    return '$_prefix.$digest';
  }

  @override
  Future<String?> getString(String key) => _delegate.getString(_key(key));

  @override
  Future<void> setString(String key, String value) =>
      _delegate.setString(_key(key), value);
}

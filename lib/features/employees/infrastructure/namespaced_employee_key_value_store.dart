import 'shared_preferences_employee_repository.dart';

/// Adds an isolated storage namespace without changing the employee codec.
class NamespacedEmployeeKeyValueStore implements EmployeeKeyValueStore {
  NamespacedEmployeeKeyValueStore({
    required this.delegate,
    required this.namespace,
  }) {
    if (namespace.trim().isEmpty) {
      throw ArgumentError.value(namespace, 'namespace');
    }
  }

  final EmployeeKeyValueStore delegate;
  final String namespace;

  String _key(String key) => '$namespace.$key';

  @override
  Future<String?> getString(String key) => delegate.getString(_key(key));

  @override
  Future<void> setString(String key, String value) =>
      delegate.setString(_key(key), value);
}

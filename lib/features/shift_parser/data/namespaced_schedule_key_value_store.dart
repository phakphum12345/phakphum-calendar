import '../../schedule/data/shared_preferences_schedule_repository.dart';

/// Isolates a local Grid recovery journal from account-owned journal records.
class NamespacedScheduleKeyValueStore
    implements ScheduleKeyValueStore, ScheduleKeyEnumerator {
  NamespacedScheduleKeyValueStore({
    required this.delegate,
    required this.enumerator,
    required this.namespace,
  }) {
    if (namespace.trim().isEmpty) {
      throw ArgumentError.value(namespace, 'namespace');
    }
  }

  final ScheduleKeyValueStore delegate;
  final ScheduleKeyEnumerator enumerator;
  final String namespace;

  String _key(String key) => '$namespace.$key';

  @override
  Future<String?> getString(String key) => delegate.getString(_key(key));

  @override
  Future<void> setString(String key, String value) =>
      delegate.setString(_key(key), value);

  @override
  Future<void> remove(String key) => delegate.remove(_key(key));

  @override
  Future<Set<String>> getKeys() async {
    final prefix = '$namespace.';
    final keys = await enumerator.getKeys();
    return keys
        .where((key) => key.startsWith(prefix))
        .map((key) => key.substring(prefix.length))
        .toSet();
  }
}

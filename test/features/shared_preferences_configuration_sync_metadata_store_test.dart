import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/features/configuration/domain/configuration_sync_metadata.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  ConfigurationSyncMetadata metadata({
    String owner = 'user-a',
    String scope = 'user-a',
    String configKey = 'shift.templates.v1',
    int version = 2,
    ConfigurationSyncState state = ConfigurationSyncState.synchronized,
  }) => ConfigurationSyncMetadata(
    ownerNamespace: owner,
    scopeType: 'personal',
    scopeId: scope,
    configKey: configKey,
    payloadFormatVersion: 1,
    remoteVersion: version,
    state: state,
    confirmedPayloadDigest: 'confirmed-digest',
    pendingPayloadDigest: state == ConfigurationSyncState.synchronized
        ? null
        : 'pending-digest',
    lastRequestId: 'request-123',
    updatedAt: DateTime.utc(2026, 12, 15),
  );

  test('writes and reads back one complete metadata snapshot', () async {
    final store = SharedPreferencesConfigurationSyncMetadataStore();
    final value = metadata();
    await store.write(value);
    final result = await store.read(
      ownerNamespace: 'user-a',
      scopeType: 'personal',
      scopeId: 'user-a',
      configKey: 'shift.templates.v1',
    );
    expect(result?.remoteVersion, 2);
    expect(result?.confirmedPayloadDigest, 'confirmed-digest');
    expect(result?.state, ConfigurationSyncState.synchronized);
  });

  test('isolates metadata by owner, scope and configuration key', () async {
    final store = SharedPreferencesConfigurationSyncMetadataStore();
    await store.write(metadata());
    await store.write(metadata(
      owner: 'user-b',
      scope: 'user-b',
    ));
    await store.write(metadata(
      configKey: 'roster.template-catalog.v1',
    ));

    expect((await store.read(
      ownerNamespace: 'user-a',
      scopeType: 'personal',
      scopeId: 'user-a',
      configKey: 'shift.templates.v1',
    ))?.remoteVersion, 2);
    expect(await store.read(
      ownerNamespace: 'user-b',
      scopeType: 'personal',
      scopeId: 'user-a',
      configKey: 'shift.templates.v1',
    ), isNull);
    expect(await store.read(
      ownerNamespace: 'user-a',
      scopeType: 'personal',
      scopeId: 'user-a',
      configKey: 'missing',
    ), isNull);
  });

  test('retains pending, conflict and ambiguous-write states', () async {
    final store = SharedPreferencesConfigurationSyncMetadataStore();
    for (final state in [
      ConfigurationSyncState.pendingUpload,
      ConfigurationSyncState.conflict,
      ConfigurationSyncState.ambiguousWrite,
    ]) {
      await store.write(metadata(state: state));
      final result = await store.read(
        ownerNamespace: 'user-a',
        scopeType: 'personal',
        scopeId: 'user-a',
        configKey: 'shift.templates.v1',
      );
      expect(result?.state, state);
      expect(result?.hasPendingChanges, isTrue);
      expect(result?.pendingPayloadDigest, 'pending-digest');
    }
  });

  test('rejects incomplete identity instead of using a shared key', () async {
    final store = SharedPreferencesConfigurationSyncMetadataStore();
    await expectLater(
      store.read(
        ownerNamespace: ' ',
        scopeType: 'personal',
        scopeId: 'user-a',
        configKey: 'shift.templates.v1',
      ),
      throwsArgumentError,
    );
  });

  test('metadata JSON round-trips UTC timestamps and state', () {
    final original = metadata(state: ConfigurationSyncState.conflict);
    final decoded = ConfigurationSyncMetadata.decode(original.encode());
    expect(decoded.state, ConfigurationSyncState.conflict);
    expect(decoded.updatedAt, original.updatedAt);
    expect(decoded.hasPendingChanges, isTrue);
  });

  test('rejects unsupported or malformed metadata formats', () {
    expect(
      () => ConfigurationSyncMetadata.decode('{"formatVersion":99}'),
      throwsFormatException,
    );
  });
}

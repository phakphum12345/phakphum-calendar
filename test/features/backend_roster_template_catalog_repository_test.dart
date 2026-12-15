import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/features/configuration/domain/configuration_sync_metadata.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_sync_policy.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/infrastructure/backend_roster_template_catalog_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/infrastructure/shared_preferences_roster_template_catalog_repository.dart';

const owner = 'google-account-1';

RosterTemplateCatalog catalog({
  String id = 'layout-1',
  String title = 'Layout',
  RosterTemplateScopeType scopeType = RosterTemplateScopeType.personal,
  String scopeId = owner,
}) {
  final layout = RosterTemplateLayout(
    orientation: RosterGridOrientation.datesAcrossColumns,
    dateAxisOffsets: [0, 1],
    assignmentAxisOffsets: [0],
    shiftLabels: ['เช้า'],
  );
  final revision = RosterTemplateRevision(
    revision: 1,
    semanticFingerprint: 'semantic-$id',
    layout: layout,
    sourceFingerprint: 'source-$id',
    createdBy: owner,
    createdAt: DateTime.utc(2026, 12, 15),
  );
  return RosterTemplateCatalog([
    RosterTemplateRecord(
      id: id,
      title: title,
      scope: RosterTemplateScope(
        type: scopeType,
        scopeId: scopeId,
      ),
      revisions: [revision],
    ),
  ]);
}

Map<String, Object?> document({
  int version = 0,
  Object? payload,
  String scopeType = 'personal',
  String scopeId = 'server-user-9',
}) => {
  'scope_type': scopeType,
  'scope_id': scopeId,
  'config_key': BackendRosterTemplateCatalogRepository.configKey,
  'schema_version': 1,
  'version': version,
  'payload': payload,
};

http.Response response(Map<String, Object?> data, {int status = 200}) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), status);

class MemoryRosterTemplateCatalogRepository
    implements RosterTemplateCatalogRepository {
  MemoryRosterTemplateCatalogRepository(this.value);

  RosterTemplateCatalog value;

  @override
  Future<RosterTemplateCatalog> load() async => value;

  @override
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog catalog) async {
    value = catalog;
    return value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const codec = RosterTemplateCatalogCodec();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  BackendRosterTemplateCatalogRepository createRepository(
    MockClient client,
    MemoryRosterTemplateCatalogRepository local, {
    String? Function()? accountProvider,
    String scopeType = 'personal',
    String? scopeId,
  }) {
    return BackendRosterTemplateCatalogRepository(
      api: ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-id-token',
        httpClient: client,
      ),
      ownerNamespace: owner,
      ownerNamespaceProvider: accountProvider ?? () => owner,
      localRepository: local,
      scopeType: scopeType,
      scopeId: scopeId,
      metadataStore: SharedPreferencesConfigurationSyncMetadataStore(),
    );
  }

  test('adopts a remote catalog and persists it to the local account cache', () async {
    final remoteCatalog = catalog();
    final local = MemoryRosterTemplateCatalogRepository(
      RosterTemplateCatalog(const []),
    );
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      return response(document(
        version: 2,
        payload: jsonDecode(codec.encode(remoteCatalog)),
      ));
    });
    final repository = createRepository(client, local);

    final result = await repository.load();

    expect(result.templates.single.id, 'layout-1');
    expect(local.value.templates.single.id, 'layout-1');
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.remoteVersion, 2);
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    client.close();
  });

  test('stages existing local catalog without silently uploading it', () async {
    final localCatalog = catalog();
    final local = MemoryRosterTemplateCatalogRepository(localCatalog);
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') puts++;
      return response(document());
    });
    final repository = createRepository(client, local);

    final loaded = await repository.load();
    expect(loaded.templates.single.id, 'layout-1');
    final reloaded = await repository.load();
    expect(reloaded.templates.single.id, 'layout-1');
    final editedCatalog = catalog(title: 'Edited while awaiting migration');
    final saved = await repository.save(editedCatalog);

    expect(saved.templates.single.title, 'Edited while awaiting migration');
    expect(puts, 0);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.pendingUpload);
    expect(metadata?.confirmedPayloadDigest, isNull);
    expect(
      metadata?.pendingPayloadDigest,
      ConfigurationDocumentSyncPolicy().digest(
        jsonDecode(codec.encode(editedCatalog)) as Map<String, Object?>,
      ),
    );
    expect(metadata?.lastErrorCode, 'migration_approval_required');
    client.close();
  });

  test('requires explicit approval before first catalog migration', () async {
    final localCatalog = catalog();
    final local = MemoryRosterTemplateCatalogRepository(localCatalog);
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['expected_version'], 0);
        return response(document(version: 1, payload: body['payload']));
      }
      return response(document());
    });
    final repository = createRepository(client, local);

    await expectLater(
      repository.migrateLocalData(
        explicitlyApproved: false,
        expectedCatalog: localCatalog,
      ),
      throwsStateError,
    );
    expect(puts, 0);

    await repository.migrateLocalData(
      explicitlyApproved: true,
      expectedCatalog: localCatalog,
    );
    expect(puts, 1);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    expect(metadata?.remoteVersion, 1);
    client.close();
  });

  test('rejects roster migration if the reviewed catalog changes before approval', () async {
    final preview = catalog(title: 'Reviewed');
    final changed = catalog(title: 'Changed');
    final local = MemoryRosterTemplateCatalogRepository(preview);
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      fail('A stale migration preview must be rejected before network access.');
    });
    final repository = createRepository(client, local);
    await local.save(changed);

    await expectLater(
      repository.migrateLocalData(
        explicitlyApproved: true,
        expectedCatalog: preview,
      ),
      throwsStateError,
    );

    expect(requests, 0);
    client.close();
  });

  test('records a CAS conflict and preserves the pending catalog', () async {
    final remoteCatalog = catalog();
    final local = MemoryRosterTemplateCatalogRepository(
      RosterTemplateCatalog(const []),
    );
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        return http.Response(
          jsonEncode({'message': 'stale configuration'}),
          409,
        );
      }
      return response(document(
        version: 1,
        payload: jsonDecode(codec.encode(remoteCatalog)),
      ));
    });
    final repository = createRepository(client, local);
    await repository.load();

    await expectLater(
      repository.save(catalog(id: 'layout-2')),
      throwsA(isA<ConfigurationApiException>()),
    );

    expect(puts, 1);
    expect(local.value.templates.single.id, 'layout-2');
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.conflict);
    expect(metadata?.pendingPayloadDigest, isNotNull);
    client.close();
  });

  test('uses organization API route and isolates metadata by organization ID', () async {
    const organizationId = 'org-42';
    final remoteCatalog = catalog(
      scopeType: RosterTemplateScopeType.organization,
      scopeId: organizationId,
    );
    final local = MemoryRosterTemplateCatalogRepository(
      RosterTemplateCatalog(const []),
    );
    var getPath = '';
    final client = MockClient((request) async {
      getPath = request.url.path;
      expect(request.method, 'GET');
      return response(document(
        version: 2,
        payload: jsonDecode(codec.encode(remoteCatalog)),
        scopeType: 'organization',
        scopeId: organizationId,
      ));
    });
    final repository = createRepository(
      client,
      local,
      scopeType: 'organization',
      scopeId: organizationId,
    );

    final loaded = await repository.load();

    expect(getPath, contains('/organizations/$organizationId/configuration/'));
    expect(loaded.templates.single.scope.type, RosterTemplateScopeType.organization);
    expect(loaded.templates.single.scope.scopeId, organizationId);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'organization',
      scopeId: organizationId,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.remoteVersion, 2);
    client.close();
  });

  test('migrates organization catalog through organization CAS endpoint', () async {
    const organizationId = 'org-migrate';
    final localCatalog = catalog(
      scopeType: RosterTemplateScopeType.organization,
      scopeId: organizationId,
    );
    final local = MemoryRosterTemplateCatalogRepository(localCatalog);
    var getCount = 0;
    var putCount = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        getCount++;
        expect(request.url.path, contains('/organizations/$organizationId/configuration/'));
        return response(document(
          scopeType: 'organization',
          scopeId: organizationId,
        ));
      }
      putCount++;
      expect(request.method, 'PUT');
      expect(request.url.path, contains('/organizations/$organizationId/configuration/'));
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['expected_version'], 0);
      return response(document(
        version: 1,
        payload: body['payload'],
        scopeType: 'organization',
        scopeId: organizationId,
      ));
    });
    final repository = createRepository(
      client,
      local,
      scopeType: 'organization',
      scopeId: organizationId,
    );

    await repository.migrateLocalData(
      explicitlyApproved: true,
      expectedCatalog: localCatalog,
    );

    expect(getCount, 1);
    expect(putCount, 1);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'organization',
      scopeId: organizationId,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    expect(metadata?.remoteVersion, 1);
    client.close();
  });

  test('explicit remote resolution adopts server catalog after a conflict', () async {
    final initial = catalog(title: 'Initial');
    final remote = catalog(title: 'Remote');
    final local = MemoryRosterTemplateCatalogRepository(RosterTemplateCatalog(const []));
    var gets = 0;
    final client = MockClient((request) async {
      gets++;
      return response(document(
        version: gets == 1 ? 1 : 2,
        payload: jsonDecode(codec.encode(gets == 1 ? initial : remote)),
      ));
    });
    final repository = createRepository(client, local);
    await repository.load();
    await expectLater(
      repository.save(catalog(title: 'Local')),
      throwsStateError,
    );

    final loaded = await repository.load();
    expect(loaded.templates.single.title, 'Local');
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.conflict);

    await repository.resolveConflict(useRemote: true);
    expect(local.value.templates.single.title, 'Remote');
    final resolved = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(resolved?.state, ConfigurationSyncState.synchronized);
    client.close();
  });

  test('ambiguous roster catalog write is recovered with GET and never retried', () async {
    final localCatalog = catalog(title: 'Local');
    final remoteCatalog = catalog(title: 'Remote');
    final local = MemoryRosterTemplateCatalogRepository(remoteCatalog);
    var gets = 0;
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        throw const SocketException('connection lost after request');
      }
      gets++;
      if (gets <= 3) {
        return response(document(
          version: 1,
          payload: jsonDecode(codec.encode(remoteCatalog)),
        ));
      }
      return response(document(
        version: 2,
        payload: jsonDecode(codec.encode(localCatalog)),
      ));
    });
    final repository = createRepository(client, local);
    await repository.load();
    await local.save(localCatalog);
    try {
      await repository.save(localCatalog);
    } on ConfigurationApiException {
      // The write may have reached the server; recover by GET only.
    } on Object {
      // A transport exception is expected and must remain ambiguous.
    }
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.ambiguousWrite);

    // Ordinary reload preserves the uncertain write until explicit recovery.
    await repository.load();
    final afterReload = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(afterReload?.state, ConfigurationSyncState.ambiguousWrite);

    final recovered = await repository.recoverAmbiguousWrite();

    expect(recovered, isTrue);
    expect(puts, 1);
    final resolved = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(resolved?.state, ConfigurationSyncState.synchronized);
    client.close();
  });

  test('does not expose cached organization catalog after membership is revoked', () async {
    const organizationId = 'org-revoked';
    final localCatalog = catalog(
      scopeType: RosterTemplateScopeType.organization,
      scopeId: organizationId,
    );
    final local = MemoryRosterTemplateCatalogRepository(localCatalog);
    final client = MockClient((request) async => http.Response(
      jsonEncode({'message': 'organization membership is required'}),
      403,
    ));
    final repository = createRepository(
      client,
      local,
      scopeType: 'organization',
      scopeId: organizationId,
    );

    await expectLater(
      repository.load(),
      throwsA(isA<ConfigurationApiException>()),
    );
    expect(local.value.templates.single.scope.scopeId, organizationId);
    expect(await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'organization',
      scopeId: organizationId,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    ), isNull);
    client.close();
  });

  test('rejects account changes before adopting a remote catalog', () async {
    var currentOwner = owner;
    final local = MemoryRosterTemplateCatalogRepository(
      RosterTemplateCatalog(const []),
    );
    final client = MockClient((request) async {
      currentOwner = 'google-account-2';
      return response(document(
        version: 1,
        payload: jsonDecode(codec.encode(catalog())),
      ));
    });
    final repository = createRepository(
      client,
      local,
      accountProvider: () => currentOwner,
    );

    await expectLater(repository.load(), throwsStateError);
    expect(local.value.templates, isEmpty);
    expect(await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    ), isNull);
    client.close();
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/features/configuration/domain/configuration_sync_metadata.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/infrastructure/backend_roster_template_catalog_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/infrastructure/shared_preferences_roster_template_catalog_repository.dart';

const owner = 'google-account-1';

RosterTemplateCatalog catalog({String id = 'layout-1', String title = 'Layout'}) {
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
      scope: const RosterTemplateScope(
        type: RosterTemplateScopeType.personal,
        scopeId: owner,
      ),
      revisions: [revision],
    ),
  ]);
}

Map<String, Object?> document({int version = 0, Object? payload}) => {
  'scope_type': 'personal',
  'scope_id': 'server-user-9',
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
    final saved = await repository.save(reloaded);

    expect(saved.templates.single.id, 'layout-1');
    expect(puts, 0);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendRosterTemplateCatalogRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.pendingUpload);
    expect(metadata?.confirmedPayloadDigest, isNull);
    expect(metadata?.pendingPayloadDigest, isNotNull);
    expect(metadata?.lastErrorCode, 'migration_approval_required');
    client.close();
  });

  test('requires explicit approval before first catalog migration', () async {
    final local = MemoryRosterTemplateCatalogRepository(catalog());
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
      repository.migrateLocalData(explicitlyApproved: false),
      throwsStateError,
    );
    expect(puts, 0);

    await repository.migrateLocalData(explicitlyApproved: true);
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

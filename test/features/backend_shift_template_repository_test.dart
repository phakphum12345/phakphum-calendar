import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/repositories/shift_template_repository.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/configuration/domain/configuration_sync_metadata.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/shared_preferences_configuration_sync_metadata_store.dart';
import 'package:phakphum_calendar/features/shift_templates/infrastructure/backend_shift_template_repository.dart';
import 'package:phakphum_calendar/features/shift_templates/infrastructure/shift_template_json_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const owner = 'google-account-1';
  const cachePrefix = 'shift_tools.shift_templates.account.v1.';
  const codec = ShiftTemplateJsonCodec();

  ShiftTemplate sample({String id = 'custom-1', String code = 'X'}) =>
      ShiftTemplate(
        id: id,
        code: code,
        name: 'Custom shift',
        shortName: code,
        startTime: const Duration(hours: 7),
        endTime: const Duration(hours: 15),
        color: 0xFF123456,
        workingHours: 8,
        rate: 1250,
      );

  Map<String, Object?> document({
    int version = 0,
    Object? payload,
  }) => {
    'scope_type': 'personal',
    'scope_id': 'server-user-9',
    'config_key': BackendShiftTemplateRepository.configKey,
    'schema_version': 1,
    'version': version,
    'payload': payload,
  };

  http.Response response(Map<String, Object?> data, {int status = 200}) =>
      http.Response.bytes(utf8.encode(jsonEncode({'data': data})), status);

  BackendShiftTemplateRepository repository(
    MockClient httpClient, {
    String? Function()? accountProvider,
    ShiftTemplateRepository? legacyRepository,
  }) {
    final api = ConfigurationDocumentApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: httpClient,
    );
    return BackendShiftTemplateRepository(
      api: api,
      ownerNamespaceProvider: accountProvider ?? () => owner,
      legacyRepository: legacyRepository,
      metadataStore: SharedPreferencesConfigurationSyncMetadataStore(),
    );
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('adopts a remote document into an account-scoped offline cache', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      return response(document(
        version: 2,
        payload: jsonDecode(codec.encode([sample()])),
      ));
    });
    final repo = repository(client);

    final result = await repo.findAll(activeOnly: false);

    expect(result, isA<Success<List<ShiftTemplate>>>());
    expect((result as Success<List<ShiftTemplate>>).value.single.code, 'X');
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.remoteVersion, 2);
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    client.close();
  });

  test('preserves local data and stages migration without an automatic PUT', () async {
    final local = [sample()];
    final key = '$cachePrefix${sha256.convert(utf8.encode(owner))}';
    SharedPreferences.setMockInitialValues({
      key: codec.encode(local),
    });
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') puts++;
      return response(document());
    });
    final repo = repository(client);

    final result = await repo.findAll(activeOnly: false);

    expect(result, isA<Success<List<ShiftTemplate>>>());
    expect((result as Success<List<ShiftTemplate>>).value.single.id, 'custom-1');
    expect(puts, 0);

    // Reloading must not erase the explicit-migration approval requirement.
    final reloaded = await repo.findAll(activeOnly: false);
    expect(reloaded, isA<Success<List<ShiftTemplate>>>());
    expect(puts, 0);

    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.pendingUpload);
    expect(metadata?.confirmedPayloadDigest, isNull);
    expect(metadata?.pendingPayloadDigest, isNotNull);
    expect(metadata?.lastErrorCode, 'migration_approval_required');

    // An ordinary edit while the legacy snapshot awaits approval stays local.
    final saveResult = await repo.save(sample(id: 'custom-2', code: 'Y'));
    expect(saveResult, isA<Success<ShiftTemplate>>());
    expect(puts, 0);
    final staged = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(staged?.confirmedPayloadDigest, isNull);
    expect(staged?.pendingPayloadDigest, isNotNull);
    expect(staged?.lastErrorCode, 'migration_approval_required');
    client.close();
  });

  test('rejects shift migration if the reviewed snapshot changes before approval', () async {
    final localKey = '$cachePrefix${sha256.convert(utf8.encode(owner))}';
    SharedPreferences.setMockInitialValues({
      localKey: codec.encode([sample(id: 'reviewed', code: 'R')]),
    });
    final client = MockClient((request) async {
      fail('A stale migration preview must be rejected before network access.');
    });
    final repo = repository(
      client,
      legacyRepository: _MemoryShiftTemplateRepository(const []),
    );
    final candidate = await repo.loadMigrationCandidate();
    final reviewed = (candidate as Success<List<ShiftTemplate>>).value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      localKey,
      codec.encode([sample(id: 'changed', code: 'C')]),
    );

    final result = await repo.migrateLocalData(
      explicitlyApproved: true,
      expectedTemplates: reviewed,
    );

    expect(result, isA<Failure<void>>());
    client.close();
  });

  test('fails closed when account cache and legacy snapshot differ', () async {
    final localKey = '$cachePrefix${sha256.convert(utf8.encode(owner))}';
    SharedPreferences.setMockInitialValues({
      localKey: codec.encode([sample(id: 'account-local', code: 'A')]),
    });
    final client = MockClient((request) async => response(document()));
    final repo = repository(
      client,
      legacyRepository: _MemoryShiftTemplateRepository([
        sample(id: 'legacy-local', code: 'L'),
      ]),
    );

    final candidate = await repo.loadMigrationCandidate();

    expect(candidate, isA<Failure<List<ShiftTemplate>>>());
    expect((candidate as Failure<List<ShiftTemplate>>).message, contains('ไม่ตรงกัน'));
    client.close();
  });

  test('requires explicit approval before migrating the local snapshot', () async {
    final local = [sample()];
    final key = '$cachePrefix${sha256.convert(utf8.encode(owner))}';
    SharedPreferences.setMockInitialValues({key: codec.encode(local)});
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['expected_version'], 0);
        return response(document(
          version: 1,
          payload: body['payload'],
        ));
      }
      return response(document());
    });
    final repo = repository(
      client,
      legacyRepository: _MemoryShiftTemplateRepository(const []),
    );

    final denied = await repo.migrateLocalData(
      explicitlyApproved: false,
      expectedTemplates: local,
    );
    expect(denied, isA<Failure<void>>());
    expect(puts, 0);

    final approved = await repo.migrateLocalData(
      explicitlyApproved: true,
      expectedTemplates: local,
    );
    expect(approved, isA<Success<void>>());
    expect(puts, 1);
    final candidate = await repo.loadMigrationCandidate();
    expect(candidate, isA<Success<List<ShiftTemplate>>>());
    expect((candidate as Success<List<ShiftTemplate>>).value, isEmpty);
    client.close();
  });

  test('creates a new remote document using expected version zero after an empty read', () async {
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
    final repo = repository(client);
    expect(await repo.findAll(activeOnly: false), isA<Success<List<ShiftTemplate>>>());

    final saved = await repo.save(sample());
    expect(saved, isA<Success<ShiftTemplate>>());
    expect(puts, 1);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.remoteVersion, 1);
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    client.close();
  });

  test('keeps pending data and never retries a compare-and-swap conflict', () async {
    var puts = 0;
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        return http.Response(
          jsonEncode({'message': 'stale configuration'}),
          409,
        );
      }
      return response(document(version: 1, payload: jsonDecode(codec.encode([sample(id: 'remote')]))));
    });
    final repo = repository(client);
    await repo.findAll(activeOnly: false);
    final result = await repo.save(sample(id: 'local', code: 'Y'));
    expect(result, isA<Failure<ShiftTemplate>>());
    expect(puts, 1);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.conflict);
    expect(metadata?.pendingPayloadDigest, isNotNull);
    client.close();
  });

  test('explicit use-remote resolution adopts the latest server snapshot', () async {
    var puts = 0;
    var gets = 0;
    final remoteValues = [sample(id: 'remote', code: 'R')];
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        return http.Response(
          jsonEncode({'message': 'stale configuration'}),
          409,
        );
      }
      gets++;
      return response(document(
        version: 1,
        payload: jsonDecode(codec.encode(remoteValues)),
      ));
    });
    final repo = repository(client);
    await repo.findAll(activeOnly: false);
    final failed = await repo.save(sample(id: 'local', code: 'L'));
    expect(failed, isA<Failure<ShiftTemplate>>());

    final resolved = await repo.resolveConflict(useRemote: true);
    expect(resolved, isA<Success<void>>());
    final loaded = await repo.findAll(activeOnly: false);

    expect((loaded as Success<List<ShiftTemplate>>).value.single.id, 'remote');
    expect(puts, 1);
    expect(gets, greaterThanOrEqualTo(3));
    client.close();
  });

  test('explicit keep-local resolution performs one fresh CAS write', () async {
    var puts = 0;
    final local = sample(id: 'local', code: 'L');
    final remote = [sample(id: 'remote', code: 'R')];
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        if (puts == 1) {
          return http.Response(
            jsonEncode({'message': 'stale configuration'}),
            409,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['expected_version'], 1);
        return response(document(version: 2, payload: body['payload']));
      }
      return response(document(
        version: 1,
        payload: jsonDecode(codec.encode(remote)),
      ));
    });
    final repo = repository(client);
    await repo.findAll(activeOnly: false);
    final failed = await repo.save(local);
    expect(failed, isA<Failure<ShiftTemplate>>());

    final resolved = await repo.resolveConflict(useRemote: false);

    expect(resolved, isA<Success<void>>());
    expect(puts, 2);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    expect(metadata?.remoteVersion, 2);
    client.close();
  });

  test('ambiguous write recovery reads server and never sends a second PUT', () async {
    var puts = 0;
    var gets = 0;
    final local = sample(id: 'local', code: 'L');
    final remote = [sample(id: 'remote', code: 'R')];
    final client = MockClient((request) async {
      if (request.method == 'PUT') {
        puts++;
        throw const SocketException('connection lost after request');
      }
      gets++;
      if (gets <= 2) {
        return response(document(
          version: 1,
          payload: jsonDecode(codec.encode(remote)),
        ));
      }
      return response(document(
        version: 2,
        payload: jsonDecode(codec.encode([...remote, local])),
      ));
    });
    final repo = repository(client);
    await repo.findAll(activeOnly: false);
    final failed = await repo.save(local);
    expect(failed, isA<Failure<ShiftTemplate>>());
    final pending = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(pending?.state, ConfigurationSyncState.ambiguousWrite);

    // A routine reload must not downgrade an ambiguous write to pending upload.
    await repo.findAll(activeOnly: false);
    final afterReload = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(afterReload?.state, ConfigurationSyncState.ambiguousWrite);

    final recovered = await repo.recoverAmbiguousWrite();

    expect(recovered, isA<Success<void>>());
    expect(puts, 1);
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    expect(metadata?.remoteVersion, 2);
    client.close();
  });

  test('restores a selected immutable revision as a new CAS revision', () async {
    final olderPayload = jsonDecode(codec.encode([sample(id: 'old', code: 'O')])) as Map<String, Object?>;
    final currentPayload = jsonDecode(codec.encode([sample(id: 'current', code: 'C')])) as Map<String, Object?>;
    var remoteVersion = 2;
    Map<String, Object?> remotePayload = currentPayload;
    var writes = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path.endsWith('/revisions')) {
        return http.Response.bytes(utf8.encode(jsonEncode({'data': [
          {
            'version': 1,
            'schema_version': 1,
            'payload': olderPayload,
            'previous_payload': null,
            'actor_user_id': 'owner-17',
            'created_at': '2026-12-01T10:00:00Z',
            'effective_from': '2026-12-01',
            'effective_to': null,
          },
          {
            'version': 2,
            'schema_version': 1,
            'payload': currentPayload,
            'previous_payload': olderPayload,
            'actor_user_id': 'owner-18',
            'created_at': '2026-12-02T10:00:00Z',
            'effective_from': '2026-12-02',
            'effective_to': null,
          },
        ]})), 200, headers: {'content-type': 'application/json'});
      }
      if (request.method == 'GET') {
        return response(document(version: remoteVersion, payload: remotePayload));
      }
      if (request.method == 'PUT') {
        writes++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['expected_version'], 2);
        expect(body['payload'], olderPayload);
        expect(body['effective_from'], '2026-12-01');
        remoteVersion = 3;
        remotePayload = Map<String, Object?>.from(body['payload'] as Map);
        return response(document(version: remoteVersion, payload: remotePayload));
      }
      return http.Response('', 404);
    });
    final repo = repository(client);

    final declined = await repo.restoreRevision(version: 1, explicitlyApproved: false);
    expect(declined, isA<Failure<void>>());
    expect(writes, 0);

    final revisions = await repo.loadRevisionHistory();
    expect(revisions, isA<Success<List<ConfigurationDocumentRevision>>>());
    final history = (revisions as Success<List<ConfigurationDocumentRevision>>).value;
    expect(history.first.actorUserId, 'owner-17');

    final restored = await repo.restoreRevision(version: 1, explicitlyApproved: true);
    expect(restored, isA<Success<void>>());
    expect(writes, 1);
    expect(remoteVersion, 3);
    expect(codec.decode(jsonEncode(remotePayload)).single.id, 'old');

    final cacheKey = '$cachePrefix${sha256.convert(utf8.encode(owner))}';
    final cached = (await SharedPreferences.getInstance()).getString(cacheKey)!;
    expect(codec.decode(cached).single.id, 'old');
    final metadata = await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    );
    expect(metadata?.remoteVersion, 3);
    expect(metadata?.state, ConfigurationSyncState.synchronized);
    client.close();
  });

  test('discards an in-flight result when the authenticated account changes', () async {
    var currentOwner = owner;
    final client = MockClient((request) async {
      currentOwner = 'google-account-2';
      return response(document(version: 1, payload: jsonDecode(codec.encode([sample()]))));
    });
    final repo = repository(client, accountProvider: () => currentOwner);

    final result = await repo.findAll(activeOnly: false);
    expect(result, isA<Failure<List<ShiftTemplate>>>());
    expect(await SharedPreferencesConfigurationSyncMetadataStore().read(
      ownerNamespace: owner,
      scopeType: 'personal',
      scopeId: owner,
      configKey: BackendShiftTemplateRepository.configKey,
    ), isNull);
    client.close();
  });
}


class _MemoryShiftTemplateRepository implements ShiftTemplateRepository {
  _MemoryShiftTemplateRepository(List<ShiftTemplate> values)
      : _values = List<ShiftTemplate>.of(values);

  List<ShiftTemplate> _values;

  @override
  Future<Result<List<ShiftTemplate>>> findAll({bool activeOnly = true}) async =>
      Success(List.unmodifiable(_values.where((item) => !activeOnly || item.active)));

  @override
  Future<Result<ShiftTemplate?>> findById(String id) async =>
      Success(_values.where((item) => item.id == id).firstOrNull);

  @override
  Future<Result<ShiftTemplate>> save(ShiftTemplate template) async {
    final index = _values.indexWhere((item) => item.id == template.id);
    if (index < 0) { _values.add(template); } else { _values[index] = template; }
    return Success(template);
  }

  @override
  Future<Result<void>> delete(String id) async {
    _values = _values.where((item) => item.id != id).toList();
    return const Success<void>(null);
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';

void main() {
  group('ConfigurationDocumentApiClient', () {
    Map<String, Object?> document({
      String scope = 'personal',
      String scopeId = '7',
      String key = 'roster.shift-labels',
      int version = 1,
      Object? payload = const {'labels': [{'source': 'P4 เช้า'}]},
    }) => {
      'id': 'config-1',
      'scope_type': scope,
      'scope_id': scopeId,
      'config_key': key,
      'schema_version': 2,
      'version': version,
      'payload': payload,
      'effective_from': '2026-12-01',
      'effective_to': null,
    };

    test('reads personal configuration and parses immutable snapshot', () async {
      late http.Request request;
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test/',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((value) async {
          request = value;
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': document()})),
            200,
          );
        }),
      );

      final result = await client.personal('roster.shift-labels');

      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/configuration/roster.shift-labels');
      expect(request.headers['authorization'], 'Bearer google-token');
      expect(request.headers['x-request-id'], isNotEmpty);
      expect(result.version, 1);
      expect(result.payload!['labels'], isA<List>());
      expect(() => result.payload!['new'] = true, throwsUnsupportedError);
      client.close();
    });

    test('writes with expected version, schema and effective dates', () async {
      late http.Request request;
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((value) async {
          request = value;
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': document(version: 2)})),
            200,
          );
        }),
      );

      final result = await client.savePersonal(
        configKey: 'roster.shift-labels',
        expectedVersion: 1,
        schemaVersion: 2,
        effectiveFrom: '2026-12-01',
        payload: {'labels': [{'source': 'P4 เช้า', 'shift_type': 'morning'}]},
      );
      final body = jsonDecode(request.body) as Map<String, dynamic>;

      expect(request.method, 'PUT');
      expect(request.url.path, '/api/v1/configuration/roster.shift-labels');
      expect(body['expected_version'], 1);
      expect(body['schema_version'], 2);
      expect(body['effective_from'], '2026-12-01');
      expect(body['payload']['labels'][0]['source'], 'P4 เช้า');
      expect(result.version, 2);
      client.close();
    });

    test('isolates organization paths and reads append-only revisions', () async {
      final requests = <http.Request>[];
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/revisions')) {
            return http.Response(jsonEncode({'data': [{
              'version': 2,
              'schema_version': 2,
              'payload': {'labels': ['new']},
              'previous_payload': {'labels': ['old']},
              'actor_user_id': '7',
              'created_at': '2026-12-14T12:00:00Z',
              'effective_from': null,
              'effective_to': null,
            }]}), 200);
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': document(
              scope: 'organization',
              scopeId: 'org-1',
            )})),
            200,
          );
        }),
      );

      final org = await client.organization(
        organizationId: 'org-1',
        configKey: 'roster.shift-labels',
      );
      final revisions = await client.organizationRevisions(
        organizationId: 'org-1',
        configKey: 'roster.shift-labels',
      );

      expect(requests[0].url.path,
        '/api/v1/organizations/org-1/configuration/roster.shift-labels');
      expect(requests[1].url.path,
        '/api/v1/organizations/org-1/configuration/roster.shift-labels/revisions');
      expect(org.scopeType, 'organization');
      expect(revisions.single.version, 2);
      expect(revisions.single.previousPayload!['labels'], ['old']);
      client.close();
    });

    test('surfaces compare-and-swap conflicts without retrying', () async {
      var calls = 0;
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((_) async {
          calls++;
          return http.Response(jsonEncode({
            'message': 'The configuration changed. Reload it before saving.',
          }), 409, headers: {'x-request-id': 'config-conflict-1'});
        }),
      );

      await expectLater(
        client.savePersonal(
          configKey: 'roster.shift-labels',
          expectedVersion: 1,
          payload: {'labels': []},
        ),
        throwsA(isA<ConfigurationApiException>()
          .having((error) => error.statusCode, 'statusCode', 409)
          .having((error) => error.requestId, 'requestId', 'config-conflict-1')),
      );
      expect(calls, 1);
      client.close();
    });

    test('does not retry an ambiguous transport failure', () async {
      var calls = 0;
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((_) async {
          calls++;
          throw http.ClientException('connection lost');
        }),
      );

      await expectLater(
        client.savePersonal(
          configKey: 'roster.shift-labels',
          expectedVersion: 0,
          payload: {'labels': []},
        ),
        throwsA(isA<ConfigurationApiException>()
          .having((error) => error.code, 'code', 'network_error')
          .having((error) => error.requestId, 'requestId', isNotEmpty)),
      );
      expect(calls, 1);
      client.close();
    });

    test('rejects invalid keys and schema versions before network access', () async {
      final client = ConfigurationDocumentApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'token',
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );

      await expectLater(client.personal('../unsafe'), throwsArgumentError);
      await expectLater(
        client.savePersonal(
          configKey: 'valid.key',
          expectedVersion: 0,
          schemaVersion: 0,
          payload: const {},
        ),
        throwsArgumentError,
      );
      client.close();
    });

    test('requires HTTPS except for loopback development', () {
      expect(() => ConfigurationDocumentApiClient(
        baseUrl: 'http://calendar.example.test',
        idTokenProvider: () async => 'token',
      ), throwsArgumentError);
      final local = ConfigurationDocumentApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        idTokenProvider: () async => 'token',
      );
      expect(local.isConfigured, isTrue);
      local.close();
    });
  });
}

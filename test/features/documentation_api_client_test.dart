import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/documentation/infrastructure/documentation_api_client.dart';

void main() {
  group('DocumentationApiClient', () {
    test('lists documents in the selected organization scope', () async {
      late http.Request captured;
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({
            'data': [
              {'id': 'doc-1', 'title': 'Policy', 'filename': 'policy.md'},
            ],
            'meta': {'total': 1},
          }), 200);
        }),
      );

      final documents = await client.documents(
        scope: 'organization',
        organizationId: 'org-1',
        folderPath: 'policies',
        query: 'leave',
      );

      expect(captured.method, 'GET');
      expect(captured.url.path, '/api/v1/documentation');
      expect(captured.url.queryParameters, {
        'scope': 'organization',
        'organization_id': 'org-1',
        'folder_path': 'policies',
        'q': 'leave',
      });
      expect(captured.headers['authorization'], 'Bearer google-token');
      expect(captured.headers['x-request-id'], isNotEmpty);
      expect(documents.single['filename'], 'policy.md');
      client.close();
    });

    test('creates Markdown using authenticated identity and idempotency key', () async {
      late Map<String, dynamic> payload;
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test/',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          payload = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({
            'data': {
              'id': 'doc-1',
              'revision': 'v1:abc',
              'content': payload['content'],
            },
          }), 201);
        }),
      );

      final created = await client.create(
        title: 'Guide',
        filename: 'guide.md',
        content: '# Guide',
        folderPath: 'manuals',
      );

      expect(payload['scope'], 'personal');
      expect(payload['title'], 'Guide');
      expect(payload['filename'], 'guide.md');
      expect(payload['folder_path'], 'manuals');
      expect(payload['idempotency_key'], isNotEmpty);
      expect(created['content'], '# Guide');
      client.close();
    });

    test('surfaces stale revision conflicts as typed API exceptions', () async {
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((_) async => http.Response(jsonEncode({
          'error': {
            'code': 'documentation_revision_conflict',
            'message': 'The document changed.',
          },
          'current_revision': 'v2:abc',
        }), 409, headers: {'x-request-id': 'req-1'})),
      );

      await expectLater(
        client.update(
          id: 'doc-1',
          expectedRevision: 'v1:old',
          content: 'stale',
        ),
        throwsA(
          isA<DocumentationApiException>()
              .having((error) => error.statusCode, 'statusCode', 409)
              .having((error) => error.code, 'code', 'documentation_revision_conflict')
              .having((error) => error.requestId, 'requestId', 'req-1'),
        ),
      );
      client.close();
    });

    test('loads scoped document activity without requesting document content', () async {
      late http.Request captured;
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({
            'data': [
              {
                'id': 'event-1',
                'action': 'updated',
                'actor_user_id': 7,
                'metadata': {'revision_number': 2},
              },
            ],
            'meta': {'total': 1},
          }), 200);
        }),
      );

      final events = await client.activity('doc-1');

      expect(captured.method, 'GET');
      expect(captured.url.path, '/api/v1/documentation/doc-1/activity');
      expect(captured.url.queryParameters, isEmpty);
      expect(events.single['action'], 'updated');
      expect(events.single['metadata']['revision_number'], 2);
      client.close();
    });

    test('rejects non-HTTPS API URLs except loopback development', () {
      expect(
        () => DocumentationApiClient(
          baseUrl: 'http://calendar.example.test',
          idTokenProvider: () async => 'token',
        ),
        throwsArgumentError,
      );
      final local = DocumentationApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        idTokenProvider: () async => 'token',
      );
      expect(local.isConfigured, isTrue);
      local.close();
    });

    test('fails explicitly when the backend URL is not configured', () async {
      final client = DocumentationApiClient(
        baseUrl: '',
        idTokenProvider: () async => 'token',
      );
      await expectLater(
        client.documents(),
        throwsA(
          isA<DocumentationApiException>()
              .having((error) => error.code, 'code', 'api_not_configured'),
        ),
      );
      client.close();
    });
  });
}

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
        }), 409, headers: {'x-request-id': 'request-1234'})),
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
              .having((error) => error.requestId, 'requestId', 'request-1234')
              .having(
                (error) => error.details,
                'details',
                {'current_revision': 'v2:abc'},
              ),
        ),
      );
      client.close();
    });

    test('falls back to the locally generated request ID when the server omits one', () async {
      String? requestId;
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          requestId = request.headers['x-request-id'];
          return http.Response(jsonEncode({
            'error': {
              'code': 'revision_conflict',
              'message': 'The document changed.',
            },
          }), 409);
        }),
      );

      await expectLater(
        client.update(
          id: 'doc-1',
          expectedRevision: 'v1:old',
          content: 'stale',
        ),
        throwsA(
          predicate(
            (error) =>
                error is DocumentationApiException &&
                error.requestId == requestId,
          ),
        ),
      );
      expect(requestId, isNotNull);
      client.close();
    });

    test('uses a valid response-body request ID when the header is invalid', () async {
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((_) async => http.Response(
          jsonEncode({
            'request_id': 'body-document-request-123',
            'error': {
              'code': 'documentation_revision_conflict',
              'message': 'The document changed.',
            },
          }),
          409,
          headers: {'x-request-id': 'invalid request id'},
        )),
      );

      await expectLater(
        client.update(
          id: 'doc-1',
          expectedRevision: 'v1:old',
          content: 'stale',
        ),
        throwsA(
          isA<DocumentationApiException>()
              .having((error) => error.requestId, 'requestId', 'body-document-request-123')
              .having((error) => error.code, 'code', 'documentation_revision_conflict'),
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

    test('lists folders, reads a tree, and sends versioned folder mutations', () async {
      final requests = <http.Request>[];
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/documentation/folders') && request.method == 'GET') {
            return http.Response(jsonEncode({
              'data': [
                {'id': 'folder-1', 'name': 'policies', 'path': 'policies', 'version': 1},
              ],
              'meta': {'total': 1},
            }), 200);
          }
          if (request.url.path.endsWith('/documentation/tree')) {
            return http.Response(jsonEncode({
              'data': {
                'parent': {'id': 'folder-1', 'name': 'policies', 'path': 'policies'},
                'folders': [],
                'documents': [
                  {'id': 'doc-1', 'filename': 'guide.md'},
                ],
              },
              'meta': {'total': 1},
            }), 200);
          }
          if (request.method == 'POST') {
            return http.Response(jsonEncode({
              'data': {'id': 'folder-2', 'name': 'archive', 'path': 'policies/archive', 'version': 1},
            }), 201);
          }
          if (request.method == 'PATCH') {
            return http.Response(jsonEncode({
              'data': {'id': 'folder-2', 'name': 'archive-2026', 'path': 'policies/archive-2026', 'version': 2},
            }), 200);
          }
          if (request.method == 'DELETE') {
            return http.Response(jsonEncode({'data': {'id': 'folder-2', 'state': 'deleted'}}), 200);
          }
          return http.Response(jsonEncode({
            'data': [
              {'id': 1, 'action': 'created'},
            ],
          }), 200);
        }),
      );

      final folders = await client.folders(scope: 'organization', organizationId: 'org-1');
      final tree = await client.folderTree(
        scope: 'organization',
        organizationId: 'org-1',
        parentId: 'folder-1',
        query: 'guide',
      );
      final created = await client.createFolder(
        name: 'archive',
        parentId: 'folder-1',
        scope: 'organization',
        organizationId: 'org-1',
      );
      final updated = await client.updateFolder(
        id: 'folder-2',
        expectedVersion: 1,
        name: 'archive-2026',
        parentId: 'folder-1',
      );
      await client.deleteFolder(id: 'folder-2', expectedVersion: 2);
      final events = await client.folderActivity('folder-2');

      expect(folders.single['id'], 'folder-1');
      expect(tree['documents'][0]['filename'], 'guide.md');
      expect(created['id'], 'folder-2');
      expect(updated['version'], 2);
      expect(events.single['action'], 'created');
      expect(requests[0].url.path, '/api/v1/documentation/folders');
      expect(requests[0].url.queryParameters['organization_id'], 'org-1');
      expect(requests[1].url.queryParameters['parent_id'], 'folder-1');
      expect(requests[2].method, 'POST');
      expect((jsonDecode(requests[2].body) as Map)['idempotency_key'], isNotEmpty);
      expect(requests[3].method, 'PATCH');
      expect((jsonDecode(requests[3].body) as Map)['expected_version'], 1);
      expect(requests[4].method, 'DELETE');
      expect((jsonDecode(requests[4].body) as Map)['expected_version'], 2);
      client.close();
    });

    test('exports and restores a documentation backup envelope', () async {
      final requests = <http.Request>[];
      final backup = {
        'manifest': {
          'format': 'phakphum.documentation.backup',
          'schema_version': 1,
          'scope': 'personal',
          'scope_owner_key': 'user:7',
          'payload_sha256': List.filled(64, 'a').join(),
        },
        'payload': {
          'folders': [],
          'documents': [],
          'revisions': [],
          'document_audit_events': [],
          'folder_audit_events': [],
        },
      };
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.method == 'GET') {
            return http.Response(jsonEncode({'data': backup}), 200);
          }
          return http.Response(jsonEncode({
            'data': {
              'status': 'restored',
              'payload_sha256': List.filled(64, 'a').join(),
              'counts': {'inserted': {}, 'skipped': {}},
            },
          }), 200);
        }),
      );

      final exported = await client.exportBackup(
        scope: 'organization',
        organizationId: 'org-1',
      );
      final restored = await client.restoreBackup(backup: exported);

      expect(exported['manifest']['format'], 'phakphum.documentation.backup');
      expect(restored['status'], 'restored');
      expect(requests.first.url.path, '/api/v1/documentation/backup/export');
      expect(requests.first.url.queryParameters['organization_id'], 'org-1');
      expect(requests.last.url.path, '/api/v1/documentation/backup/restore');
      expect(requests.last.method, 'POST');
      expect((jsonDecode(requests.last.body) as Map)['idempotency_key'], isNotEmpty);
      client.close();
    });

    test('previews a documentation backup before sending the restore request', () async {
      late http.Request captured;
      final manifest = <String, dynamic>{
        'format': 'phakphum.documentation.backup',
        'schema_version': 1,
        'payload_sha256': List.filled(64, 'b').join(),
      };
      final backup = <String, dynamic>{
        'manifest': manifest,
        'payload': {
          'folders': [],
          'documents': [],
          'revisions': [],
          'document_audit_events': [],
          'folder_audit_events': [],
        },
      };
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({
            'data': {
              'status': 'preview',
              'payload_sha256': List.filled(64, 'b').join(),
              'counts': {
                'inserted': {'documents': 2},
                'skipped': {'documents': 1},
              },
            },
          }), 200);
        }),
      );

      final preview = await client.previewBackup(backup: backup);

      expect(captured.method, 'POST');
      expect(captured.url.path, '/api/v1/documentation/backup/preview');
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['manifest'], backup['manifest']);
      expect(body['payload'], backup['payload']);
      expect(body['idempotency_key'], isNotEmpty);
      expect(preview['status'], 'preview');
      expect(preview['payload_sha256'], manifest['payload_sha256']);
      expect(preview['counts']['inserted']['documents'], 2);
      expect(preview['counts']['skipped']['documents'], 1);
      client.close();
    });

    test('preserves request ID on an ambiguous transport failure without retrying', () async {
      var requestCount = 0;
      String? sentRequestId;
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          requestCount++;
          sentRequestId = request.headers['x-request-id'];
          throw http.ClientException('connection closed');
        }),
      );

      await expectLater(
        client.create(
          title: 'Guide',
          filename: 'guide.md',
          content: '# Guide',
        ),
        throwsA(
          isA<DocumentationApiException>()
              .having((error) => error.statusCode, 'statusCode', 0)
              .having((error) => error.code, 'code', 'network_error')
              .having((error) => error.requestId, 'requestId', isNotEmpty),
        ),
      );

      expect(sentRequestId, isNotEmpty);
      expect(requestCount, 1);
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

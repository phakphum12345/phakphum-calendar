import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/documentation/infrastructure/documentation_api_client.dart';
import 'package:phakphum_calendar/features/documentation/presentation/documentation_library_page.dart';

void main() {
  group('DocumentationLibraryPage', () {
    testWidgets('shows personal documents from the authenticated API', (tester) async {
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer google-token');
          if (request.url.path.endsWith('/documentation/folders')) {
            return http.Response(jsonEncode({'data': [], 'meta': {'total': 0}}), 200);
          }
          return http.Response(jsonEncode({
            'data': {
              'parent': null,
              'folders': [],
              'documents': [
                {
                  'id': 'doc-1',
                  'title': 'Ward guide',
                  'filename': 'ward-guide.md',
                  'folder_path': 'policies',
                  'revision_number': 2,
                },
              ],
            },
            'meta': {'total': 1},
          }), 200);
        }),
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentationLibraryPage(
            apiClient: client,
            organizationMode: false,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('คลังเอกสาร Markdown'), findsOneWidget);
      expect(find.text('ส่งออกข้อมูลสำรอง'), findsOneWidget);
      expect(find.text('กู้คืนข้อมูลสำรอง'), findsOneWidget);
      expect(find.text('Ward guide'), findsOneWidget);
      expect(find.textContaining('ward-guide.md'), findsOneWidget);
      expect(find.text('นำเข้าไฟล์ .md'), findsOneWidget);
      client.close();
    });

    testWidgets('opens the document activity timeline from its preview', (tester) async {
      var activityRequested = false;
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/documentation/doc-1/activity')) {
            activityRequested = true;
            return http.Response(jsonEncode({
              'data': [
                {
                  'id': 1,
                  'action': 'updated',
                  'actor_user_id': 7,
                  'created_at': '2026-11-30T10:00:00Z',
                  'metadata': {'revision_number': 2},
                },
              ],
              'meta': {'total': 1},
            }), 200);
          }
          if (request.url.path.endsWith('/documentation/doc-1')) {
            return http.Response(jsonEncode({
              'data': {
                'id': 'doc-1',
                'title': 'Ward guide',
                'filename': 'ward-guide.md',
                'revision': 'v2:abc',
                'content': '# Ward guide',
              },
            }), 200);
          }
          if (request.url.path.endsWith('/documentation/folders')) {
            return http.Response(jsonEncode({'data': [], 'meta': {'total': 0}}), 200);
          }
          if (request.url.path.endsWith('/documentation/tree')) {
            return http.Response(jsonEncode({
              'data': {
                'parent': null,
                'folders': [],
                'documents': [
                  {
                    'id': 'doc-1',
                    'title': 'Ward guide',
                    'filename': 'ward-guide.md',
                    'folder_path': 'policies',
                    'revision_number': 2,
                  },
                ],
              },
              'meta': {'total': 1},
            }), 200);
          }
          if (request.url.path.endsWith('/documentation/folders')) {
            return http.Response(jsonEncode({'data': [], 'meta': {'total': 0}}), 200);
          }
          if (request.url.path.endsWith('/documentation/tree')) {
            return http.Response(jsonEncode({
              'data': {'parent': null, 'folders': [], 'documents': []},
              'meta': {'total': 0},
            }), 200);
          }
          return http.Response(jsonEncode({'data': []}), 200);
        }),
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentationLibraryPage(
            apiClient: client,
            organizationMode: false,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ward guide'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ประวัติกิจกรรม'));
      await tester.pumpAndSettle();

      expect(activityRequested, isTrue);
      expect(find.text('ประวัติกิจกรรม'), findsOneWidget);
      expect(find.text('updated'), findsOneWidget);
      expect(find.textContaining('ผู้กระทำ: 7'), findsOneWidget);
      client.close();
    });

    testWidgets('navigates into a folder and shows its documents', (tester) async {
      final requestedPaths = <String>[];
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          requestedPaths.add(request.url.path);
          if (request.url.path.endsWith('/documentation/folders')) {
            return http.Response(jsonEncode({
              'data': [
                {'id': 'folder-1', 'name': 'policies', 'path': 'policies', 'version': 1},
              ],
              'meta': {'total': 1},
            }), 200);
          }
          if (request.url.path.endsWith('/documentation/tree') &&
              request.url.queryParameters['parent_id'] == 'folder-1') {
            return http.Response(jsonEncode({
              'data': {
                'parent': {'id': 'folder-1', 'name': 'policies', 'path': 'policies'},
                'folders': [],
                'documents': [
                  {
                    'id': 'doc-1',
                    'title': 'Ward guide',
                    'filename': 'ward-guide.md',
                    'folder_path': 'policies',
                    'revision_number': 2,
                  },
                ],
              },
              'meta': {'total': 1},
            }), 200);
          }
          return http.Response(jsonEncode({
            'data': {
              'parent': null,
              'folders': [
                {'id': 'folder-1', 'name': 'policies', 'path': 'policies', 'version': 1},
              ],
              'documents': [],
            },
            'meta': {'total': 0},
          }), 200);
        }),
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentationLibraryPage(
            apiClient: client,
            organizationMode: false,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('policies'), findsWidgets);
      await tester.tap(find.text('policies').first);
      await tester.pumpAndSettle();

      expect(requestedPaths, contains('/api/v1/documentation/tree'));
      expect(find.text('Ward guide'), findsOneWidget);
      expect(find.text('policies'), findsWidgets);
      client.close();
    });

    testWidgets('hides organization write actions from a staff member', (tester) async {
      final client = DocumentationApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'google-token',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/organizations')) {
            return http.Response(jsonEncode({
              'data': [
                {'id': 'org-1', 'name': 'Ward A', 'role': 'staff'},
              ],
            }), 200);
          }
          return http.Response(jsonEncode({'data': []}), 200);
        }),
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentationLibraryPage(
            apiClient: client,
            organizationMode: true,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('หน่วยงาน').first);
      await tester.pumpAndSettle();

      expect(find.text('สิทธิ์: staff'), findsOneWidget);
      expect(find.text('นำเข้าไฟล์ .md'), findsNothing);
      client.close();
    });

    testWidgets('explains when the API base URL is not configured', (tester) async {
      final client = DocumentationApiClient(
        baseUrl: '',
        idTokenProvider: () async => 'google-token',
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentationLibraryPage(
            apiClient: client,
            organizationMode: false,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('ยังไม่ได้ตั้งค่า ORGANIZATION_API_BASE_URL'), findsOneWidget);
      client.close();
    });
  });
}

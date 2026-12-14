import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:phakphum_calendar/features/shift_parser/data/roster_analysis_api_client.dart';

void main() {
  group('RosterAnalysisApiClient', () {
    test('posts workbook to Laravel with Google auth and parses evidence', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'schema_version': '1.0',
            'source': {'kind': 'workbook', 'filename': 'เวร.xlsx'},
            'workbook': {
              'date_system': '1900',
              'sheet_count': 1,
              'sheets': [
                {
                  'sheet_name': 'พฤศจิกายน',
                  'row_count': 2,
                  'column_count': 2,
                  'cells': [],
                  'merged_ranges': [],
                },
              ],
            },
            'processing': {'role': 'source_evidence_extraction_only'},
            'request_id': 'roster-request-1',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final api = RosterAnalysisApiClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        httpClient: client,
      );

      final result = await api.inspectWorkbook(
        bytes: [1, 2, 3],
        filename: 'เวร.xlsx',
      );

      expect(captured?.url.path, '/api/v1/roster-analysis/workbooks');
      expect(captured?.headers['authorization'], 'Bearer google-id-token');
      expect(captured?.headers['x-request-id'], isNotEmpty);
      expect(captured?.headers['content-type'], startsWith('multipart/form-data'));
      expect(result.isWorkbook, isTrue);
      expect(result.evidence['sheet_count'], 1);
      expect(result.requestId, 'roster-request-1');
    });

    test('rejects unsupported extensions before network access', () async {
      var sent = false;
      final api = RosterAnalysisApiClient(
        baseUrl: 'https://api.example.test',
        idTokenProvider: () async => 'google-id-token',
        httpClient: MockClient((request) async {
          sent = true;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        api.inspectWorkbook(bytes: [1], filename: 'roster.csv'),
        throwsA(
          isA<RosterAnalysisApiException>().having(
            (error) => error.code,
            'code',
            'unsupported_file_type',
          ),
        ),
      );
      expect(sent, isFalse);
    });

    test('rejects an unconfigured backend without attempting a request', () async {
      final api = RosterAnalysisApiClient(
        baseUrl: '',
        idTokenProvider: () async => 'google-id-token',
        httpClient: MockClient((request) async => http.Response('{}', 200)),
      );

      await expectLater(
        api.inspectImage(bytes: [1], filename: 'roster.png'),
        throwsA(
          isA<RosterAnalysisApiException>().having(
            (error) => error.code,
            'code',
            'api_not_configured',
          ),
        ),
      );
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/google_sheets/infrastructure/google_sheets_gateway.dart';

void main() {
  test('requests and preserves hidden tab properties from Google Sheets API', () async {
    http.Request? capturedRequest;
    final client = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({
          'spreadsheetId': 'shared-roster',
          'properties': {
            'title': 'Shared roster',
            'locale': 'th_TH',
            'timeZone': 'Asia/Bangkok',
          },
          'sheets': [
            {
              'properties': {
                'sheetId': 41,
                'title': 'Hidden archive',
                'hidden': true,
                'gridProperties': {
                  'rowCount': 10,
                  'columnCount': 8,
                },
              },
              'merges': [],
              'data': [],
            },
            {
              'properties': {
                'sheetId': 73,
                'title': 'Visible roster',
                'hidden': false,
                'gridProperties': {
                  'rowCount': 20,
                  'columnCount': 12,
                },
              },
              'merges': [],
              'data': [],
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final snapshot = await GoogleSheetsGateway(client).readSpreadsheet(
      spreadsheetId: 'shared-roster',
    );

    expect(capturedRequest, isNotNull);
    expect(
      capturedRequest!.url.queryParameters['fields'],
      contains('hidden'),
    );
    expect(snapshot.sheets.map((sheet) => sheet.hidden), [true, false]);
    expect(snapshot.sheets.map((sheet) => sheet.title), [
      'Hidden archive',
      'Visible roster',
    ]);
  });
}

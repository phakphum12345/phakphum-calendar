import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_employee_statement_card.dart';

void main() {
  testWidgets('employee statement card loads only the signed-in member statement route', (tester) async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/organizations') {
          return http.Response(jsonEncode({
            'data': [
              {
                'id': 'org-1',
                'name': 'Radiology',
                'slug': 'radiology',
                'employee_id': 'E001',
                'role': 'staff',
              },
            ],
          }), 200);
        }
        if (request.url.path ==
            '/api/v1/organizations/org-1/shift-pay/my-statements') {
          return http.Response(jsonEncode({'data': []}), 200);
        }
        return http.Response(jsonEncode({'error': {'message': 'Not found'}}), 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ShiftPayEmployeeStatementCard(apiClient: client)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('ใบสรุปค่าตอบแทนของฉัน'), findsOneWidget);
    expect(find.text('ยังไม่มีใบสรุปที่ออกให้คุณในเดือนนี้'), findsOneWidget);
    expect(requests.map((request) => request.url.path), [
      '/api/v1/organizations',
      '/api/v1/organizations/org-1/shift-pay/my-statements',
    ]);
    expect(requests.last.url.queryParameters.keys, contains('period'));
    expect(requests.last.headers['Authorization'], 'Bearer google-id-token');
    client.close();
  });
}

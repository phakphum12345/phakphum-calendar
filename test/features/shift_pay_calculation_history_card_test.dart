import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_calculation_history_card.dart';

void main() {
  testWidgets('shows immutable calculation snapshots and their correction reasons', (tester) async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/shift-pay/snapshots') {
          return http.Response(jsonEncode({
            'data': [
              {
                'id': 'snapshot-1',
                'mode': 'personal',
                'source': 'personal',
                'engine_version': '1.0.0',
                'calculated_at': '2026-11-30T01:00:00Z',
              },
            ],
          }), 200);
        }
        if (request.url.path ==
            '/api/v1/shift-pay/snapshots/snapshot-1/corrections') {
          return http.Response.bytes(utf8.encode(jsonEncode({
            'data': [
              {
                'id': 'correction-1',
                'replacement_snapshot_id': 'snapshot-2',
                'reason': 'แก้ไขประเภทเวร',
                'created_at': '2026-11-30T02:00:00Z',
              },
            ],
          })), 200, headers: {'content-type': 'application/json; charset=utf-8'});
        }
        return http.Response(jsonEncode({'error': {'message': 'Not found'}}), 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ShiftPayCalculationHistoryCard(apiClient: client)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('ประวัติการคำนวณและการแก้ไข'), findsOneWidget);
    expect(find.text('Snapshot snapshot-1'), findsOneWidget);
    await tester.tap(find.text('Snapshot snapshot-1'));
    await tester.pumpAndSettle();
    expect(find.text('แทนที่ด้วย snapshot-2'), findsOneWidget);
    expect(find.textContaining('แก้ไขประเภทเวร'), findsOneWidget);
    expect(requests.map((request) => request.url.path), contains(
      '/api/v1/shift-pay/snapshots/snapshot-1/corrections',
    ));
    client.close();
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_calculation_history_card.dart';

void main() {
  testWidgets('navigates a multi-step immutable calculation correction chain', (
    tester,
  ) async {
    final requests = <http.Request>[];

    Map<String, dynamic> snapshot(String id, String calculatedAt) => {
      'id': id,
      'mode': 'personal',
      'source': 'personal',
      'engine_version': '1.0.0',
      'calculated_at': calculatedAt,
    };

    Map<String, dynamic> correction(
      String id,
      String originalId,
      String replacementId,
      String reason,
      String createdAt,
    ) => {
      'id': id,
      'original_snapshot_id': originalId,
      'replacement_snapshot_id': replacementId,
      'reason': reason,
      'created_at': createdAt,
      'original': snapshot(originalId, '2026-11-30T01:00:00Z'),
      'replacement': snapshot(replacementId, '2026-11-30T02:00:00Z'),
    };

    http.Response jsonResponse(Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    final first = correction(
      'correction-1',
      'snapshot-1',
      'snapshot-2',
      'แก้ไขประเภทเวร',
      '2026-11-30T02:00:00Z',
    );
    final second = correction(
      'correction-2',
      'snapshot-2',
      'snapshot-3',
      'แก้ไขจำนวนชั่วโมง',
      '2026-11-30T03:00:00Z',
    );

    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/shift-pay/snapshots') {
          return jsonResponse({
            'data': [snapshot('snapshot-1', '2026-11-30T01:00:00Z')],
          });
        }
        if (request.url.path ==
            '/api/v1/shift-pay/snapshots/snapshot-1/corrections') {
          return jsonResponse({'data': [first]});
        }
        if (request.url.path ==
            '/api/v1/shift-pay/snapshots/snapshot-2/corrections') {
          return jsonResponse({'data': [first, second]});
        }
        if (request.url.path ==
            '/api/v1/shift-pay/snapshots/snapshot-3/corrections') {
          return jsonResponse({'data': [second]});
        }
        return jsonResponse({'error': {'message': 'Not found'}});
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [ShiftPayCalculationHistoryCard(apiClient: client)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Snapshot snapshot-1'), findsOneWidget);
    expect(find.text('แทนที่ด้วย Snapshot snapshot-2'), findsNothing);
    await tester.ensureVisible(find.text('Snapshot snapshot-1'));
    await tester.tap(find.text('Snapshot snapshot-1'));
    await tester.pumpAndSettle();
    expect(find.text('แทนที่ด้วย Snapshot snapshot-2'), findsOneWidget);
    expect(find.textContaining('แก้ไขประเภทเวร'), findsOneWidget);

    await tester.ensureVisible(find.text('แทนที่ด้วย Snapshot snapshot-2'));
    await tester.tap(find.text('แทนที่ด้วย Snapshot snapshot-2'));
    await tester.pumpAndSettle();
    expect(find.text('Snapshot snapshot-2'), findsOneWidget);

    await tester.ensureVisible(find.text('Snapshot snapshot-2'));
    await tester.tap(find.text('Snapshot snapshot-2'));
    await tester.pumpAndSettle();
    expect(find.text('แทนที่ด้วย Snapshot snapshot-3'), findsOneWidget);
    expect(find.textContaining('แก้ไขจำนวนชั่วโมง'), findsOneWidget);

    expect(
      requests.map((request) => request.url.path),
      containsAll([
        '/api/v1/shift-pay/snapshots',
        '/api/v1/shift-pay/snapshots/snapshot-1/corrections',
        '/api/v1/shift-pay/snapshots/snapshot-2/corrections',
      ]),
    );
    client.close();
  });

  testWidgets('does not request history while the backend is unconfigured', (
    tester,
  ) async {
    var tokenRequests = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: '',
      idTokenProvider: () async {
        tokenRequests++;
        return 'google-id-token';
      },
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShiftPayCalculationHistoryCard(apiClient: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('เชื่อมต่อ Backend เพื่อดูประวัติ Snapshot'), findsOneWidget);
    expect(tokenRequests, 0);
    client.close();
  });
}

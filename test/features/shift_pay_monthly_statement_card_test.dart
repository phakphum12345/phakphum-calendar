import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_monthly_statement_card.dart';

void main() {
  testWidgets('explains when the shared backend is not configured', (tester) async {
    final api = ShiftTransactionApiClient(
      baseUrl: '',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        fail('No request should be made without a backend URL.');
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [ShiftPayMonthlyStatementCard(apiClient: api)],
          ),
        ),
      ),
    );

    expect(find.text('ใบสรุปค่าตอบแทนรายเดือน'), findsOneWidget);
    expect(find.text('ต้องเชื่อมต่อ Backend ก่อนจึงจะออกใบสรุปได้'), findsOneWidget);
    api.close();
  });

  testWidgets('manager issues and reads back an immutable monthly statement', (
    tester,
  ) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
          return null;
        }
        if (call.method == 'Clipboard.getData') {
          return {'text': clipboardText};
        }
        return null;
      },
    );
    final requests = <http.Request>[];
    final statement = {
      'id': '=statement-1',
      'organization_id': 'org-1',
      'employee_id': 'E001',
      'period_start': '2026-11-01',
      'period_end': '2026-11-30',
      'version': 1,
      'status': 'issued',
      'currency_code': 'THB',
      'total_amount': '2300.0000',
      'line_count': 2,
      'snapshot': {
        'lines': [
          {
            'line_type': 'worked_hours',
            'shift_type_id': 'night',
            'date': '2026-11-28',
            'actual_hours': '7.50',
            'base_hourly_rate': '200.0000',
            'base_amount': '1500.0000',
            'premium_amount': '0.0000',
            'amount': '1500.0000',
            'evidence_type': 'approved_work_confirmation',
          },
          {
            'line_type': 'worked_day',
            'date': '2026-11-29',
            'workday_units': '1.00',
            'base_daily_rate': '800.0000',
            'amount': '800.0000',
            'evidence_type': 'approved_work_confirmation_day_aggregate',
          },
        ],
      },
    };
    final api = ShiftTransactionApiClient(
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
                'employee_id': 'EMP-OWNER',
                'role': 'owner',
              },
            ],
          }), 200);
        }
        if (request.url.path == '/api/v1/organizations/org-1/members') {
          return http.Response(jsonEncode({
            'data': [
              {
                'user_id': 'user-1',
                'name': 'Anan',
                'email': 'anan@example.test',
                'employee_id': 'E001',
                'role': 'staff',
                'status': 'active',
              },
            ],
          }), 200);
        }
        if (request.method == 'POST') {
          return http.Response(jsonEncode({'data': statement}), 201);
        }
        if (request.url.path.endsWith('/shift-pay/statements')) {
          final issued = requests.any((item) => item.method == 'POST');
          return http.Response(
            jsonEncode({'data': issued ? [statement] : []}),
            200,
          );
        }
        fail('Unexpected request: ${request.method} ${request.url}');
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [ShiftPayMonthlyStatementCard(apiClient: api)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Radiology'), findsOneWidget);
    expect(find.textContaining('Anan • E001'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2026-11');
    final issueButton = find.text('ออกใบสรุปฉบับจริง');
    await tester.scrollUntilVisible(
      issueButton,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(issueButton);
    await tester.pumpAndSettle();

    final post = requests.firstWhere((request) => request.method == 'POST');
    expect(post.headers['Authorization'], 'Bearer google-id-token');
    expect(post.headers['Idempotency-Key'], 'monthly-statement-E001-2026-11');
    expect(jsonDecode(post.body), {
      'employee_id': 'E001',
      'period': '2026-11',
    });
    expect(find.text('2300.0000 THB • issued'), findsOneWidget);
    expect(find.textContaining('ออกใบสรุปค่าตอบแทนประจำเดือนแล้ว'), findsOneWidget);

    final statementTitle = find.text('E001 • 2026-11-01');
    await tester.ensureVisible(statementTitle);
    await tester.tap(statementTitle);
    await tester.pumpAndSettle();
    expect(find.textContaining('7.50 ชม.'), findsOneWidget);
    expect(find.textContaining('1.00 วัน'), findsOneWidget);
    expect(find.text('ดาวน์โหลด CSV'), findsOneWidget);
    expect(find.text('ดาวน์โหลด PDF'), findsOneWidget);
    final copyButton = find.text('คัดลอก CSV');
    await tester.scrollUntilVisible(
      copyButton,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(copyButton);
    await tester.pumpAndSettle();
    expect(find.text('คัดลอก CSV จากใบสรุปฉบับที่ออกไว้แล้ว'), findsOneWidget);
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    expect(clipboard?.text, startsWith('\uFEFF'));
    expect(clipboard?.text, contains("'=statement-1"));
    expect(clipboard?.text, contains('approved_work_confirmation'));
    expect(clipboard?.text, contains('7.50'));
    expect(clipboard?.text, contains('200.0000'));
    api.close();
  });
}

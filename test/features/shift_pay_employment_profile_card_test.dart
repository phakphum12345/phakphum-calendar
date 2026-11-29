import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_employment_profile_card.dart';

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
            children: [ShiftPayEmploymentProfileCard(apiClient: api)],
          ),
        ),
      ),
    );

    expect(find.text('เงื่อนไขการจ้างและเงินเวร'), findsOneWidget);
    expect(
      find.text('ต้องเชื่อมต่อ Backend ก่อนจึงจะจัดเก็บข้อมูลค่าตอบแทนได้'),
      findsOneWidget,
    );
    api.close();
  });

  testWidgets('loads and displays server-owned compensation profile history', (
    tester,
  ) async {
    final api = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/shift-pay/employment-profiles');
        expect(request.headers['Authorization'], 'Bearer google-id-token');
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'profile-1',
                'employee_id': 'EMP-1',
                'employment_relationship': 'employee',
                'employment_term': 'permanent',
                'compensation_basis': 'per_shift',
                'shift_pay_rule_classification': 'dailyPaid',
                'payment_frequency': 'monthly',
                'currency_code': 'THB',
                'base_amount': '1500.0000',
                'effective_from': '2026-11-01',
                'version': 1,
              },
            ],
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [ShiftPayEmploymentProfileCard(apiClient: api)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('เงื่อนไขการจ้างและเงินเวร'), findsOneWidget);
    expect(find.text('ประวัติเงื่อนไขค่าตอบแทน'), findsOneWidget);
    expect(find.text('EMP-1 • รายเวร'), findsOneWidget);
    expect(find.textContaining('1500.0000 THB'), findsOneWidget);
    api.close();
  });

  testWidgets('submits a personal compensation profile and refreshes history', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          return http.Response(jsonEncode({'data': []}), 200);
        }
        return http.Response(
          jsonEncode({
            'data': {
              'id': 'profile-created',
              'employee_id': 'EMP-77',
              'employment_relationship': 'employee',
              'employment_term': 'permanent',
              'compensation_basis': 'per_shift',
              'shift_pay_rule_classification': 'dailyPaid',
              'payment_frequency': 'monthly',
              'currency_code': 'THB',
              'base_amount': '900',
              'effective_from': '2026-11-29',
              'version': 1,
            },
          }),
          201,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [ShiftPayEmploymentProfileCard(apiClient: api)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'EMP-77');
    await tester.enterText(find.byType(TextFormField).at(1), '900');
    final saveButton = find.text('บันทึกเงื่อนไขการจ้าง');
    await tester.scrollUntilVisible(
      saveButton,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    final post = requests.firstWhere((request) => request.method == 'POST');
    final payload = jsonDecode(post.body) as Map<String, dynamic>;
    expect(post.headers['Authorization'], 'Bearer google-id-token');
    expect(post.headers['Idempotency-Key'], startsWith('employment-profile-'));
    expect(payload['employee_id'], 'EMP-77');
    expect(payload['compensation_basis'], 'per_shift');
    expect(payload['shift_pay_rule_classification'], 'dailyPaid');
    expect(payload['payment_frequency'], 'monthly');
    expect(payload['base_amount'], '900');
    expect(requests.where((request) => request.method == 'GET'), hasLength(2));
    expect(find.text('บันทึกเงื่อนไขค่าตอบแทนแล้ว'), findsOneWidget);
    api.close();
  });
}

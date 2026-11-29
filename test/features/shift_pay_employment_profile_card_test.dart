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
}

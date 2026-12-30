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
      find.text('ตั้งค่าในเครื่องนี้จึงจะจัดเก็บข้อมูลค่าตอบแทนได้'),
      findsOneWidget,
    );
    api.close();
  });

  testWidgets('loads and displays server-owned compensation profile history', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'profile-1',
                'pay_name': 'เวรดึก',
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
              {
                'id': 'profile-2',
                'employee_id': 'EMP-2',
                'employment_relationship': 'employee',
                'employment_term': 'permanent',
                'compensation_basis': 'per_shift',
                'shift_pay_rule_classification': 'dailyPaid',
                'payment_frequency': 'monthly',
                'currency_code': 'THB',
                'base_amount': '900.0000',
                'effective_from': '2026-11-02',
                'version': 1,
              },
            ],
          }),
          200,
          headers: const {
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }),
    );

    final loadedProfiles = await api.listEmploymentProfiles();
    expect(loadedProfiles, hasLength(2));
    expect(loadedProfiles.first['pay_name'], 'เวรดึก');
    expect(loadedProfiles.first['employee_id'], 'EMP-1');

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

    expect(requests, hasLength(2));
    expect(requests.every((request) => request.method == 'GET'), isTrue);
    expect(
      requests.every(
        (request) =>
            request.url.path == '/api/v1/shift-pay/employment-profiles',
      ),
      isTrue,
    );
    expect(
      requests.every(
        (request) =>
            request.headers['Authorization'] == 'Bearer google-id-token',
      ),
      isTrue,
    );
    expect(find.text('เงื่อนไขการจ้างและเงินเวร'), findsOneWidget);
    expect(find.text('ประวัติเงื่อนไขค่าตอบแทน'), findsOneWidget);
    final renderedHistory = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(ShiftPayEmploymentProfileCard),
            matching: find.byType(Text),
          ),
        )
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .toList();
    expect(
      find.text('เวรดึก • EMP-1 • รายเวร'),
      findsOneWidget,
      reason: 'Rendered employment profile text: $renderedHistory',
    );
    expect(find.text('EMP-2 • รายเวร'), findsOneWidget);
    expect(find.textContaining('เงินเวร •'), findsNothing);
    expect(find.textContaining('1500.0000 THB'), findsOneWidget);
    api.close();
  });

  testWidgets('manager creates an organization-scoped profile for an active member', (
    tester,
  ) async {
    final requests = <http.Request>[];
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
        if (request.url.path == '/api/v1/shift-pay/employment-profiles' &&
            request.method == 'GET') {
          expect(request.headers['Authorization'], 'Bearer google-id-token');
          return http.Response(jsonEncode({'data': []}), 200);
        }
        if (request.url.path == '/api/v1/shift-pay/employment-profiles' &&
            request.method == 'POST') {
          return http.Response(jsonEncode({
            'data': {
              'id': 'organization-profile-1',
              'organization_id': 'org-1',
              'employee_id': 'E001',
              'employment_relationship': 'employee',
              'employment_term': 'permanent',
              'compensation_basis': 'per_shift',
              'shift_pay_rule_classification': 'dailyPaid',
              'payment_frequency': 'monthly',
              'currency_code': 'THB',
              'base_amount': '1200.0000',
              'effective_from': '2026-11-29',
              'version': 1,
            },
          }), 201);
        }
        fail('Unexpected request: ${request.method} ${request.url}');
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

    await tester.tap(find.text('หน่วยงาน'));
    await tester.pumpAndSettle();

    expect(find.text('Radiology'), findsOneWidget);
    expect(find.textContaining('Anan • E001'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'เวรดึก');
    await tester.enterText(find.byType(TextFormField).at(1), '1200');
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
    expect(payload['organization_id'], 'org-1');
    expect(payload['employee_id'], 'E001');
    expect(payload['pay_name'], 'เวรดึก');
    expect(payload['base_amount'], '1200');
    expect(requests.where((request) =>
        request.url.path == '/api/v1/organizations/org-1/members'), isNotEmpty);
    expect(find.text('บันทึกเงื่อนไขค่าตอบแทนแล้ว'), findsOneWidget);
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
    await tester.enterText(find.byType(TextFormField).at(1), 'เวรดึก');
    await tester.enterText(find.byType(TextFormField).at(2), '900');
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
    expect(payload['pay_name'], 'เวรดึก');
    expect(payload['compensation_basis'], 'per_shift');
    expect(payload['shift_pay_rule_classification'], 'dailyPaid');
    expect(payload['payment_frequency'], 'monthly');
    expect(payload['base_amount'], '900');
    expect(requests.where((request) => request.method == 'GET'), hasLength(2));
    expect(find.text('บันทึกเงื่อนไขค่าตอบแทนแล้ว'), findsOneWidget);
    api.close();
  });
}

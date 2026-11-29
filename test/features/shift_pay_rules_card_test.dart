import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_rules_card.dart';

void main() {
  testWidgets('personal rule editor loads, adds a rule, and saves with version fencing', (tester) async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/shift-pay/profile' &&
            request.method == 'GET') {
          return http.Response(jsonEncode({
            'data': {
              'mode': 'personal',
              'version': 0,
              'personal_rules': [],
              'organization_id': null,
              'hybrid_priority': 'requireSelection',
              'currency_code': 'THB',
              'decimal_places': 2,
              'organization_rules': [],
            },
          }), 200);
        }
        if (request.url.path == '/api/v1/organizations') {
          return http.Response(jsonEncode({'data': []}), 200);
        }
        if (request.url.path == '/api/v1/shift-pay/profile' &&
            request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({
            'data': {
              'mode': body['mode'],
              'version': 1,
              'personal_rules': body['personal_rules'],
            },
          }), 200);
        }
        return http.Response(jsonEncode({'error': {'message': 'Unexpected request'}}), 500);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ShiftPayRulesCard(
          apiClient: client,
          shiftTypes: const [
            ShiftPayShiftTypeOption(id: 'night', label: 'N • เวรดึก'),
          ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('กฎเงินเวรตามประเภทเวร'), findsOneWidget);
    await tester.ensureVisible(find.text('เพิ่มกฎส่วนตัว'));
    await tester.tap(find.text('เพิ่มกฎส่วนตัว'));
    await tester.pumpAndSettle();
    expect(find.textContaining('rule-'), findsOneWidget);
    await tester.tap(find.textContaining('rule-'));
    await tester.pumpAndSettle();
    final effectiveFromField = find.byWidgetPredicate(
      (widget) => widget is TextFormField &&
          widget.decoration?.labelText ==
              'วันที่เริ่มใช้กฎ (YYYY-MM-DD; ว่าง = ไม่จำกัด)',
    );
    await tester.ensureVisible(effectiveFromField);
    await tester.enterText(effectiveFromField, '2026-11-01');
    final effectiveToField = find.byWidgetPredicate(
      (widget) => widget is TextFormField &&
          widget.decoration?.labelText ==
              'วันที่สิ้นสุดการใช้กฎ (YYYY-MM-DD; ว่าง = ไม่จำกัด)',
    );
    await tester.ensureVisible(effectiveToField);
    await tester.enterText(effectiveToField, '2026-11-30');

    await tester.ensureVisible(find.text('บันทึกโหมดและกฎส่วนตัว'));
    await tester.tap(find.text('บันทึกโหมดและกฎส่วนตัว'));
    await tester.pumpAndSettle();

    final update = requests.singleWhere((request) => request.method == 'PUT');
    final body = jsonDecode(update.body) as Map<String, dynamic>;
    expect(body['expected_version'], 0);
    expect(body['mode'], 'personal');
    expect((body['personal_rules'] as List), hasLength(1));
    expect((body['personal_rules'] as List).single['shift_type_id'], 'night');
    expect((body['personal_rules'] as List).single['effective_from'], '2026-11-01');
    expect((body['personal_rules'] as List).single['effective_to'], '2026-11-30');
    expect(find.text('บันทึกโหมดและกฎส่วนตัวแล้ว'), findsOneWidget);
    client.close();
  });

  testWidgets('organization rules are editable only for owner or admin', (tester) async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/shift-pay/profile') {
          return http.Response(jsonEncode({
            'data': {
              'mode': 'organization',
              'version': 1,
              'organization_id': 'org-1',
              'personal_rules': [],
              'organization_rules': [],
              'hybrid_priority': 'requireSelection',
              'currency_code': 'THB',
              'decimal_places': 2,
            },
          }), 200);
        }
        if (request.url.path == '/api/v1/organizations') {
          return http.Response(jsonEncode({
            'data': [
              {
                'id': 'org-1',
                'name': 'Radiology',
                'slug': 'radiology',
                'employee_id': 'E001',
                'role': 'owner',
              },
            ],
          }), 200);
        }
        if (request.url.path == '/api/v1/organizations/org-1/shift-pay-rules' &&
            request.method == 'GET') {
          return http.Response(jsonEncode({
            'data': {
              'organization_id': 'org-1',
              'version': 0,
              'currency_code': 'THB',
              'decimal_places': 2,
              'rules': [],
              'weekly_days_off': [],
              'date_overrides': {},
            },
          }), 200);
        }
        if (request.url.path == '/api/v1/organizations/org-1/shift-pay-rules' &&
            request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({
            'data': {
              'organization_id': 'org-1',
              'version': 1,
              'currency_code': body['currency_code'],
              'decimal_places': body['decimal_places'],
              'rules': body['rules'],
            },
          }), 200);
        }
        return http.Response(jsonEncode({'error': {'message': 'Unexpected request'}}), 500);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ShiftPayRulesCard(
            apiClient: client,
            shiftTypes: const [
              ShiftPayShiftTypeOption(id: 'night', label: 'N • เวรดึก'),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('คุณมีสิทธิ์แก้ไขกฎของหน่วยงาน'), findsOneWidget);
    await tester.ensureVisible(find.text('เพิ่มกฎของหน่วยงาน'));
    await tester.tap(find.text('เพิ่มกฎของหน่วยงาน'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ส.'));
    await tester.tap(find.text('ส.'));
    await tester.enterText(
      find.byKey(const ValueKey('organization-date-overrides')),
      '2026-12-05=officialHoliday',
    );
    await tester.ensureVisible(find.text('บันทึกกฎของหน่วยงาน'));
    await tester.tap(find.text('บันทึกกฎของหน่วยงาน'));
    await tester.pumpAndSettle();

    final update = requests.singleWhere(
      (request) => request.method == 'PUT' &&
          request.url.path.endsWith('/shift-pay-rules'),
    );
    final body = jsonDecode(update.body) as Map<String, dynamic>;
    expect(body['expected_version'], 0);
    expect((body['rules'] as List), hasLength(1));
    expect(body['weekly_days_off'], [6]);
    expect(body['date_overrides'], {'2026-12-05': 'officialHoliday'});
    expect(find.text('บันทึกกฎของหน่วยงานแล้ว'), findsOneWidget);
    client.close();
  });

  testWidgets('organization rules remain read-only for staff members', (tester) async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/shift-pay/profile') {
          return http.Response(jsonEncode({
            'data': {
              'mode': 'organization',
              'version': 1,
              'organization_id': 'org-1',
              'personal_rules': [],
              'organization_rules': [],
              'hybrid_priority': 'requireSelection',
              'currency_code': 'THB',
              'decimal_places': 2,
            },
          }), 200);
        }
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
        if (request.url.path == '/api/v1/organizations/org-1/shift-pay-rules') {
          return http.Response(jsonEncode({
            'data': {
              'organization_id': 'org-1',
              'version': 2,
              'currency_code': 'THB',
              'decimal_places': 2,
              'rules': [],
            },
          }), 200);
        }
        return http.Response(jsonEncode({'error': {'message': 'Unexpected request'}}), 500);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ShiftPayRulesCard(
            apiClient: client,
            shiftTypes: const [
              ShiftPayShiftTypeOption(id: 'night', label: 'N • เวรดึก'),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('ดูได้อย่างเดียว ต้องเป็นเจ้าของหรือผู้ดูแลจึงจะแก้ไขได้'), findsOneWidget);
    expect(find.text('เพิ่มกฎของหน่วยงาน'), findsNothing);
    expect(find.text('บันทึกกฎของหน่วยงาน'), findsNothing);
    expect(requests.where((request) => request.method == 'PUT'), isEmpty);
    client.close();
  });
}

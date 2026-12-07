import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_pay_personal_estimate_card.dart';

void main() {
  testWidgets('creates and displays a personal estimate without presenting it as payroll', (tester) async {
    var created = false;
    var issued = false;
    var corrected = false;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/v1/shift-pay/employment-profiles') {
          return http.Response(jsonEncode({
            'data': [
              {
                'id': 'profile-1',
                'organization_id': null,
                'employee_id': 'PERSONAL',
                'compensation_basis': 'per_shift',
                'base_amount': '850.0000',
                'currency_code': 'THB',
              },
            ],
          }), 200);
        }
        if (request.url.path == '/api/v1/shift-pay/personal-estimates' &&
            request.method == 'GET') {
          return http.Response(jsonEncode({
            'data': created
                ? [
                    {
                      'id': 'estimate-1',
                      'profile_id': 'profile-1',
                      'period_start': '2026-11-01',
                      'total_amount': '1700.0000',
                      'currency_code': 'THB',
                      'line_count': 1,
                      'status': 'estimate',
                    },
                    {
                      'id': 'estimate-2',
                      'profile_id': 'profile-1',
                      'period_start': '2026-11-01',
                      'total_amount': '850.0000',
                      'currency_code': 'THB',
                      'line_count': 1,
                      'status': 'estimate',
                    },
                  ]
                : [],
          }), 200);
        }
        if (request.url.path == '/api/v1/shift-pay/personal-statements' &&
            request.method == 'GET') {
          return http.Response(jsonEncode({
            'data': issued
                ? [
                    {
                      'id': 'statement-1',
                      'estimate_id': 'estimate-1',
                      'profile_id': 'profile-1',
                      'period_start': '2026-11-01',
                      'total_amount': '1700.0000',
                      'currency_code': 'THB',
                      'version': 1,
                      'status': 'issued',
                      'correction_reason': null,
                      'snapshot': {
                        'document_type': 'personal_only',
                        'not_payroll_statement': true,
                        'estimate_snapshot': {
                          'lines': [
                            {
                              'line_type': 'personal_work_estimate',
                              'date': '2026-11-03',
                              'units': '2.0000',
                              'unit': 'shift',
                              'amount': '1700.0000',
                              'evidence_type': 'self_reported_unverified',
                            },
                          ],
                        },
                      },
                    },
                  ]
                : [],
          }), 200);
        }
        if (request.url.path ==
                '/api/v1/shift-pay/personal-statements/statement-1/corrections' &&
            request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['estimate_id'], 'estimate-2');
          expect(body['reason'], 'แก้ไขจำนวนเวร');
          expect(
            request.headers['Idempotency-Key'],
            'personal-statement-correction-statement-1-estimate-2',
          );
          corrected = true;
          return http.Response(jsonEncode({
            'data': {
              'id': 'statement-2',
              'estimate_id': 'estimate-2',
              'profile_id': 'profile-1',
              'period_start': '2026-11-01',
              'total_amount': '850.0000',
              'currency_code': 'THB',
              'version': 2,
              'status': 'issued',
            },
          }), 201);
        }
        if (request.url.path == '/api/v1/shift-pay/personal-statements' &&
            request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['estimate_id'], 'estimate-1');
          expect(request.headers['Idempotency-Key'], 'personal-statement-estimate-1');
          issued = true;
          return http.Response(jsonEncode({
            'data': {
              'id': 'statement-1',
              'estimate_id': 'estimate-1',
              'profile_id': 'profile-1',
              'period_start': '2026-11-01',
              'total_amount': '1700.0000',
              'currency_code': 'THB',
              'version': 1,
              'status': 'issued',
            },
          }), 201);
        }
        if (request.url.path == '/api/v1/shift-pay/personal-estimates' &&
            request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['profile_id'], 'profile-1');
          expect(body['period'], '2026-11');
          expect(body['work_items'], hasLength(1));
          created = true;
          return http.Response(jsonEncode({
            'data': {
              'id': 'estimate-1',
              'period_start': '2026-11-01',
              'total_amount': '1700.0000',
              'currency_code': 'THB',
              'line_count': 1,
              'status': 'estimate',
            },
          }), 201);
        }
        return http.Response(jsonEncode({'error': {'message': 'Unexpected request'}}), 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [ShiftPayPersonalEstimateCard(apiClient: client)],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('ประมาณการค่าตอบแทนส่วนตัว'), findsOneWidget);
    expect(find.textContaining('ไม่ใช่ใบสรุปเงินเดือนที่องค์กรอนุมัติ'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('personal-estimate-period')), '2026-11');
    await tester.enterText(find.byKey(const ValueKey('personal-estimate-date')), '2026-11-03');
    await tester.enterText(find.byKey(const ValueKey('personal-estimate-units')), 'NaN');
    await tester.tap(find.text('เพิ่มรายการ'));
    await tester.pumpAndSettle();
    expect(
      find.text('กรุณาระบุจำนวนหน่วยให้มากกว่า 0 และไม่เกิน 1000'),
      findsOneWidget,
    );
    expect(find.text('2026-11-03 • per_shift'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('personal-estimate-units')), '2.0000');
    await tester.tap(find.text('เพิ่มรายการ'));
    await tester.pumpAndSettle();
    expect(find.text('2.0000'), findsNWidgets(2));
    expect(find.text('2026-11-03 • per_shift'), findsOneWidget);

    await tester.ensureVisible(find.text('บันทึกประมาณการ'));
    await tester.tap(find.text('บันทึกประมาณการ'));
    await tester.pumpAndSettle();

    expect(created, isTrue);
    expect(find.textContaining('1700.0000 THB'), findsOneWidget);
    expect(find.textContaining('ไม่ใช่ payroll ที่องค์กรอนุมัติ'), findsNWidgets(2));
    expect(find.text('ออกเอกสารส่วนตัว'), findsNWidgets(2));
    await tester.tap(find.text('ออกเอกสารส่วนตัว').first);
    await tester.pumpAndSettle();
    expect(issued, isTrue);
    expect(find.text('ออกเอกสารแล้ว'), findsOneWidget);
    expect(find.text('ใช้แก้ไขได้'), findsOneWidget);
    expect(find.textContaining('เอกสารส่วนตัวเท่านั้น'), findsOneWidget);
    expect(find.text('ดาวน์โหลด CSV'), findsOneWidget);
    expect(find.text('ดาวน์โหลด PDF'), findsOneWidget);
    expect(find.text('แก้ไขเอกสาร'), findsOneWidget);
    await tester.ensureVisible(find.text('แก้ไขเอกสาร'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('แก้ไขเอกสาร'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('personal-statement-correction-reason')),
      'แก้ไขจำนวนเวร',
    );
    await tester.pumpAndSettle();
    final submitCorrection = find.widgetWithText(
      FilledButton,
      'สร้างฉบับแก้ไข',
    );
    expect(submitCorrection, findsOneWidget);
    expect(tester.widget<FilledButton>(submitCorrection).onPressed, isNotNull);
    // Dismiss the software keyboard so it cannot cover the dialog action.
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(submitCorrection);
    await tester.pumpAndSettle();
    expect(corrected, isTrue);
    // The list endpoint may briefly lag behind the successful correction write.
    // The immutable mutation response must still surface v2 without dropping v1.
    expect(find.textContaining('v1'), findsOneWidget);
    expect(find.textContaining('v2'), findsOneWidget);
    expect(find.text('แก้ไขเอกสาร'), findsNothing);
    client.close();
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_pay/presentation/widgets/shift_work_confirmation_card.dart';

void main() {
  ShiftWorkAssignmentOption assignment() => ShiftWorkAssignmentOption(
    key: '2026-11-28-0',
    employeeId: 'employee-1',
    employeeCode: 'E001',
    employeeLabel: 'Anan Sukjai',
    date: DateTime(2026, 11, 28),
    shiftTypeId: 'night',
    shiftLabel: 'N • Night',
    location: 'Ward A',
  );

  testWidgets('shows backend setup guidance without requesting an identity token', (tester) async {
    var tokenRequests = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: '',
      idTokenProvider: () async {
        tokenRequests++;
        return 'token';
      },
      httpClient: MockClient((request) async {
        fail('No HTTP request should be made for an unconfigured API.');
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShiftWorkConfirmationCard(
            apiClient: client,
            scheduleId: 'roster-1',
            scheduleName: 'November',
            assignments: [assignment()],
          ),
        ),
      ),
    );

    expect(find.text('ยืนยันการปฏิบัติงาน'), findsOneWidget);
    expect(find.text('ต้องเชื่อมต่อ Backend ก่อนจึงจะยืนยันและอนุมัติเวรได้'), findsOneWidget);
    expect(tokenRequests, 0);
    client.close();
  });

  testWidgets('manager can link the current Schedule and approve a pending confirmation', (tester) async {
    final requests = <http.Request>[];
    var queueReads = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' && request.url.path == '/api/v1/organizations') {
          return http.Response(jsonEncode({
            'data': [{
              'id': 'org-1',
              'name': 'Radiology',
              'slug': 'radiology',
              'employee_id': 'EMP-OWNER',
              'role': 'owner',
            }],
          }), 200);
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/work-confirmations')) {
          queueReads++;
          return http.Response(jsonEncode({
            'data': queueReads < 3
                ? [{
                    'id': 'confirmation-1',
                    'employee_id': 'E001',
                    'date': '2026-11-28',
                    'shift_code': 'N',
                    'location': 'Ward A',
                    'task_description': 'Prepare imaging report',
                    'task_units': '5.00',
                    'status': 'pending',
                  }]
                : [],
          }), 200);
        }
        if (request.method == 'PUT' && request.url.path.endsWith('/schedules/roster-1/link')) {
          return http.Response(jsonEncode({
            'data': {
              'organization_id': 'org-1',
              'schedule_id': 'roster-1',
              'schedule_generation': 1,
              'schedule_fingerprint': List.filled(64, 'a').join(),
            },
          }), 201);
        }
        if (request.method == 'POST' && request.url.path.endsWith('/confirmation-1/approve')) {
          expect(jsonDecode(request.body)['accepted_task_units'], '4.50');
          return http.Response(jsonEncode({
            'data': {'id': 'confirmation-1', 'status': 'approved'},
          }), 200);
        }
        return http.Response(
          jsonEncode({'error': {'message': 'Unexpected test request.'}}),
          500,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShiftWorkConfirmationCard(
              apiClient: client,
              scheduleId: 'roster-1',
              scheduleName: 'November roster',
              assignments: [assignment()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Radiology • owner'), findsOneWidget);
    expect(find.text('ผูกตารางเวรนี้กับหน่วยงาน'), findsOneWidget);
    expect(find.textContaining('E001 • 2026-11-28 • N'), findsOneWidget);
    expect(find.text('งาน: Prepare imaging report'), findsOneWidget);
    expect(find.text('จำนวนที่รายงาน: 5.00 หน่วย'), findsOneWidget);

    await tester.tap(find.text('ผูกตารางเวรนี้กับหน่วยงาน'));
    await tester.pumpAndSettle();
    expect(
      requests.any((request) =>
          request.method == 'PUT' &&
          request.url.path == '/api/v1/organizations/org-1/schedules/roster-1/link'),
      isTrue,
    );

    await tester.tap(find.text('อนุมัติ'));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันจำนวนงานที่รับรอง'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '4.50');
    await tester.tap(find.text('ยืนยันจำนวน'));
    await tester.pumpAndSettle();
    expect(
      requests.any((request) =>
          request.method == 'POST' &&
          request.url.path.endsWith('/confirmation-1/approve')),
      isTrue,
    );
    expect(find.text('ไม่มีรายการรออนุมัติ'), findsOneWidget);
    client.close();
  });

  testWidgets('staff sees only their own matching assignments and cannot link or review', (tester) async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' && request.url.path == '/api/v1/organizations') {
          return http.Response(jsonEncode({
            'data': [{
              'id': 'org-1',
              'name': 'Radiology',
              'slug': 'radiology',
              'employee_id': 'E001',
              'role': 'staff',
            }],
          }), 200);
        }
        if (request.method == 'POST' && request.url.path.endsWith('/work-confirmations')) {
          return http.Response(jsonEncode({
            'data': {'id': 'confirmation-1', 'status': 'pending'},
          }), 201);
        }
        return http.Response(jsonEncode({'data': []}), 200);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShiftWorkConfirmationCard(
              apiClient: client,
              scheduleId: 'roster-1',
              scheduleName: 'November roster',
              assignments: [
                assignment(),
                ShiftWorkAssignmentOption(
                  key: '2026-11-28-1',
                  employeeId: 'employee-2',
                  employeeCode: 'E002',
                  employeeLabel: 'Other Person',
                  date: DateTime(2026, 11, 28),
                  shiftTypeId: 'night',
                  shiftLabel: 'N • Night',
                  location: 'Ward A',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ผูกตารางเวรนี้กับหน่วยงาน'), findsNothing);
    expect(find.text('ไม่มีรายการรออนุมัติ'), findsNothing);
    expect(find.textContaining('Anan Sukjai'), findsNothing);

    final dropdowns = find.byType(DropdownButtonFormField<String>);
    expect(dropdowns, findsNWidgets(2));
    await tester.tap(dropdowns.last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Anan Sukjai'), findsOneWidget);
    expect(find.textContaining('Other Person'), findsNothing);
    await tester.tap(find.textContaining('Anan Sukjai').last);
    await tester.pumpAndSettle();

    expect(
      find.text('ชั่วโมงทำงานจริง (กรณีคิดรายชั่วโมง)'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const ValueKey('actual-hours-input')), '7.50');
    await tester.enterText(find.byKey(const ValueKey('task-description-input')), 'Prepare imaging report');
    await tester.enterText(find.byKey(const ValueKey('task-units-input')), '5.00');
    await tester.tap(find.text('ส่งยืนยันการปฏิบัติงาน'));
    await tester.pumpAndSettle();
    final submittedRequest = requests.firstWhere(
      (request) =>
          request.method == 'POST' &&
          request.url.path.endsWith('/work-confirmations'),
    );
    expect(
      jsonDecode(submittedRequest.body)['actual_hours'],
      '7.50',
    );
    expect(
      jsonDecode(submittedRequest.body)['workday_units'],
      isNull,
    );
    expect(jsonDecode(submittedRequest.body)['task_description'], 'Prepare imaging report');
    expect(jsonDecode(submittedRequest.body)['task_units'], '5.00');
    expect(
      requests.any((request) => request.url.path.contains('/approve')),
      isFalse,
    );
    client.close();
  });
}

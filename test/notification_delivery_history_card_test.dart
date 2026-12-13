import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/notifications/presentation/widgets/notification_delivery_history_card.dart';
import 'package:phakphum_calendar/services/web_push_subscription_client.dart';

void main() {
  testWidgets('reports provider acceptance without claiming device display', (
    tester,
  ) async {
    final client = WebPushSubscriptionClient(
      baseUrl: 'https://api.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 7,
                'type': 'shift.transaction.approved',
                'title': 'Shift approved',
                'body': 'Your shift transfer was approved.',
                'status': 'sent',
                'attempts': 1,
                'created_at': '2026-12-07T14:00:00Z',
                'sent_at': '2026-12-07T14:01:00Z',
                'last_error_code': null,
                'delivery_summary': {
                  'total': 1,
                  'sent': 1,
                  'pending': 0,
                  'processing': 0,
                  'failed': 0,
                  'expired': 0,
                  'other': 0,
                },
              },
            ],
            'meta': {
              'current_page': 1,
              'has_more': false,
              'per_page': 20,
              'total': 1,
            },
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationDeliveryHistoryCard(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shift approved'), findsOneWidget);
    expect(
      find.textContaining('ผู้ให้บริการ Push รับคำขอแล้ว •'),
      findsOneWidget,
    );
    expect(
      find.textContaining('ไม่ได้ยืนยันว่าอุปกรณ์แสดงการแจ้งเตือนแล้ว'),
      findsOneWidget,
    );

    client.close();
  });

  testWidgets('explains when notification history is unavailable in local mode', (
    tester,
  ) async {
    final client = WebPushSubscriptionClient(
      baseUrl: '',
      idTokenProvider: () async => null,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationDeliveryHistoryCard(client: client),
        ),
      ),
    );

    expect(
      find.textContaining('ต้องใช้ Organization Backend'),
      findsOneWidget,
    );
    client.close();
  });
}

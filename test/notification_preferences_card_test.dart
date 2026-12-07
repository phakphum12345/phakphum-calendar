import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/features/notifications/presentation/widgets/notification_preferences_card.dart';
import 'package:phakphum_calendar/services/web_push_subscription_client.dart';

void main() {
  testWidgets('loads and persists category preferences', (tester) async {
    var putCalled = false;
    final client = WebPushSubscriptionClient(
      baseUrl: 'https://api.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'category': 'shift_transactions',
                  'label': 'Shift transaction updates',
                  'description': 'Transfer updates.',
                  'enabled': true,
                  'default_enabled': true,
                },
                {
                  'category': 'calendar_sync',
                  'label': 'Calendar sync updates',
                  'description': 'Calendar updates.',
                  'enabled': true,
                  'default_enabled': true,
                },
                {
                  'category': 'system_updates',
                  'label': 'System updates',
                  'description': 'Service announcements.',
                  'enabled': false,
                  'default_enabled': false,
                },
              ],
            }),
            200,
          );
        }
        expect(request.method, 'PUT');
        expect(
          jsonDecode(request.body),
          {'preferences': {'shift_transactions': false}},
        );
        putCalled = true;
        return http.Response(
          jsonEncode({
            'data': [
              {
                'category': 'shift_transactions',
                'label': 'Shift transaction updates',
                'description': 'Transfer updates.',
                'enabled': false,
                'default_enabled': true,
              },
              {
                'category': 'calendar_sync',
                'label': 'Calendar sync updates',
                'description': 'Calendar updates.',
                'enabled': true,
                'default_enabled': true,
              },
              {
                'category': 'system_updates',
                'label': 'System updates',
                'description': 'Service announcements.',
                'enabled': false,
                'default_enabled': false,
              },
            ],
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotificationPreferencesCard(client: client)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shift transaction updates'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(3));

    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();

    expect(putCalled, isTrue);
    expect(find.text('Shift transaction updates'), findsOneWidget);
    client.close();
  });

  testWidgets('explains that preferences need the organization backend', (
    tester,
  ) async {
    final client = WebPushSubscriptionClient(
      baseUrl: '',
      idTokenProvider: () async => null,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotificationPreferencesCard(client: client)),
      ),
    );

    expect(
      find.textContaining('ต้องใช้ Organization Backend'),
      findsOneWidget,
    );
    client.close();
  });
}

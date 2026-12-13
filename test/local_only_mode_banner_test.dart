import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/ui/local_only_mode_banner.dart';

void main() {
  testWidgets('explains local-only storage in Thai', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('th'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('th'), Locale('en')],
        home: Scaffold(body: LocalOnlyModeBanner()),
      ),
    );

    expect(find.textContaining('โหมดใช้งานในเครื่อง'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
  });

  testWidgets('explains local-only storage in English', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('th'), Locale('en')],
        home: Scaffold(body: LocalOnlyModeBanner()),
      ),
    );

    expect(find.textContaining('Local-only mode'), findsOneWidget);
  });
  testWidgets(
    'distinguishes configured Shift Pay endpoint from confirmed connectivity',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('th'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: [Locale('th'), Locale('en')],
          home: Scaffold(
            body: LocalOnlyModeBanner(shiftPayBackendConfigured: true),
          ),
        ),
      );

      expect(
        find.textContaining('ตารางในเครื่อง · เงินเวรตั้งค่า Backend แล้ว'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, contains('ตั้งค่าปลายทาง Backend'));
      expect(tooltip.message, isNot(contains('บันทึกผ่าน Backend')));
    },
  );

}

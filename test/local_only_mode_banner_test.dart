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
        supportedLocales: GlobalMaterialLocalizations.supportedLocales,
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
        supportedLocales: GlobalMaterialLocalizations.supportedLocales,
        home: Scaffold(body: LocalOnlyModeBanner()),
      ),
    );

    expect(find.textContaining('Local-only mode'), findsOneWidget);
  });
}

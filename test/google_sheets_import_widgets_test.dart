import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/l10n/l10n.dart';
import 'package:phakphum_calendar/services/drive_ownership_service.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/widgets/google_sheets_import_widgets.dart';

void main() {
  testWidgets('Google Sheets picker describes account access, not ownership', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OwnedGoogleSheetPickerDialog(
            sheets: [
              RecentOwnedSheet(
                id: 'shared-sheet',
                name: 'Shared roster',
                url: 'https://docs.google.com/spreadsheets/d/shared-sheet',
              ),
            ],
          ),
        ),
      ),
    );

    expect(
      find.text('Only Google Sheets the signed-in account can access are shown.'),
      findsOneWidget,
    );
    expect(find.text('Shared roster'), findsOneWidget);
    expect(find.textContaining('owned by'), findsNothing);
  });

  test('English and Thai copy both describe readable shared Sheets', () {
    expect(
      localizationsForLocale(const Locale('en')).ownedGoogleSheetsOnly,
      'Only Google Sheets the signed-in account can access are shown.',
    );
    expect(
      localizationsForLocale(const Locale('th')).ownedGoogleSheetsOnly,
      'แสดงเฉพาะ Google Sheets ที่บัญชี Google ซึ่งเข้าสู่ระบบมีสิทธิ์เข้าถึง',
    );
    expect(
      localizationsForLocale(const Locale('th')).noOwnedGoogleSheets,
      'ไม่พบ Google Sheets ที่บัญชีนี้มีสิทธิ์เข้าถึง',
    );
  });
}

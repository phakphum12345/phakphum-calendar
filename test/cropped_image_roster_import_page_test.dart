import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/pages/cropped_image_roster_import_page.dart';

void main() {
  testWidgets('offers both gallery selection and camera capture paths', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: CroppedImageRosterImportPage()),
    );

    expect(find.text('เลือกจากคลังรูป'), findsOneWidget);
    expect(find.text('ถ่ายภาพ'), findsOneWidget);
    expect(find.byIcon(Icons.photo_library_outlined), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(OutlinedButton), findsOneWidget);
  });
}

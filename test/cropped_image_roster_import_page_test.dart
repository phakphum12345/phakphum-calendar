import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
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

  test('exposes OCR geometry while the reviewed text is unchanged', () {
    final capture = CroppedImageRosterCapture(
      text: 'A',
      sourceFingerprint: 'sha256:crop',
      sourceFileName: 'roster.png',
      ocrResult: RosterOcrResult(
        text: 'A',
        observations: [
          RosterOcrObservation(
            text: 'A',
            bounds: RosterSourceBounds(
              left: 0.1,
              top: 0.1,
              right: 0.2,
              bottom: 0.2,
            ),
          ),
        ],
      ),
      ocrGeometryMatchesText: true,
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'sha256:original',
        croppedFingerprint: 'sha256:crop',
        originalWidth: 100,
        originalHeight: 100,
        croppedWidth: 80,
        croppedHeight: 80,
        cropRectInOriginalImage: null,
      ),
    );

    expect(capture.currentTextSourceObservations, hasLength(1));
    expect(capture.currentTextSourceObservations.single.text, 'A');
  });

  test('retains raw OCR evidence but withholds geometry after text edits', () {
    final capture = CroppedImageRosterCapture(
      text: 'Corrected text',
      sourceFingerprint: 'sha256:crop',
      sourceFileName: 'roster.png',
      ocrResult: RosterOcrResult(
        text: 'Original OCR text',
        observations: [
          RosterOcrObservation(
            text: 'A',
            bounds: RosterSourceBounds(
              left: 0.1,
              top: 0.1,
              right: 0.2,
              bottom: 0.2,
            ),
          ),
        ],
      ),
      ocrGeometryMatchesText: false,
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'sha256:original',
        croppedFingerprint: 'sha256:crop',
        originalWidth: 100,
        originalHeight: 100,
        croppedWidth: 80,
        croppedHeight: 80,
        cropRectInOriginalImage: null,
      ),
    );

    expect(capture.ocrResult.sourceObservations, hasLength(1));
    expect(capture.currentTextSourceObservations, isEmpty);
  });

}

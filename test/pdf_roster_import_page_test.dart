import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printing/printing.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_page_rasterizer.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/pages/pdf_roster_import_page.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  testWidgets('keeps PDF pages separate and invalidates edited-page OCR geometry', (tester) async {
    final backend = _FakePdfRasterBackend([
      _pixel(1, 1, [255, 0, 0, 255]),
      _pixel(1, 1, [0, 255, 0, 255]),
    ]);
    final navigatorKey = GlobalKey<NavigatorState>();
    PdfRosterImportCapture? result;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<PdfRosterImportCapture>(
                  MaterialPageRoute(
                    builder: (_) => PdfRosterImportPage(
                      rasterizer: PdfRosterPageRasterizer(backend: backend),
                      filePicker: () async => ImportFile(
                        name: 'roster.pdf',
                        bytes: Uint8List.fromList([37, 80, 68, 70]),
                      ),
                      ocrRecognizer: (_) async => RosterOcrResult(
                        text: 'Employee | 01/12/2569 | 02/12/2569\nA Person | N | OFF',
                        observations: [
                          RosterOcrObservation(
                            id: 'provider-word-1',
                            text: '01/12/2569',
                            bounds: RosterSourceBounds(
                              left: 0.1,
                              top: 0.1,
                              right: 0.3,
                              bottom: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกไฟล์ PDF'));
    await tester.pump();
    // PdfRaster.toPng may use engine-backed asynchronous image encoding.
    // Let real asynchronous work complete, then pump the resulting UI state;
    // do not wait for the indeterminate loading animation to settle.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    expect(
      find.text('หน้า 1 • 1 × 1'),
      findsOneWidget,
      reason: 'PDF import did not render its first page. Visible text: '
          '${tester.widgetList<Text>(find.byType(Text)).map((item) => item.data ?? item.textSpan?.toPlainText()).join(' | ')}',
    );
    await tester.pumpAndSettle();

    expect(find.text('หน้า 1 • 1 × 1'), findsOneWidget);
    expect(find.text('หน้า 2 • 1 × 1'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.enterText(
      find.byType(TextField).at(1),
      'Employee | 03/12/2569 | 04/12/2569\nB Person | D | E',
    );
    await tester.pump();
    expect(find.textContaining('ระบบจะไม่นำพิกัด OCR เดิม'), findsOneWidget);

    await tester.tap(find.text('ส่งทุกหน้าเข้าตรวจสอบ Grid'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.pages, hasLength(2));
    expect(result!.pageImages, hasLength(2));
    expect(result!.pages.map((page) => page.pageIndex), [0, 1]);
    expect(result!.pages.first.sourceObservations, hasLength(1));
    expect(result!.pages.last.sourceObservations, isEmpty);
    expect(result!.sourceFingerprint, startsWith('sha256:'));
  });
}

PdfRaster _pixel(int width, int height, List<int> rgba) =>
    PdfRaster(width, height, Uint8List.fromList(rgba));

class _FakePdfRasterBackend implements PdfRosterRasterBackend {
  _FakePdfRasterBackend(this.pages);

  final List<PdfRaster> pages;

  @override
  Stream<PdfRaster> raster(Uint8List document, {required double dpi}) =>
      Stream.fromIterable(pages);
}

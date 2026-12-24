import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_page_rasterizer.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_text_layer_extractor.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/pages/pdf_roster_import_page.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  testWidgets('rejects an oversized PDF before extraction and rasterization', (tester) async {
    final rasterizer = _FixedPdfPageRasterizer(const []);
    final extractor = _FakePdfRosterTextLayerExtractor(
      PdfRosterTextLayerExtraction(pages: const [], warnings: const []),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PdfRosterImportPage(
          maxPdfDocumentBytes: 4,
          rasterizer: rasterizer,
          textLayerExtractor: extractor,
          filePicker: () async => ImportFile(
            name: 'oversized.pdf',
            bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
          ),
        ),
      ),
    );

    await tester.tap(find.text('เลือกไฟล์ PDF'));
    await tester.pumpAndSettle();

    expect(find.textContaining('ไฟล์ PDF มีขนาดเกินขีดจำกัด'), findsOneWidget);
    expect(extractor.calls, 0);
    expect(rasterizer.calls, 0);
  });

  testWidgets('cancels PDF text extraction when the import page is dismissed', (tester) async {
    final rasterizer = _FixedPdfPageRasterizer(const []);
    final extractor = _BlockingPdfRosterTextLayerExtractor();

    await tester.pumpWidget(
      MaterialApp(
        home: PdfRosterImportPage(
          rasterizer: rasterizer,
          textLayerExtractor: extractor,
          filePicker: () async => ImportFile(
            name: 'roster.pdf',
            bytes: Uint8List.fromList([37, 80, 68, 70]),
          ),
        ),
      ),
    );

    await tester.tap(find.text('เลือกไฟล์ PDF'));
    await tester.pump();
    expect(extractor.started, isTrue);
    expect(extractor.cancellationSignal, isNotNull);

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pumpAndSettle();

    expect(extractor.cancelled, isTrue);
    expect(rasterizer.calls, 0);
  });

  testWidgets('uses PDF text layer per page and falls back to OCR for scanned pages', (tester) async {
    var ocrCalls = 0;
    const sourceFingerprint = 'sha256:pdf-fixture';
    final rasterizer = _FixedPdfPageRasterizer([
      for (var index = 0; index < 2; index++)
        RosterPdfPageImage(
          pageIndex: index,
          width: 1,
          height: 1,
          pngBytes: Uint8List(0),
          sourceFingerprint: sourceFingerprint,
          pageFingerprint: 'sha256:page-$index',
        ),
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
                      rasterizer: rasterizer,
                      textLayerExtractor: _FakePdfRosterTextLayerExtractor(
                        PdfRosterTextLayerExtraction(
                          pages: [
                            PdfRosterTextLayerPage(
                              pageIndex: 0,
                              widthPoints: 1,
                              heightPoints: 1,
                              fullText:
                                  'Employee | 01/12/2569 | 02/12/2569\n'
                                  'A Person | N | OFF',
                              fragments: [
                                PdfRosterTextFragment(
                                  id: 'pdf-text-page-1-fragment-0',
                                  text: '01/12/2569',
                                  start: 12,
                                  end: 22,
                                  bounds: RosterSourceBounds(
                                    left: 0.1,
                                    top: 0.1,
                                    right: 0.3,
                                    bottom: 0.2,
                                  ),
                                ),
                              ],
                            ),
                            const PdfRosterTextLayerPage(
                              pageIndex: 1,
                              widthPoints: 1,
                              heightPoints: 1,
                              fullText: '',
                              fragments: [],
                            ),
                          ],
                          warnings: const [],
                        ),
                      ),
                      filePicker: () async => ImportFile(
                        name: 'roster.pdf',
                        bytes: Uint8List.fromList([37, 80, 68, 70]),
                      ),
                      ocrRecognizer: (_) async {
                        ocrCalls++;
                        return RosterOcrResult(
                          text:
                              'Employee | 03/12/2569 | 04/12/2569\n'
                              'B Person | D | E',
                          observations: [
                            RosterOcrObservation(
                              id: 'ocr-page-2-date',
                              text: '03/12/2569',
                              bounds: RosterSourceBounds(
                                left: 0.2,
                                top: 0.1,
                                right: 0.4,
                                bottom: 0.2,
                              ),
                            ),
                          ],
                        );
                      },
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
    await tester.pumpAndSettle();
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
    expect(ocrCalls, 1, reason: 'the text-layer page should not invoke OCR');

    await tester.enterText(
      find.byType(TextField).at(1),
      'Employee | 03/12/2569 | 04/12/2569\nB Person | D | E (corrected)',
    );
    await tester.pump();
    expect(find.textContaining('ระบบจะไม่นำพิกัด PDF/OCR เดิม'), findsOneWidget);

    await tester.tap(find.text('ส่งทุกหน้าเข้าตรวจสอบ Grid'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.pages, hasLength(2));
    expect(result!.pageImages, hasLength(2));
    expect(result!.pages.map((page) => page.pageIndex), [0, 1]);
    expect(result!.pages.first.sourceObservations, hasLength(1));
    expect(
      result!.pages.first.sourceObservations.single.id,
      'pdf-text-page-1-fragment-0',
    );
    expect(
      result!.pages.first.sourceObservations.single.coordinateSpace,
      'pdf_page_0_normalized_top_left',
    );
    expect(result!.pages.first.sourceObservations.single.pageIndex, 0);
    expect(result!.pages.last.sourceObservations, isEmpty);
    expect(
      result!.pages.map((page) => page.extractionMethod),
      [
        PdfRosterPageExtractionMethod.pdfTextLayer,
        PdfRosterPageExtractionMethod.ocrFallback,
      ],
    );
    expect(result!.sourceFingerprint, startsWith('sha256:'));
  });

  testWidgets(
    'falls back to OCR when document-level PDF text extraction is unavailable',
    (tester) async {
      var ocrCalls = 0;
      final rasterizer = _FixedPdfPageRasterizer([
        RosterPdfPageImage(
          pageIndex: 0,
          width: 1,
          height: 1,
          pngBytes: Uint8List(0),
          sourceFingerprint: 'sha256:pdfium-unavailable',
          pageFingerprint: 'sha256:pdfium-unavailable-page-0',
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: PdfRosterImportPage(
            rasterizer: rasterizer,
            textLayerExtractor: _FailingPdfRosterTextLayerExtractor(),
            filePicker: () async => ImportFile(
              name: 'fallback.pdf',
              bytes: Uint8List.fromList([37, 80, 68, 70]),
            ),
            ocrRecognizer: (_) async {
              ocrCalls++;
              return RosterOcrResult(
                text: 'Fallback roster from OCR',
                observations: const [],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('เลือกไฟล์ PDF'));
      await tester.pumpAndSettle();

      expect(ocrCalls, 1);
      expect(rasterizer.calls, 1);
      expect(
        tester.widgetList<TextField>(find.byType(TextField)).single.controller?.text,
        'Fallback roster from OCR',
      );
      expect(
        find.textContaining('PDF text layer ใช้งานไม่ได้ จึงใช้ OCR จากภาพแทน'),
        findsOneWidget,
      );
    },
  );


  testWidgets('replacing a PDF discards old text geometry and returns only new revision evidence', (tester) async {
    var revision = 0;
    final rasterizer = _RevisionPdfPageRasterizer();
    final navigatorKey = GlobalKey<NavigatorState>();
    PdfRosterImportCapture? capture;

    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      home: Builder(builder: (context) => TextButton(
        onPressed: () async {
          capture = await Navigator.of(context).push<PdfRosterImportCapture>(
            MaterialPageRoute(builder: (_) => PdfRosterImportPage(
              rasterizer: rasterizer,
              textLayerExtractor: _RevisionPdfTextExtractor(),
              filePicker: () async {
                revision++;
                return ImportFile(
                  name: 'roster.pdf',
                  bytes: Uint8List.fromList([revision]),
                );
              },
            )),
          );
        },
        child: const Text('open revision test'),
      )),
    ));
    await tester.tap(find.text('open revision test'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกไฟล์ PDF'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'revision 1');
    expect(find.textContaining('วิธีอ่าน: PDF text layer'), findsOneWidget);

    await tester.tap(find.text('เลือกไฟล์ PDF'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'revision 2');
    expect(find.textContaining('วิธีอ่าน: PDF text layer'), findsOneWidget);

    await tester.tap(find.text('ส่งทุกหน้าเข้าตรวจสอบ Grid'));
    await tester.pumpAndSettle();
    expect(capture, isNotNull);
    expect(capture!.sourceFingerprint, 'sha256:source-2');
    expect(capture!.pageImages.single.pageFingerprint, 'sha256:page-2');
    expect(capture!.pages.single.recognizedText, 'revision 2');
    expect(capture!.pages.single.sourceObservations.single.id, 'revision-2');
    expect(capture!.pages.single.sourceObservations.single.text, 'revision 2');
    expect(capture!.pages.single.sourceObservations.single.pageIndex, 0);
    expect(capture!.pages.single.extractionMethod,
        PdfRosterPageExtractionMethod.pdfTextLayer);
  });

}


class _RevisionPdfPageRasterizer extends PdfRosterPageRasterizer {
  @override
  Future<List<RosterPdfPageImage>> rasterize(
    Uint8List document, {double dpi = 144}
  ) async {
    final revision = document.single;
    return [RosterPdfPageImage(
      pageIndex: 0,
      width: 1,
      height: 1,
      pngBytes: Uint8List(0),
      sourceFingerprint: 'sha256:source-$revision',
      pageFingerprint: 'sha256:page-$revision',
    )];
  }
}

class _RevisionPdfTextExtractor implements PdfRosterTextLayerExtractor {
  @override
  Future<PdfRosterTextLayerExtraction> extract(
    Uint8List document, {
    required String sourceName,
    Future<void>? cancellationSignal,
  }) async {
    final revision = document.single;
    return PdfRosterTextLayerExtraction(
      pages: [PdfRosterTextLayerPage(
        pageIndex: 0,
        widthPoints: 1,
        heightPoints: 1,
        fullText: 'revision $revision',
        fragments: [PdfRosterTextFragment(
          id: 'revision-$revision',
          text: 'revision $revision',
          start: 0,
          end: 10,
          bounds: const RosterSourceBounds(
            left: 0.1, top: 0.1, right: 0.8, bottom: 0.2,
          ),
        )],
      )],
      warnings: const [],
    );
  }
}

class _FailingPdfRosterTextLayerExtractor
    implements PdfRosterTextLayerExtractor {
  @override
  Future<PdfRosterTextLayerExtraction> extract(
    Uint8List document, {
    required String sourceName,
    Future<void>? cancellationSignal,
  }) async {
    throw StateError('PDFium native module unavailable');
  }
}

class _FakePdfRosterTextLayerExtractor
    implements PdfRosterTextLayerExtractor {
  _FakePdfRosterTextLayerExtractor(this.result);

  final PdfRosterTextLayerExtraction result;
  int calls = 0;

  @override
  Future<PdfRosterTextLayerExtraction> extract(
    Uint8List document, {
    required String sourceName,
    Future<void>? cancellationSignal,
  }) async {
    calls++;
    return result;
  }
}

class _FixedPdfPageRasterizer extends PdfRosterPageRasterizer {
  _FixedPdfPageRasterizer(this.pages);

  final List<RosterPdfPageImage> pages;
  int calls = 0;

  @override
  Future<List<RosterPdfPageImage>> rasterize(
    Uint8List document, {
    double dpi = 144,
  }) async {
    calls++;
    return pages;
  }
}

class _BlockingPdfRosterTextLayerExtractor
    implements PdfRosterTextLayerExtractor {
  bool started = false;
  bool cancelled = false;
  Future<void>? cancellationSignal;

  @override
  Future<PdfRosterTextLayerExtraction> extract(
    Uint8List document, {
    required String sourceName,
    Future<void>? cancellationSignal,
  }) {
    started = true;
    this.cancellationSignal = cancellationSignal;
    final completer = Completer<PdfRosterTextLayerExtraction>();
    cancellationSignal!.then((_) {
      cancelled = true;
      completer.completeError(
        const PdfRosterTextLayerCancelledException(),
      );
    });
    return completer.future;
  }
}

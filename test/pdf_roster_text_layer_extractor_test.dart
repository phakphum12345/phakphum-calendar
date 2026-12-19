import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_text_layer_extractor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getTemporaryDirectory') {
        return Directory.systemTemp.path;
      }
      throw MissingPluginException(
        'Unsupported path_provider method: ${call.method}',
      );
    });
  });
  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
  });
  test('extracts page-scoped text fragments with normalized top-left bounds', () async {
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (_) => pw.Padding(
          padding: const pw.EdgeInsets.all(24),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('TOP ANCHOR - Employee - 01/12/2569'),
              pw.Spacer(),
              pw.Text('BOTTOM ANCHOR - A Person - Night'),
            ],
          ),
        ),
      ),
    );
    document.addPage(
      pw.Page(
        pageFormat: pdf.PdfPageFormat.a4.landscape,
        build: (_) => pw.Center(
          child: pw.Text('Roster employee page two'),
        ),
      ),
    );

    final bytes = Uint8List.fromList(await document.save());
    final result = await const PdfrxPdfRosterTextLayerExtractor().extract(
      bytes,
      sourceName: 'two-page-text-roster.pdf',
    );

    expect(result.pages, hasLength(2));
    expect(result.pages.map((page) => page.pageIndex), [0, 1]);
    expect(result.pages[0].fullText, contains('TOP ANCHOR - Employee'));
    expect(result.pages[0].fullText, contains('BOTTOM ANCHOR - A Person'));
    expect(result.pages[1].fullText, contains('Roster employee page two'));
    expect(result.pages.every((page) => page.hasUsableTextLayer), isTrue);

    final topAnchor = result.pages.first.fragments.firstWhere(
      (fragment) => fragment.text.contains('TOP ANCHOR'),
    );
    final bottomAnchor = result.pages.first.fragments.firstWhere(
      (fragment) => fragment.text.contains('BOTTOM ANCHOR'),
    );
    expect(
      topAnchor.bounds.top,
      lessThan(bottomAnchor.bounds.top),
      reason: 'PDFium bottom-left coordinates must be transformed to top-left.',
    );
    final first = result.pages.first.fragments.firstWhere(
      (fragment) => fragment.text.contains('Employee'),
    );
    final second = result.pages.last.fragments.firstWhere(
      (fragment) => fragment.text.contains('Roster'),
    );
    expect(first.id, startsWith('pdf-text-page-1-fragment-'));
    expect(second.id, startsWith('pdf-text-page-2-fragment-'));
    expect(first.end, greaterThan(first.start));
    expect(second.end, greaterThan(second.start));
    expect(
      result.pages[0].fullText.substring(first.start, first.end),
      first.text,
    );
    expect(
      result.pages[1].fullText.substring(second.start, second.end),
      second.text,
    );

    for (final fragment in [...result.pages[0].fragments, ...result.pages[1].fragments]) {
      expect(fragment.bounds.left, inInclusiveRange(0, 1));
      expect(fragment.bounds.top, inInclusiveRange(0, 1));
      expect(fragment.bounds.right, inInclusiveRange(0, 1));
      expect(fragment.bounds.bottom, inInclusiveRange(0, 1));
      expect(fragment.bounds.right, greaterThan(fragment.bounds.left));
      expect(fragment.bounds.bottom, greaterThan(fragment.bounds.top));
    }
    expect(
      result.pages[0].widthPoints / result.pages[0].heightPoints,
      lessThan(1),
    );
    expect(
      result.pages[1].widthPoints / result.pages[1].heightPoints,
      greaterThan(1),
    );
  });

  test('enforces document byte limit before initializing PDFium', () async {
    const extractor = PdfrxPdfRosterTextLayerExtractor(
      maxDocumentBytes: 4,
    );
    await expectLater(
      extractor.extract(
        Uint8List.fromList([1, 2, 3, 4, 5]),
        sourceName: 'oversized.pdf',
      ),
      throwsArgumentError,
    );
  });

  test('fails closed when the PDF text layer exceeds a page character limit', () async {
    final document = pw.Document();
    document.addPage(
      pw.Page(
        build: (_) => pw.Center(
          child: pw.Text('This is a long PDF text layer page'),
        ),
      ),
    );

    final result = await const PdfrxPdfRosterTextLayerExtractor(
      maxCharactersPerPage: 8,
    ).extract(
      Uint8List.fromList(await document.save()),
      sourceName: 'long-text.pdf',
    );

    expect(result.pages, hasLength(1));
    expect(result.pages.single.hasUsableTextLayer, isFalse);
    expect(result.pages.single.fragments, isEmpty);
    expect(result.pages.single.failure, contains('character limit'));
    expect(result.warnings, hasLength(1));
  });
}

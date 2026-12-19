import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_text_layer_extractor.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PDFium extracts page-scoped text fragments with normalized top-left bounds',
    (tester) async {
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

      final result = await const PdfrxPdfRosterTextLayerExtractor().extract(
        Uint8List.fromList(await document.save()),
        sourceName: 'two-page-text-roster.pdf',
      );

      expect(result.pages, hasLength(2));
      expect(result.pages.map((page) => page.pageIndex), [0, 1]);
      expect(result.pages[0].fullText, contains('TOP ANCHOR - Employee'));
      expect(result.pages[0].fullText, contains('BOTTOM ANCHOR - A Person'));
      expect(result.pages[1].fullText, contains('Roster employee page two'));
      expect(result.pages.every((page) => page.hasUsableTextLayer), isTrue);

      final firstPageFragments = result.pages.first.fragments;
      final topAnchor = firstPageFragments.reduce(
        (topmost, fragment) =>
            fragment.bounds.top < topmost.bounds.top ? fragment : topmost,
      );
      final bottomAnchor = firstPageFragments.reduce(
        (bottommost, fragment) =>
            fragment.bounds.top > bottommost.bounds.top
                ? fragment
                : bottommost,
      );
      expect(
        topAnchor.bounds.top,
        lessThan(bottomAnchor.bounds.top),
        reason: 'PDFium bottom-left coordinates must be transformed to top-left.',
      );

      final first = firstPageFragments.first;
      final second = result.pages.last.fragments.first;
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

      for (final fragment in [
        ...result.pages[0].fragments,
        ...result.pages[1].fragments,
      ]) {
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
    },
  );

  testWidgets(
    'PDFium fails closed when the text layer exceeds a page character limit',
    (tester) async {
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
    },
  );
}
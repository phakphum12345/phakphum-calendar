import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_page_rasterizer.dart';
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

      final documentBytes = Uint8List.fromList(await document.save());
      final result = await const PdfrxPdfRosterTextLayerExtractor().extract(
        documentBytes,
        sourceName: 'two-page-text-roster.pdf',
      );
      final rasterPages = await const PdfRosterPageRasterizer().rasterize(
        documentBytes,
        dpi: 72,
      );

      expect(result.pages, hasLength(2));
      expect(rasterPages, hasLength(2));
      for (var pageIndex = 0; pageIndex < result.pages.length; pageIndex++) {
        expect(
          rasterPages[pageIndex].width,
          closeTo(result.pages[pageIndex].widthPoints, 1),
          reason: 'Raster and text anchors must share PDFium page width.',
        );
        expect(
          rasterPages[pageIndex].height,
          closeTo(result.pages[pageIndex].heightPoints, 1),
          reason: 'Raster and text anchors must share PDFium page height.',
        );
        expect(
          result.pages[pageIndex].matchesRaster(
            rasterWidth: rasterPages[pageIndex].width,
            rasterHeight: rasterPages[pageIndex].height,
            dpi: 72,
          ),
          isTrue,
          reason: 'Both physical page dimensions must match the rendered page.',
        );
        expect(
          result.pages[pageIndex].matchesRaster(
            rasterWidth: (rasterPages[pageIndex].width * 1.2).round(),
            rasterHeight: (rasterPages[pageIndex].height * 1.2).round(),
            dpi: 72,
          ),
          isFalse,
          reason: 'A same-aspect-ratio raster at a different scale must fail closed.',
        );
      }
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

      // Compare the outer text pixels in the actual PDFium raster against the
      // normalized PDFium text anchors. Both paths must use the same page
      // transform, not merely pages with a coincidentally matching aspect ratio.
      final rasterImage = img.decodePng(rasterPages.first.pngBytes)!;
      final darkPixelRows = <int>[];
      for (var y = 0; y < rasterImage.height; y++) {
        var hasTextPixel = false;
        for (var x = 0; x < rasterImage.width; x++) {
          final pixel = rasterImage.getPixel(x, y);
          if (pixel.r < 160 && pixel.g < 160 && pixel.b < 160) {
            hasTextPixel = true;
            break;
          }
        }
        if (hasTextPixel) darkPixelRows.add(y);
      }
      expect(darkPixelRows, isNotEmpty);
      expect(
        darkPixelRows.first / rasterImage.height,
        closeTo(topAnchor.bounds.top, 0.04),
        reason: 'Top text anchor must align with the first rendered text pixels.',
      );
      expect(
        (darkPixelRows.last + 1) / rasterImage.height,
        closeTo(bottomAnchor.bounds.bottom, 0.04),
        reason: 'Bottom text anchor must align with the last rendered text pixels.',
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
      expect(result.pages.single.failure, contains('preflight limit'));
      expect(result.warnings, hasLength(1));
    },
  );
}
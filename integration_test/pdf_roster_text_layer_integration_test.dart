import 'dart:convert';
import 'dart:io';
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


  testWidgets(
    'PDFium aligns text pixels for every rotation and offset CropBox',
    (tester) async {
      const mediaWidth = 400.0;
      const mediaHeight = 600.0;
      const cropLeft = 40;
      const cropBottom = 60;
      const cropRight = 360;
      const cropTop = 540;
      const cropWidth = cropRight - cropLeft;
      const cropHeight = cropTop - cropBottom;
      const rotations = [0, 90, 180, 270];
      final document = pw.Document();
      for (var pageIndex = 0; pageIndex < rotations.length; pageIndex++) {
        document.addPage(
          pw.Page(
            pageFormat: const pdf.PdfPageFormat(
              mediaWidth,
              mediaHeight,
              marginAll: 0,
            ),
            build: (_) => pw.Align(
              alignment: pw.Alignment.topLeft,
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(left: 100, top: 100),
                child: pw.Text('ROTATION $pageIndex'),
              ),
            ),
          ),
        );
      }

      // Inject actual PDF page dictionary entries after widget layout. This
      // creates a non-default offset CropBox and /Rotate metadata while
      // preserving the original 400 × 600 point MediaBox.
      final documentBytes = _withPageTransforms(
        Uint8List.fromList(await document.save()),
        rotations: rotations,
        cropBox: const [cropLeft, cropBottom, cropRight, cropTop],
      );
      const extractor = PdfrxPdfRosterTextLayerExtractor();
      const rasterizer = PdfRosterPageRasterizer();
      final result = await extractor.extract(
        documentBytes,
        sourceName: 'rotated-offset-cropbox-roster.pdf',
      );
      final rasterPages = await rasterizer.rasterize(
        documentBytes,
        dpi: 72,
      );

      expect(result.pages, hasLength(rotations.length));
      expect(rasterPages, hasLength(rotations.length));
      for (var pageIndex = 0; pageIndex < rotations.length; pageIndex++) {
        final isQuarterTurn = rotations[pageIndex] == 90 ||
            rotations[pageIndex] == 270;
        final expectedWidth = isQuarterTurn ? cropHeight : cropWidth;
        final expectedHeight = isQuarterTurn ? cropWidth : cropHeight;
        final page = result.pages[pageIndex];
        final raster = rasterPages[pageIndex];

        // PDF text extraction order may be reversed for upside-down pages;
        // assert the source label and page index independently while keeping
        // the pixel-to-fragment geometry checks below strict.
        expect(page.fullText, contains('ROTATION'));
        expect(page.fullText, contains('$pageIndex'));
        expect(page.widthPoints, closeTo(expectedWidth, 1));
        expect(page.heightPoints, closeTo(expectedHeight, 1));
        expect(raster.width, closeTo(expectedWidth, 1));
        expect(raster.height, closeTo(expectedHeight, 1));
        expect(
          page.matchesRaster(
            rasterWidth: raster.width,
            rasterHeight: raster.height,
            dpi: 72,
          ),
          isTrue,
          reason: 'CropBox and Rotate must affect text and raster identically.',
        );

        final image = img.decodePng(raster.pngBytes)!;
        var pixelLeft = image.width;
        var pixelTop = image.height;
        var pixelRight = -1;
        var pixelBottom = -1;
        for (var y = 0; y < image.height; y++) {
          for (var x = 0; x < image.width; x++) {
            final pixel = image.getPixel(x, y);
            if (pixel.r < 160 && pixel.g < 160 && pixel.b < 160) {
              if (x < pixelLeft) {
                pixelLeft = x;
              }
              if (y < pixelTop) {
                pixelTop = y;
              }
              if (x > pixelRight) {
                pixelRight = x;
              }
              if (y > pixelBottom) {
                pixelBottom = y;
              }
            }
          }
        }
        expect(pixelRight, greaterThanOrEqualTo(pixelLeft));
        expect(pixelBottom, greaterThanOrEqualTo(pixelTop));

        var textLeft = 1.0;
        var textTop = 1.0;
        var textRight = 0.0;
        var textBottom = 0.0;
        for (final fragment in page.fragments) {
          if (fragment.bounds.left < textLeft) {
            textLeft = fragment.bounds.left;
          }
          if (fragment.bounds.top < textTop) {
            textTop = fragment.bounds.top;
          }
          if (fragment.bounds.right > textRight) {
            textRight = fragment.bounds.right;
          }
          if (fragment.bounds.bottom > textBottom) {
            textBottom = fragment.bounds.bottom;
          }
        }
        expect(page.fragments, isNotEmpty);
        expect(
          pixelLeft / image.width,
          closeTo(textLeft, 0.05),
          reason: 'Left pixel edge must match the rotated text anchor.',
        );
        expect(
          pixelTop / image.height,
          closeTo(textTop, 0.05),
          reason: 'Top pixel edge must match the rotated text anchor.',
        );
        expect(
          (pixelRight + 1) / image.width,
          closeTo(textRight, 0.05),
          reason: 'Right pixel edge must match the rotated text anchor.',
        );
        expect(
          (pixelBottom + 1) / image.height,
          closeTo(textBottom, 0.05),
          reason: 'Bottom pixel edge must match the rotated text anchor.',
        );
      }
    },
  );


  testWidgets(
    'PDFium keeps page-specific MediaBox and CropBox geometry across mixed sizes',
    (tester) async {
      const mediaBoxes = [
        [400.0, 600.0],
        [500.0, 700.0],
        [700.0, 400.0],
      ];
      const cropBoxes = [
        [20, 30, 380, 570],
        [30, 40, 470, 660],
        [10, 20, 690, 380],
      ];
      const rotations = [0, 90, 270];
      final document = pw.Document();
      for (var pageIndex = 0; pageIndex < mediaBoxes.length; pageIndex++) {
        final media = mediaBoxes[pageIndex];
        document.addPage(
          pw.Page(
            pageFormat: pdf.PdfPageFormat(
              media[0],
              media[1],
              marginAll: 0,
            ),
            build: (_) => pw.Align(
              alignment: pw.Alignment.topLeft,
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(left: 80, top: 80),
                child: pw.Text('PAGE-SIZE-$pageIndex'),
              ),
            ),
          ),
        );
      }

      final source = Uint8List.fromList(await document.save());
      final documentBytes = _withPageTransforms(
        source,
        rotations: rotations,
        cropBox: cropBoxes.first,
        pageCropBoxes: cropBoxes,
      );
      const extractor = PdfrxPdfRosterTextLayerExtractor();
      const rasterizer = PdfRosterPageRasterizer();
      final result = await extractor.extract(
        documentBytes,
        sourceName: 'mixed-mediabox-cropbox-roster.pdf',
      );
      final rasterPages = await rasterizer.rasterize(
        documentBytes,
        dpi: 72,
      );

      expect(result.pages, hasLength(mediaBoxes.length));
      expect(rasterPages, hasLength(mediaBoxes.length));
      for (var pageIndex = 0; pageIndex < mediaBoxes.length; pageIndex++) {
        final crop = cropBoxes[pageIndex];
        final quarterTurn = rotations[pageIndex] == 90 ||
            rotations[pageIndex] == 270;
        final cropWidth = crop[2] - crop[0];
        final cropHeight = crop[3] - crop[1];
        final expectedWidth = quarterTurn ? cropHeight : cropWidth;
        final expectedHeight = quarterTurn ? cropWidth : cropHeight;
        final page = result.pages[pageIndex];
        final raster = rasterPages[pageIndex];

        expect(page.pageIndex, pageIndex);
        expect(page.fullText, contains('PAGE-SIZE-$pageIndex'));
        expect(page.widthPoints, closeTo(expectedWidth, 1));
        expect(page.heightPoints, closeTo(expectedHeight, 1));
        expect(raster.width, closeTo(expectedWidth, 1));
        expect(raster.height, closeTo(expectedHeight, 1));
        expect(
          page.matchesRaster(
            rasterWidth: raster.width,
            rasterHeight: raster.height,
            dpi: 72,
          ),
          isTrue,
          reason: 'Each page must use its own MediaBox, CropBox and rotation.',
        );
        expect(page.fragments, isNotEmpty);

        final image = img.decodePng(raster.pngBytes)!;
        var pixelLeft = image.width;
        var pixelTop = image.height;
        var pixelRight = -1;
        var pixelBottom = -1;
        for (var y = 0; y < image.height; y++) {
          for (var x = 0; x < image.width; x++) {
            final pixel = image.getPixel(x, y);
            if (pixel.r < 160 && pixel.g < 160 && pixel.b < 160) {
              if (x < pixelLeft) pixelLeft = x;
              if (y < pixelTop) pixelTop = y;
              if (x > pixelRight) pixelRight = x;
              if (y > pixelBottom) pixelBottom = y;
            }
          }
        }
        expect(pixelRight, greaterThanOrEqualTo(pixelLeft));
        expect(pixelBottom, greaterThanOrEqualTo(pixelTop));

        var textLeft = 1.0;
        var textTop = 1.0;
        var textRight = 0.0;
        var textBottom = 0.0;
        for (final fragment in page.fragments) {
          if (fragment.bounds.left < textLeft) {
            textLeft = fragment.bounds.left;
          }
          if (fragment.bounds.top < textTop) {
            textTop = fragment.bounds.top;
          }
          if (fragment.bounds.right > textRight) {
            textRight = fragment.bounds.right;
          }
          if (fragment.bounds.bottom > textBottom) {
            textBottom = fragment.bounds.bottom;
          }
        }
        expect(
          pixelLeft / image.width,
          closeTo(textLeft, 0.06),
          reason: 'Page $pageIndex left text anchor must match its raster.',
        );
        expect(
          pixelTop / image.height,
          closeTo(textTop, 0.06),
          reason: 'Page $pageIndex top text anchor must match its raster.',
        );
        expect(
          (pixelRight + 1) / image.width,
          closeTo(textRight, 0.06),
          reason: 'Page $pageIndex right text anchor must match its raster.',
        );
        expect(
          (pixelBottom + 1) / image.height,
          closeTo(textBottom, 0.06),
          reason: 'Page $pageIndex bottom text anchor must match its raster.',
        );
      }
    },
  );



  testWidgets(
    'PDFium extracts Thai text-layer fragments with raster-aligned bounds',
    (tester) async {
      final fontFile = [
        r'C:\Windows\Fonts\leelawad.ttf',
        r'C:\Windows\Fonts\tahoma.ttf',
      ].map(File.new).where((f) => f.existsSync()).firstOrNull;
      if (fontFile == null) {
        markTestSkipped('No Thai system font available on this platform.');
        return;
      }
      final fontBytes = await fontFile.readAsBytes();
      final thaiFont = pw.Font.ttf(ByteData.view(fontBytes.buffer));
      const thaiText = 'ตารางเวร';
      final document = pw.Document();
      document.addPage(
        pw.Page(
          pageFormat: const pdf.PdfPageFormat(400, 600, marginAll: 0),
          build: (_) => pw.Align(
            alignment: pw.Alignment.topLeft,
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(left: 60, top: 80),
              child: pw.Text(
                thaiText,
                style: pw.TextStyle(font: thaiFont, fontSize: 28),
              ),
            ),
          ),
        ),
      );
      final bytes = Uint8List.fromList(await document.save());
      const extractor = PdfrxPdfRosterTextLayerExtractor();
      const rasterizer = PdfRosterPageRasterizer();
      final result = await extractor.extract(
        bytes,
        sourceName: 'thai-text-layer-roster.pdf',
      );
      final rasterPages = await rasterizer.rasterize(bytes, dpi: 72);
      expect(result.pages, hasLength(1));
      final page = result.pages.single;
      expect(page.fragments, isNotEmpty);
      expect(page.fullText.replaceAll(' ', ''), contains(thaiText));
      for (final fragment in page.fragments) {
        expect(fragment.bounds.left, inInclusiveRange(0, 1));
        expect(fragment.bounds.top, inInclusiveRange(0, 1));
        expect(fragment.bounds.right, inInclusiveRange(0, 1));
        expect(fragment.bounds.bottom, inInclusiveRange(0, 1));
      }
      expect(
        page.matchesRaster(
          rasterWidth: rasterPages.single.width,
          rasterHeight: rasterPages.single.height,
          dpi: 72,
        ),
        isTrue,
      );
    },
  );


  testWidgets(
    'PDFium keeps text pages usable around a scanned page without text',
    (tester) async {
      final document = pw.Document();
      for (var pageIndex = 0; pageIndex < 3; pageIndex++) {
        document.addPage(
          pw.Page(
            pageFormat: const pdf.PdfPageFormat(400, 600, marginAll: 0),
            build: (_) => pageIndex == 1
                ? pw.Center(
                    child: pw.Container(
                      width: 200,
                      height: 120,
                      color: pdf.PdfColors.grey700,
                    ),
                  )
                : pw.Center(child: pw.Text('TEXT PAGE $pageIndex')),
          ),
        );
      }
      final bytes = Uint8List.fromList(await document.save());
      const extractor = PdfrxPdfRosterTextLayerExtractor();
      const rasterizer = PdfRosterPageRasterizer();
      final result = await extractor.extract(
        bytes,
        sourceName: 'mixed-scanned-text-roster.pdf',
      );
      final rasterPages = await rasterizer.rasterize(bytes, dpi: 72);
      expect(result.pages, hasLength(3));
      expect(rasterPages, hasLength(3));
      for (var pageIndex = 0; pageIndex < 3; pageIndex++) {
        final page = result.pages[pageIndex];
        expect(page.pageIndex, pageIndex);
        expect(
          page.matchesRaster(
            rasterWidth: rasterPages[pageIndex].width,
            rasterHeight: rasterPages[pageIndex].height,
            dpi: 72,
          ),
          isTrue,
          reason: 'Page $pageIndex geometry must stay page-local.',
        );
      }
      expect(result.pages[0].hasUsableTextLayer, isTrue);
      expect(result.pages[0].fullText, contains('TEXT PAGE 0'));
      expect(result.pages[1].hasUsableTextLayer, isFalse);
      expect(result.pages[1].fragments, isEmpty);
      expect(result.pages[2].hasUsableTextLayer, isTrue);
      expect(result.pages[2].fullText, contains('TEXT PAGE 2'));
    },
  );

  testWidgets(
    'PDFium extraction honours an already-cancelled signal',
    (tester) async {
      final document = pw.Document();
      document.addPage(
        pw.Page(
          pageFormat: const pdf.PdfPageFormat(400, 600, marginAll: 0),
          build: (_) => pw.Center(child: pw.Text('CANCEL ME')),
        ),
      );
      final bytes = Uint8List.fromList(await document.save());
      const extractor = PdfrxPdfRosterTextLayerExtractor();
      await expectLater(
        extractor.extract(
          bytes,
          sourceName: 'cancelled-roster.pdf',
          cancellationSignal: Future<void>.value(),
        ),
        throwsA(isA<PdfRosterTextLayerCancelledException>()),
      );
    },
  );


  testWidgets(
    'PDFium extracts a long document within a bounded time',
    (tester) async {
      const pageCount = 40;
      final document = pw.Document();
      for (var pageIndex = 0; pageIndex < pageCount; pageIndex++) {
        document.addPage(
          pw.Page(
            pageFormat: const pdf.PdfPageFormat(400, 600, marginAll: 0),
            build: (_) => pw.Center(child: pw.Text('LONG PAGE $pageIndex')),
          ),
        );
      }
      final bytes = Uint8List.fromList(await document.save());
      const extractor = PdfrxPdfRosterTextLayerExtractor();
      final rssBefore = ProcessInfo.currentRss;
      final stopwatch = Stopwatch()..start();
      final result = await extractor.extract(
        bytes,
        sourceName: 'long-roster.pdf',
      );
      stopwatch.stop();
      // ignore: avoid_print
      print(
        'long-document extraction: $pageCount pages, '
        '${bytes.length} bytes, ${stopwatch.elapsedMilliseconds} ms, '
        'rssBefore=$rssBefore, currentRss=${ProcessInfo.currentRss}, '
        'maxRss=${ProcessInfo.maxRss}',
      );
      expect(result.pages, hasLength(pageCount));
      expect(
        result.pages.every((page) => page.hasUsableTextLayer),
        isTrue,
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 60)));
      // Representative peak-memory bound: extraction of 40 pages must not
      // grow resident memory by more than 512 MiB over the pre-run baseline.
      expect(
        ProcessInfo.maxRss - rssBefore,
        lessThan(512 * 1024 * 1024),
        reason: 'maxRss=${ProcessInfo.maxRss} rssBefore=$rssBefore',
      );
    },
  );

}

Uint8List _withPageTransforms(
  Uint8List source, {
  required List<int> rotations,
  required List<int> cropBox,
  List<List<int>>? pageCropBoxes,
}) {
  if (cropBox.length != 4 ||
      (pageCropBoxes != null &&
          (pageCropBoxes.length != rotations.length ||
              pageCropBoxes.any((box) => box.length != 4))) ||
      rotations.any((rotation) => ![0, 90, 180, 270].contains(rotation))) {
    throw ArgumentError(
      'A four-coordinate CropBox and right-angle rotations are required.',
    );
  }
  final sourceText = latin1.decode(source);
  final pagePattern = RegExp(
    r'(\d+\s+\d+\s+obj\b(?:(?!endobj)[\s\S])*?/Type\s*/Page(?!s)\b(?:(?!endobj)[\s\S])*)(>>\s*endobj)',
  );
  final matches = pagePattern.allMatches(sourceText).toList();
  if (matches.length != rotations.length) {
    throw StateError(
      'Expected ${rotations.length} generated PDF page objects, found ${matches.length}.',
    );
  }

  var transformed = sourceText;
  for (var index = matches.length - 1; index >= 0; index--) {
    final match = matches[index];
    final pageDictionary = match.group(1)!;
    final dictionaryEnd = match.group(2)!;
    final withoutExistingBoxes = pageDictionary
        .replaceAll(RegExp(r'\s*/CropBox\s*\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'\s*/Rotate\s+-?\d+'), '');
    final crop = (pageCropBoxes?[index] ?? cropBox).join(' ');
    final replacement =
        '$withoutExistingBoxes\n/CropBox [$crop]\n/Rotate ${rotations[index]}\n$dictionaryEnd';
    transformed = transformed.replaceRange(match.start, match.end, replacement);
  }
  return Uint8List.fromList(latin1.encode(transformed));
}

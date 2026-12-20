import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:crypto/crypto.dart';
import 'package:printing/printing.dart';

/// A rasterized PDF page whose identity and coordinates remain page-scoped.
class RosterPdfPageImage {
  const RosterPdfPageImage({
    required this.pageIndex,
    required this.width,
    required this.height,
    required this.pngBytes,
    required this.sourceFingerprint,
    required this.pageFingerprint,
  });

  /// Zero-based page index in the original PDF.
  final int pageIndex;
  final int width;
  final int height;
  final Uint8List pngBytes;
  /// Fingerprint of the complete source PDF.
  final String sourceFingerprint;
  /// Fingerprint of this page's rendered PNG.
  final String pageFingerprint;

  String get sourceUnitId => '$sourceFingerprint#page:$pageIndex';
}

abstract interface class PdfRosterRasterBackend {
  Stream<PdfRaster> raster(Uint8List document, {required double dpi});
}

class PrintingPdfRosterRasterBackend implements PdfRosterRasterBackend {
  const PrintingPdfRosterRasterBackend();

  @override
  Stream<PdfRaster> raster(Uint8List document, {required double dpi}) =>
      Printing.raster(document, dpi: dpi);
}

/// Rasterizes with the same PDFium engine and page geometry used by the
/// text-layer extractor. This keeps CropBox/rotation transforms consistent
/// between the image reviewed by the user and the PDF text anchors.
class PdfrxPdfRosterRasterBackend implements PdfRosterRasterBackend {
  const PdfrxPdfRosterRasterBackend();

  static Future<void>? _initialization;

  Future<void> _ensureInitialized() async {
    final initialization = _initialization ??= pdfrxFlutterInitialize();
    try {
      await initialization;
    } on Object {
      _initialization = null;
      rethrow;
    }
  }

  @override
  Stream<PdfRaster> raster(
    Uint8List documentBytes, {
    required double dpi,
  }) async* {
    await _ensureInitialized();
    final document = await PdfDocument.openData(
      documentBytes,
      sourceName: 'pdf-roster-raster.pdf',
    );
    try {
      for (final pageReference in document.pages) {
        final page = await pageReference.ensureLoaded();
        final image = await page.render(
          fullWidth: page.width * dpi / 72,
          fullHeight: page.height * dpi / 72,
          backgroundColor: 0xffffffff,
        );
        if (image == null) {
          throw StateError(
            'PDFium could not rasterize page ${page.pageNumber}.',
          );
        }
        try {
          final rgbaPixels = Uint8List.fromList(image.pixels);
          // PDFium native returns BGRA; the Web backend already returns RGBA.
          if (!kIsWeb) {
            for (var offset = 0; offset < rgbaPixels.length; offset += 4) {
              final blue = rgbaPixels[offset];
              rgbaPixels[offset] = rgbaPixels[offset + 2];
              rgbaPixels[offset + 2] = blue;
            }
          }
          yield PdfRaster(image.width, image.height, rgbaPixels);
        } finally {
          image.dispose();
        }
      }
    } finally {
      await document.dispose();
    }
  }
}

/// Converts PDF pages to independent image units without concatenating OCR
/// text or sharing page-local coordinates between pages.
class PdfRosterPageRasterizer {
  const PdfRosterPageRasterizer({
    this.backend = const PdfrxPdfRosterRasterBackend(),
    this.maxDocumentBytes = 20 * 1024 * 1024,
    this.maxPages = 40,
    this.maxPagePixels = 24 * 1000 * 1000,
    this.maxTotalPagePixels = 24 * 1000 * 1000,
    this.maxTotalPngBytes = 120 * 1024 * 1024,
  });

  final PdfRosterRasterBackend backend;
  final int maxDocumentBytes;
  final int maxPages;
  final int maxPagePixels;
  /// Aggregate decoded RGBA pixel budget across all retained PDF pages.
  final int maxTotalPagePixels;
  final int maxTotalPngBytes;

  Future<List<RosterPdfPageImage>> rasterize(
    Uint8List document, {
    double dpi = 144,
  }) async {
    if (document.isEmpty || document.length > maxDocumentBytes) {
      throw ArgumentError(
        'PDF size must be between 1 and $maxDocumentBytes bytes.',
      );
    }
    if (!dpi.isFinite || dpi < 36 || dpi > 300) {
      throw ArgumentError.value(dpi, 'dpi', 'Must be between 36 and 300.');
    }

    final sourceFingerprint = 'sha256:${sha256.convert(document)}';
    final pages = <RosterPdfPageImage>[];
    var totalPngBytes = 0;
    var totalPagePixels = 0;

    await for (final raster in backend.raster(document, dpi: dpi)) {
      if (pages.length >= maxPages) {
        throw StateError('PDF exceeds the $maxPages-page import limit.');
      }
      final pagePixels = raster.width * raster.height;
      if (raster.width <= 0 ||
          raster.height <= 0 ||
          pagePixels > maxPagePixels) {
        throw StateError(
          'PDF page ${pages.length + 1} exceeds the raster pixel limit.',
        );
      }
      if (totalPagePixels + pagePixels > maxTotalPagePixels) {
        throw StateError(
          'PDF raster output exceeds the aggregate page pixel budget.',
        );
      }
      totalPagePixels += pagePixels;
      final png = await raster.toPng();
      totalPngBytes += png.length;
      if (totalPngBytes > maxTotalPngBytes) {
        throw StateError('PDF raster output exceeds the memory budget.');
      }
      final pageIndex = pages.length;
      pages.add(
        RosterPdfPageImage(
          pageIndex: pageIndex,
          width: raster.width,
          height: raster.height,
          pngBytes: png,
          sourceFingerprint: sourceFingerprint,
          pageFingerprint: 'sha256:${sha256.convert(png)}',
        ),
      );
    }

    if (pages.isEmpty) {
      throw const FormatException('PDF contains no rasterizable pages.');
    }
    return List.unmodifiable(pages);
  }
}

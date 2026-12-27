import 'dart:async';
import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../../shift_parser/domain/roster_source_location.dart';
import 'pdf_roster_page_character_counter.dart';

/// A text fragment returned by the PDF text layer with geometry in the same
/// top-left normalized coordinate space as the rendered page preview.
class PdfRosterTextFragment {
  const PdfRosterTextFragment({
    required this.id,
    required this.text,
    required this.start,
    required this.end,
    required this.bounds,
  });

  final String id;
  final String text;
  final int start;
  final int end;
  final RosterSourceBounds bounds;
}

/// Text-layer result for one original PDF page.
///
/// Empty text or an empty fragment list means the page must use the OCR
/// fallback. A failure is page-scoped so another page can still use its text
/// layer.
class PdfRosterTextLayerPage {
  const PdfRosterTextLayerPage({
    required this.pageIndex,
    required this.widthPoints,
    required this.heightPoints,
    required this.fullText,
    required this.fragments,
    this.failure,
  });

  final int pageIndex;
  final double widthPoints;
  final double heightPoints;
  final String fullText;
  final List<PdfRosterTextFragment> fragments;
  final String? failure;

  bool get hasUsableTextLayer =>
      failure == null &&
      fullText.trim().isNotEmpty &&
      fragments.isNotEmpty &&
      widthPoints.isFinite &&
      heightPoints.isFinite &&
      widthPoints > 0 &&
      heightPoints > 0;

  /// Checks the physical page dimensions against a raster generated at [dpi].
  ///
  /// Comparing only aspect ratios can accept a raster from a different page
  /// box or scale. The PDFium raster backend rounds the requested pixel size,
  /// so a small pixel tolerance is allowed while independent X/Y scale must
  /// still agree with the extracted page dimensions.
  bool matchesRaster({
    required int rasterWidth,
    required int rasterHeight,
    required double dpi,
    double tolerancePixels = 1.5,
  }) {
    // Geometry compatibility is independent from text usability. A page
    // can have a valid page box but no surviving text fragments; that case
    // should use OCR without misleading the user about a page-size mismatch.
    if (!widthPoints.isFinite ||
        !heightPoints.isFinite ||
        widthPoints <= 0 ||
        heightPoints <= 0 ||
        rasterWidth <= 0 ||
        rasterHeight <= 0 ||
        !dpi.isFinite ||
        dpi <= 0 ||
        !tolerancePixels.isFinite ||
        tolerancePixels < 0) {
      return false;
    }
    final expectedWidth = widthPoints * dpi / 72;
    final expectedHeight = heightPoints * dpi / 72;
    return (expectedWidth - rasterWidth).abs() <= tolerancePixels &&
        (expectedHeight - rasterHeight).abs() <= tolerancePixels;
  }
}

class PdfRosterTextLayerExtraction {
  PdfRosterTextLayerExtraction({
    required List<PdfRosterTextLayerPage> pages,
    required List<String> warnings,
  }) : pages = List.unmodifiable(pages),
       warnings = List.unmodifiable(warnings);

  final List<PdfRosterTextLayerPage> pages;
  final List<String> warnings;

  PdfRosterTextLayerPage? pageAt(int pageIndex) {
    for (final page in pages) {
      if (page.pageIndex == pageIndex) return page;
    }
    return null;
  }
}

class PdfRosterTextLayerCancelledException implements Exception {
  const PdfRosterTextLayerCancelledException();
}

abstract interface class PdfRosterTextLayerExtractor {
  Future<PdfRosterTextLayerExtraction> extract(
    Uint8List document, {
    required String sourceName,
    Future<void>? cancellationSignal,
  });
}

/// PDFium text-layer extraction with page/character limits and explicit
/// top-left coordinate normalization.
///
/// The package is pinned in pubspec.yaml to a version compatible with the
/// repository's Dart SDK. No PDF text is written to Schedule automatically;
/// results are only offered to the existing review pipeline.
class PdfrxPdfRosterTextLayerExtractor
    implements PdfRosterTextLayerExtractor {
  const PdfrxPdfRosterTextLayerExtractor({
    this.maxDocumentBytes = 20 * 1024 * 1024,
    this.maxPages = 40,
    this.maxCharactersPerPage = 500000,
    this.maxTotalCharacters = 5000000,
    this.maxFragmentsPerPage = 20000,
    this.maxTotalFragments = 100000,
    this.characterCounter = const PdfRosterPageCharacterCounter(),
  });

  final int maxDocumentBytes;
  final int maxPages;
  final int maxCharactersPerPage;
  final int maxTotalCharacters;
  final int maxFragmentsPerPage;
  final int maxTotalFragments;
  final PdfRosterPageCharacterCounter characterCounter;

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
  Future<PdfRosterTextLayerExtraction> extract(
    Uint8List documentBytes, {
    required String sourceName,
    Future<void>? cancellationSignal,
  }) async {
    if (documentBytes.isEmpty ||
        documentBytes.length > maxDocumentBytes ||
        sourceName.trim().isEmpty) {
      throw ArgumentError(
        'PDF text extraction requires a named document within the configured size limit.',
      );
    }

    var cancelled = false;
    cancellationSignal?.then((_) => cancelled = true);
    await _ensureInitialized();
    final document = await PdfDocument.openData(
      documentBytes,
      sourceName: sourceName,
    );
    final pages = <PdfRosterTextLayerPage>[];
    final warnings = <String>[];
    var totalCharacters = 0;
    var totalPreflightCharacters = 0;
    var totalFragments = 0;
    var documentDisposed = false;

    Future<void> disposeDocument() async {
      if (documentDisposed) return;
      documentDisposed = true;
      await document.dispose();
    }

    Future<T> awaitOrCancel<T>(Future<T> operation) async {
      if (cancelled) {
        await disposeDocument();
        throw const PdfRosterTextLayerCancelledException();
      }
      final signal = cancellationSignal;
      if (signal == null) return operation;
      return Future.any<T>([
        operation,
        signal.then((_) async {
          await disposeDocument();
          throw const PdfRosterTextLayerCancelledException();
        }),
      ]);
    }

    try {
      if (cancellationSignal != null) {
        // Also handles cancellation that occurred while the PDF document
        // was opening, before the first page operation could start.
        await awaitOrCancel(Future<void>.value());
      }
      if (document.pages.length > maxPages) {
        throw StateError('PDF exceeds the $maxPages-page text extraction limit.');
      }

      for (var pageIndex = 0; pageIndex < document.pages.length; pageIndex++) {
        try {
          final page = await awaitOrCancel(
            document.pages[pageIndex].ensureLoaded(),
          );

          final nativeCharacterCount = await awaitOrCancel(
            characterCounter.countCharacters(document, pageIndex),
          );
          // A fragment must contain at least one character. Applying the
          // lower fragment budget as a character preflight also bounds the
          // worst case of one Dart fragment per native character.
          final pagePreflightLimit = maxCharactersPerPage < maxFragmentsPerPage
              ? maxCharactersPerPage
              : maxFragmentsPerPage;
          final totalPreflightLimit = maxTotalCharacters < maxTotalFragments
              ? maxTotalCharacters
              : maxTotalFragments;
          if (nativeCharacterCount > pagePreflightLimit) {
            throw StateError(
              'PDF page ${pageIndex + 1} exceeds the configured text/fragment preflight limit.',
            );
          }
          if (nativeCharacterCount >
              totalPreflightLimit - totalPreflightCharacters) {
            throw StateError(
              'PDF exceeds the total text/fragment preflight limit.',
            );
          }
          totalPreflightCharacters += nativeCharacterCount;

          // The native PDFium count is checked before this call can allocate
          // Dart strings, fragments and per-character geometry.
          final pageText = await awaitOrCancel(page.loadStructuredText());
          final fullText = pageText.fullText;
          if (fullText.length > maxCharactersPerPage ||
              fullText.length > maxTotalCharacters - totalCharacters) {
            throw StateError(
              'PDF structured text exceeds the configured character limits.',
            );
          }
          totalCharacters += fullText.length;
          if (pageText.fragments.length > maxFragmentsPerPage) {
            throw StateError(
              'PDF page ${pageIndex + 1} exceeds the text fragment limit.',
            );
          }
          totalFragments += pageText.fragments.length;
          if (totalFragments > maxTotalFragments) {
            throw StateError('PDF exceeds the total text fragment limit.');
          }

          final fragments = <PdfRosterTextFragment>[];
          for (final fragment in pageText.fragments) {
            final sourceText = fragment.text;
            final text = sourceText.trim();
            if (text.isEmpty) continue;
            final leadingTrimLength =
                sourceText.length - sourceText.trimLeft().length;
            final textStart = fragment.index + leadingTrimLength;
            final textEnd = textStart + text.length;
            final rect = fragment.bounds.toRect(page: page);
            final width = page.width;
            final height = page.height;
            if (!width.isFinite ||
                !height.isFinite ||
                width <= 0 ||
                height <= 0 ||
                !rect.left.isFinite ||
                !rect.top.isFinite ||
                !rect.right.isFinite ||
                !rect.bottom.isFinite ||
                rect.left < 0 ||
                rect.top < 0 ||
                rect.right > width ||
                rect.bottom > height ||
                rect.right <= rect.left ||
                rect.bottom <= rect.top) {
              warnings.add(
                'หน้า ${pageIndex + 1}: ข้าม text fragment ที่มีพิกัดไม่ถูกต้อง',
              );
              continue;
            }

            try {
              fragments.add(
                PdfRosterTextFragment(
                  id: 'pdf-text-page-${pageIndex + 1}-fragment-${fragment.index}',
                  text: text,
                  start: textStart,
                  end: textEnd,
                  bounds: RosterSourceBounds(
                    left: rect.left / width,
                    top: rect.top / height,
                    right: rect.right / width,
                    bottom: rect.bottom / height,
                  ),
                ),
              );
            } on ArgumentError {
              warnings.add(
                'หน้า ${pageIndex + 1}: ข้าม text fragment ที่อยู่นอก page bounds',
              );
            }
          }

          pages.add(
            PdfRosterTextLayerPage(
              pageIndex: pageIndex,
              widthPoints: page.width,
              heightPoints: page.height,
              fullText: fullText,
              fragments: List.unmodifiable(fragments),
            ),
          );
        } on PdfRosterTextLayerCancelledException {
          rethrow;
        } on Object catch (error) {
          pages.add(
            PdfRosterTextLayerPage(
              pageIndex: pageIndex,
              widthPoints: 0,
              heightPoints: 0,
              fullText: '',
              fragments: const [],
              failure: error.toString(),
            ),
          );
          warnings.add(
            'หน้า ${pageIndex + 1}: อ่าน PDF text layer ไม่สำเร็จ; จะใช้ OCR จากภาพแทน',
          );
        }
      }
    } finally {
      await disposeDocument();
    }

    return PdfRosterTextLayerExtraction(pages: pages, warnings: warnings);
  }
}
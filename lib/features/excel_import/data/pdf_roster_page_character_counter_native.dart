import 'dart:ffi';

import 'package:pdfrx/pdfrx.dart';
import 'package:pdfium_flutter/pdfium_flutter.dart';

/// Uses PDFium's native character counter before pdfrx creates Dart text and
/// fragment geometry. The native text-page handle is always released.
Future<int> countCharacters(PdfDocument document, int pageIndex) {
  return document.useNativeDocumentHandle((nativeDocumentHandle) {
    final page = pdfiumBindings.FPDF_LoadPage(
      Pointer<fpdf_document_t__>.fromAddress(nativeDocumentHandle),
      pageIndex,
    );
    if (page == nullptr) {
      throw StateError('PDFium could not load page ${pageIndex + 1}.');
    }

    try {
      final textPage = pdfiumBindings.FPDFText_LoadPage(page);
      if (textPage == nullptr) {
        throw StateError(
          'PDFium could not prepare text for page ${pageIndex + 1}.',
        );
      }

      try {
        final count = pdfiumBindings.FPDFText_CountChars(textPage);
        if (count < 0) {
          throw StateError(
            'PDFium could not count characters on page ${pageIndex + 1}.',
          );
        }
        return count;
      } finally {
        pdfiumBindings.FPDFText_ClosePage(textPage);
      }
    } finally {
      pdfiumBindings.FPDF_ClosePage(page);
    }
  });
}

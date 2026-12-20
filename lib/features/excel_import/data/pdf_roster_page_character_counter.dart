import 'package:pdfrx/pdfrx.dart';

import 'pdf_roster_page_character_counter_stub.dart'
    if (dart.library.io) 'pdf_roster_page_character_counter_native.dart'
    as platform;

/// Counts page characters through PDFium before Dart builds structured text
/// fragments. Web intentionally uses the OCR fallback because FFI is absent.
class PdfRosterPageCharacterCounter {
  const PdfRosterPageCharacterCounter();

  Future<int> countCharacters(PdfDocument document, int pageIndex) {
    return platform.countCharacters(document, pageIndex);
  }
}

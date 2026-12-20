import 'package:pdfrx/pdfrx.dart';

Future<int> countCharacters(PdfDocument document, int pageIndex) {
  throw UnsupportedError(
    'Bounded PDF text-layer preflight is unavailable on this platform; use OCR.',
  );
}

import 'dart:typed_data';

import 'roster_ocr_result.dart';

Future<String> recognizeRosterImage(Uint8List imageBytes) async {
  throw UnsupportedError(
    'Roster screenshot OCR is available on Web and iOS only.',
  );
}

Future<RosterOcrResult> recognizeRosterImageWithGeometry(
  Uint8List imageBytes,
) async {
  throw UnsupportedError(
    'Structured roster OCR is available on Web and iOS only.',
  );
}

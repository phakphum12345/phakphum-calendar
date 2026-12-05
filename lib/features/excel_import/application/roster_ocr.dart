import 'dart:typed_data';

import 'roster_ocr_stub.dart'
    if (dart.library.js_interop) 'roster_ocr_web.dart' as platform;

/// Platform-selected OCR entry point. Only Web and iOS are enabled in this
/// first slice; the native iOS implementation is supplied by ios_vision_ocr.
Future<String> recognizeRosterImage(Uint8List imageBytes) {
  return platform.recognizeRosterImage(imageBytes);
}

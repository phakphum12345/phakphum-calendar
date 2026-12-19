import 'dart:typed_data';

import 'roster_ocr_result.dart';
import 'roster_ocr_stub.dart'
    if (dart.library.io) 'roster_ocr_io.dart'
    if (dart.library.js_interop) 'roster_ocr_web.dart' as platform;

Future<String> recognizeRosterImage(Uint8List imageBytes) =>
    platform.recognizeRosterImage(imageBytes);

Future<RosterOcrResult> recognizeRosterImageWithGeometry(
  Uint8List imageBytes,
) => platform.recognizeRosterImageWithGeometry(imageBytes);

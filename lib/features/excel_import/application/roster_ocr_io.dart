import 'dart:io';
import 'dart:typed_data';

import 'package:ios_vision_ocr/ios_vision_ocr.dart';

import 'roster_ocr_result.dart';

Future<String> recognizeRosterImage(Uint8List imageBytes) async {
  final result = await recognizeRosterImageWithGeometry(imageBytes);
  return result.text;
}

Future<RosterOcrResult> recognizeRosterImageWithGeometry(
  Uint8List imageBytes,
) async {
  if (!Platform.isIOS) {
    throw UnsupportedError(
      'Structured roster OCR is available on Web and iOS only.',
    );
  }
  if (imageBytes.isEmpty) {
    throw ArgumentError.value(imageBytes, 'imageBytes');
  }
  final payload = await const IosVisionOcr().recognizeTextWithGeometryBytes(
    imageBytes,
  );
  return RosterOcrResult.fromMap(Map<String, dynamic>.from(payload));
}

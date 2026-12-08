import 'dart:typed_data';

import 'package:flutter/services.dart';

class IosVisionOcr {
  const IosVisionOcr();

  static const MethodChannel _channel = MethodChannel('ios_vision_ocr');

  Future<Map<String, Object?>> recognizeTextWithGeometry(
    String imagePath,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'recognizeTextWithGeometry',
      <String, Object>{
        'imagePath': imagePath,
        'languages': const <String>['th-TH', 'en-US'],
      },
    );
    if (result == null) {
      throw const FormatException(
        'iOS Vision returned no structured OCR result.',
      );
    }
    return result;
  }

  Future<Map<String, Object?>> recognizeTextWithGeometryBytes(
    Uint8List imageBytes,
  ) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'recognizeTextWithGeometryBytes',
      <String, Object>{
        'imageBytes': imageBytes,
        'languages': const <String>['th-TH', 'en-US'],
      },
    );
    if (result == null) {
      throw const FormatException(
        'iOS Vision returned no structured OCR result.',
      );
    }
    return result;
  }

  Future<String> recognizeText(String imagePath) async {
    final result = await _channel.invokeMethod<String>(
      'recognizeText',
      <String, Object>{
        'imagePath': imagePath,
        'languages': const <String>['th-TH', 'en-US'],
      },
    );
    return result ?? '';
  }
}

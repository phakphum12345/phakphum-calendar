import 'package:flutter/services.dart';

/// iOS-only Vision OCR. The caller must guard platform use.
class IosVisionOcr {
  const IosVisionOcr();

  static const MethodChannel _channel = MethodChannel('ios_vision_ocr');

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

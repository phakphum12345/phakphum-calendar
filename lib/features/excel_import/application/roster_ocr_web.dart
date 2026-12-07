import 'dart:js_interop';
import 'dart:typed_data';

import 'roster_ocr_result.dart';

@JS('rosterOcr')
external JSPromise<JSString> _rosterOcr(
  JSUint8Array imageBytes,
  JSString language,
);

@JS('rosterOcrWithGeometry')
external JSPromise<JSString> _rosterOcrWithGeometry(
  JSUint8Array imageBytes,
  JSString language,
);

Future<String> recognizeRosterImage(Uint8List imageBytes) async {
  if (imageBytes.isEmpty) {
    throw ArgumentError.value(imageBytes, 'imageBytes');
  }
  return (await _rosterOcr(imageBytes.toJS, 'tha+eng'.toJS).toDart).toDart;
}

Future<RosterOcrResult> recognizeRosterImageWithGeometry(
  Uint8List imageBytes,
) async {
  if (imageBytes.isEmpty) {
    throw ArgumentError.value(imageBytes, 'imageBytes');
  }
  final encoded =
      await _rosterOcrWithGeometry(imageBytes.toJS, 'tha+eng'.toJS).toDart;
  return RosterOcrResult.fromJson(encoded.toDart);
}

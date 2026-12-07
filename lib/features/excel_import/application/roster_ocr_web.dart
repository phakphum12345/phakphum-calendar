import 'dart:js_interop';
import 'dart:typed_data';

@JS('rosterOcr')
external JSPromise<JSString> _rosterOcr(
  JSUint8Array imageBytes,
  JSString language,
);

Future<String> recognizeRosterImage(Uint8List imageBytes) async {
  if (imageBytes.isEmpty) {
    throw ArgumentError.value(imageBytes, 'imageBytes');
  }
  final result = await _rosterOcr(imageBytes.toJS, 'tha+eng'.toJS).toDart;
  return result.toDart;
}

import 'dart:math';

/// Creates and resolves request correlation identifiers for backend API calls.
class ApiRequestContext {
  ApiRequestContext._();

  static final RegExp _validId = RegExp(r'^[A-Za-z0-9._-]{8,128}$');

  static String newRequestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static String correlationId({
    required Map<String, String> responseHeaders,
    required Map<String, dynamic> responseBody,
    required String fallback,
  }) {
    String? headerValue;
    for (final entry in responseHeaders.entries) {
      if (entry.key.toLowerCase() == 'x-request-id') {
        headerValue = entry.value;
        break;
      }
    }
    if (isValid(headerValue)) return headerValue!;
    final bodyValue = responseBody['request_id'];
    if (isValid(bodyValue)) return bodyValue as String;
    return isValid(fallback) ? fallback : newRequestId();
  }

  static bool isValid(Object? value) =>
      value is String && _validId.hasMatch(value);
}

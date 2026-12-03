import 'dart:convert';
import 'dart:math';

/// Generates a per-request correlation identifier for API diagnostics.
String generateApiRequestId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Uses the server's correlation ID when present, otherwise the sent ID.
String resolveApiCorrelationId(
  Map<String, String> responseHeaders,
  String requestId,
) {
  final value = responseHeaders['x-request-id']?.trim();
  return value == null || value.isEmpty ? requestId : value;
}

/// Safely extracts the documented error envelope fields.
Map<String, Object?> parseApiErrorDetails(Object? value) {
  if (value is! Map) return const <String, Object?>{};
  return Map<String, Object?>.unmodifiable(
    value.map((key, item) => MapEntry(key.toString(), item)),
  );
}

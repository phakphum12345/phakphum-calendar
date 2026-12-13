/// Resolves the Shift Pay API independently from shared Schedule storage.
///
/// A dedicated Shift Pay origin lets compensation features use Laravel while
/// existing local Schedule data remains on SharedPreferences. When the general
/// organization API is already configured, it remains the backward-compatible
/// default for all organization APIs.
class ShiftPayBackendConfiguration {
  const ShiftPayBackendConfiguration._();

  static String resolveBaseUrl({
    required String shiftPayApiBaseUrl,
    required String organizationApiBaseUrl,
  }) {
    final dedicated = shiftPayApiBaseUrl.trim();
    if (dedicated.isNotEmpty) return dedicated;
    return organizationApiBaseUrl.trim();
  }
}

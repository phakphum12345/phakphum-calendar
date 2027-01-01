/// Desktop OAuth is unavailable on web/mobile; the plugin handles those.
class DesktopOAuthTokens {
  const DesktopOAuthTokens({
    required this.accessToken,
    required this.expiry,
    this.refreshToken,
    this.idToken,
  });
  final String accessToken;
  final DateTime expiry;
  final String? refreshToken;
  final String? idToken;
}

abstract final class DesktopGoogleOAuth {
  static bool get supported => false;

  static Future<DesktopOAuthTokens> authorize({
    required String clientId,
    required String clientSecret,
    required List<String> scopes,
  }) => throw UnsupportedError('Desktop OAuth is not available here.');

  static Future<DesktopOAuthTokens> refresh({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  }) => throw UnsupportedError('Desktop OAuth is not available here.');
}

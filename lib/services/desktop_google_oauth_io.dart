import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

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

/// Installed-app OAuth flow: system browser + loopback redirect + PKCE.
/// Any Google account can sign in; no plugin support needed on desktop.
abstract final class DesktopGoogleOAuth {
  static bool get supported => Platform.isWindows || Platform.isLinux;

  static String _random(int bytes) {
    final random = Random.secure();
    return base64Url
        .encode(List<int>.generate(bytes, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  static Future<DesktopOAuthTokens> authorize({
    required String clientId,
    required String clientSecret,
    required List<String> scopes,
  }) async {
    final verifier = _random(48);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final state = _random(24);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}';
    final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': scopes.join(' '),
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'select_account consent',
    });
    await _openBrowser(authUrl);
    try {
      final request = await server.first.timeout(const Duration(minutes: 5));
      final params = request.uri.queryParameters;
      request.response
        ..headers.contentType = ContentType.html
        ..write(
          '<html><body style="font-family:sans-serif;text-align:center;'
          'padding-top:60px"><h2>เข้าสู่ระบบเรียบร้อย</h2>'
          '<p>ปิดแท็บนี้แล้วกลับไปที่แอปได้เลย</p></body></html>',
        );
      await request.response.close();
      if (params['state'] != state) {
        throw StateError('OAuth state ไม่ตรงกัน กรุณาลองใหม่');
      }
      final code = params['code'];
      if (code == null) {
        throw StateError(
          'Google ไม่ได้ส่งรหัสกลับมา: ${params['error'] ?? 'ยกเลิก'}',
        );
      }
      return _tokenRequest({
        'client_id': clientId,
        'client_secret': clientSecret,
        'code': code,
        'code_verifier': verifier,
        'grant_type': 'authorization_code',
        'redirect_uri': redirectUri,
      });
    } finally {
      await server.close(force: true);
    }
  }

  static Future<DesktopOAuthTokens> refresh({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  }) => _tokenRequest({
    'client_id': clientId,
    'client_secret': clientSecret,
    'refresh_token': refreshToken,
    'grant_type': 'refresh_token',
  }, fallbackRefreshToken: refreshToken);

  static Future<DesktopOAuthTokens> _tokenRequest(
    Map<String, String> form, {
    String? fallbackRefreshToken,
  }) async {
    final http = HttpClient();
    try {
      final request = await http.postUrl(
        Uri.https('oauth2.googleapis.com', '/token'),
      );
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      request.write(Uri(queryParameters: form).query);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final accessToken = decoded['access_token'] as String?;
      if (response.statusCode != 200 || accessToken == null) {
        throw StateError(
          'แลก token ไม่สำเร็จ: ${decoded['error_description'] ?? decoded['error'] ?? response.statusCode}',
        );
      }
      final expiresIn = (decoded['expires_in'] as num?)?.toInt() ?? 3600;
      return DesktopOAuthTokens(
        accessToken: accessToken,
        expiry: DateTime.now().add(Duration(seconds: expiresIn - 60)),
        refreshToken:
            decoded['refresh_token'] as String? ?? fallbackRefreshToken,
        idToken: decoded['id_token'] as String?,
      );
    } finally {
      http.close(force: true);
    }
  }

  static Future<void> _openBrowser(Uri url) async {
    if (Platform.isWindows) {
      await Process.start('rundll32', [
        'url.dll,FileProtocolHandler',
        url.toString(),
      ]);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [url.toString()]);
    } else if (Platform.isMacOS) {
      await Process.start('open', [url.toString()]);
    }
  }
}

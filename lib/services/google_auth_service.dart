import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/google/google_scopes.dart';
import '../features/authentication/domain/google_user.dart';
import 'desktop_google_oauth.dart';
import 'google_api_client.dart';

/// Authentication boundary required by the legacy application workflow.
abstract interface class GoogleAuthGateway implements Listenable {
  GoogleUser? get account;
  String? get idToken;
  bool get isSignedIn;
  bool get initialized;
  bool get signInReady;
  String? get error;
  bool get checkingReadAccess;
  bool get readAccessGranted;
  String get webClientId;
  bool get canConfigureWebOAuth;
  bool get platformSupported;
  String? get oauthUnavailableMessage;
  bool get oauthConfigured;

  bool validateWebClientId(String value);
  Future<void> initialize({String? webClientId});
  Future<void> configureWebClientId(String value);
  Future<void> signIn();
  Future<void> requestReadAccess();
  Future<void> signOut();
  Future<void> disconnect();
  Future<String> accessTokenFor(
    List<String> scopes, {
    bool promptIfNecessary = true,
  });
  Future<GoogleApiClient> clientFor(
    List<String> scopes, {
    bool promptIfNecessary = true,
  });
  void dispose();
}

class GoogleAuthService extends ChangeNotifier implements GoogleAuthGateway {
  /// Legacy alias retained while existing feature screens migrate to
  /// [GoogleScopes.rosterRead].
  @Deprecated('Use GoogleScopes.rosterRead instead.')
  static const String spreadsheetsReadOnlyScope =
      GoogleScopes.spreadsheetsReadOnly;

  /// Backward-compatible aggregate for the legacy import/review entry point.
  ///
  /// New workflows should request [GoogleScopes.rosterRead] or
  /// [GoogleScopes.calendarRead] at the point of use instead.
  static const readAccessScopes = <String>[
    ...GoogleScopes.rosterRead,
    ...GoogleScopes.calendarRead,
  ];

  static const _webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
  static const _macosClientId = String.fromEnvironment(
    'GOOGLE_MACOS_CLIENT_ID',
  );
  static const _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );
  static const _desktopClientId = String.fromEnvironment(
    'GOOGLE_DESKTOP_CLIENT_ID',
  );
  static const _desktopClientSecret = String.fromEnvironment(
    'GOOGLE_DESKTOP_CLIENT_SECRET',
  );

  GoogleSignInAccount? _pluginAccount;
  GoogleUser? _desktopUser;
  DesktopOAuthTokens? _desktopTokens;
  final Set<String> _desktopScopes = <String>{};
  StreamSubscription<GoogleSignInAuthenticationEvent>? _subscription;
  bool _initialized = false;
  bool _pluginInitialized = false;
  String _runtimeWebClientId = '';
  String? _error;
  bool _checkingReadAccess = false;
  bool _readAccessGranted = false;

  @override
  GoogleUser? get account =>
      _desktopUser ??
      (_pluginAccount == null
          ? null
          : GoogleUser(
              id: _pluginAccount!.id,
              email: _pluginAccount!.email,
              displayName: _pluginAccount!.displayName,
              photoUrl: _pluginAccount!.photoUrl,
            ));
  @override
  String? get idToken =>
      _desktopTokens?.idToken ?? _pluginAccount?.authentication.idToken;
  @override
  bool get isSignedIn => account != null;
  bool get _isDesktop => DesktopGoogleOAuth.supported;
  @override
  bool get initialized => _initialized;
  @override
  bool get signInReady => _isDesktop ? oauthConfigured : _pluginInitialized;
  @override
  String? get error => _error;
  @override
  bool get checkingReadAccess => _checkingReadAccess;
  @override
  bool get readAccessGranted => _readAccessGranted;
  @override
  String get webClientId =>
      _webClientId.isNotEmpty ? _webClientId : _runtimeWebClientId.trim();
  @override
  bool get canConfigureWebOAuth => false;
  @override
  bool get platformSupported =>
      _isDesktop ||
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  @override
  String? get oauthUnavailableMessage {
    if (_isDesktop &&
        (!isValidGoogleOAuthClientId(_desktopClientId) ||
            _desktopClientSecret.isEmpty)) {
      return 'Google Login บน Windows ยังไม่พร้อมใช้งาน เจ้าของแอปต้องสร้าง '
          'OAuth Client แบบ Desktop app แล้วส่ง GOOGLE_DESKTOP_CLIENT_ID และ '
          'GOOGLE_DESKTOP_CLIENT_SECRET ตอน build';
    }
    if (!platformSupported) {
      return 'Google Sign-In ยังไม่รองรับแพลตฟอร์มนี้';
    }
    if (kIsWeb && !isValidGoogleOAuthClientId(webClientId)) {
      return 'Google Login ยังไม่พร้อมใช้งาน เจ้าของแอปต้องตั้งค่า GOOGLE_WEB_CLIENT_ID และ Web origin/redirect URI ให้ถูกต้องก่อน ผู้ใช้ไม่ต้องกรอกหรือตั้งค่า Client ID เอง';
    }
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        !isValidGoogleOAuthClientId(_iosClientId)) {
      return 'Google Login บน iOS ยังไม่พร้อมใช้งาน เจ้าของแอปต้องตั้งค่า GOOGLE_IOS_CLIENT_ID, GIDClientID และ URL scheme ที่ตรงกับ OAuth client ก่อน';
    }
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.macOS &&
        !isValidGoogleOAuthClientId(_macosClientId)) {
      return 'Google Login บน macOS ยังไม่พร้อมใช้งาน เจ้าของแอปต้องตั้งค่า GOOGLE_MACOS_CLIENT_ID, GIDClientID และ URL scheme ที่ตรงกับ OAuth client ก่อน';
    }
    return null;
  }

  @override
  bool get oauthConfigured => oauthUnavailableMessage == null;

  static bool isValidGoogleOAuthClientId(String value) {
    final clientId = value.trim();
    return clientId.length >= 30 &&
        RegExp(
          r'^[0-9]+-[a-zA-Z0-9_-]+\.apps\.googleusercontent\.com$',
        ).hasMatch(clientId);
  }

  static bool isValidWebClientId(String value) =>
      isValidGoogleOAuthClientId(value);
  @override
  bool validateWebClientId(String value) => isValidWebClientId(value);

  @override
  Future<void> initialize({String? webClientId}) async {
    if (_initialized) return;
    _runtimeWebClientId = webClientId?.trim() ?? _runtimeWebClientId;
    final unavailableMessage = oauthUnavailableMessage;
    if (unavailableMessage != null) {
      _error = unavailableMessage;
      _initialized = true;
      notifyListeners();
      return;
    }
    if (_isDesktop) {
      _initialized = true;
      _error = null;
      notifyListeners();
      return;
    }

    await _initializePlugin();
  }

  @override
  Future<void> configureWebClientId(String value) async {
    final clientId = value.trim();
    if (!kIsWeb) {
      throw StateError('การตั้งค่า Web OAuth ทำได้จากแอปเวอร์ชันเว็บเท่านั้น');
    }
    if (!isValidWebClientId(clientId)) {
      throw const FormatException(
        'รูปแบบ Google Web OAuth Client ID ไม่ถูกต้อง',
      );
    }
    if (_pluginInitialized) {
      if (clientId == webClientId) return;
      throw StateError('กรุณาโหลดหน้าแอปใหม่ก่อนเปลี่ยน OAuth Client ID');
    }
    _runtimeWebClientId = clientId;
    // Runtime configuration is supplied by the application owner, never
    // collected from or persisted in an end-user browser profile.
    _initialized = false;
    _error = null;
    notifyListeners();
    await _initializePlugin();
  }

  Future<void> _initializePlugin() async {
    final signIn = GoogleSignIn.instance;
    _subscription ??= signIn.authenticationEvents.listen(
      (event) {
        switch (event) {
          case GoogleSignInAuthenticationEventSignIn():
            _pluginAccount = event.user;
            _error = null;
            _readAccessGranted = false;
            _checkingReadAccess = true;
            unawaited(_checkReadAccess(event.user));
          case GoogleSignInAuthenticationEventSignOut():
            _pluginAccount = null;
            _checkingReadAccess = false;
            _readAccessGranted = false;
        }
        notifyListeners();
      },
      onError: (Object error) {
        _error = _friendlyError(error);
        notifyListeners();
      },
    );

    try {
      final clientId = switch (defaultTargetPlatform) {
        _ when kIsWeb => webClientId,
        TargetPlatform.iOS => _iosClientId,
        TargetPlatform.macOS => _macosClientId,
        _ => null,
      };
      await signIn.initialize(
        clientId: clientId,
        serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
      );
      _pluginInitialized = true;
      _initialized = true;
      _error = null;
      notifyListeners();
    } catch (error) {
      _error = _friendlyError(error);
      _initialized = true;
      notifyListeners();
      return;
    }

    // Do not start a silent/One Tap authentication attempt here. On the web,
    // that can open Google's account verification UI as soon as the app loads.
    // Authentication must only begin after the user presses the Google button.
  }

  @override
  Future<void> signIn() async {
    _error = null;
    notifyListeners();
    try {
      final unavailableMessage = oauthUnavailableMessage;
      if (unavailableMessage != null) {
        throw StateError(unavailableMessage);
      }
      if (_isDesktop) {
        await _desktopAuthorize(const ['openid', 'email', 'profile']);
        return;
      }
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw StateError('กรุณาใช้ปุ่ม Google ที่แสดงบนหน้าเว็บ');
      }
      await GoogleSignIn.instance.authenticate();
    } catch (error) {
      _error = _friendlyError(error);
      notifyListeners();
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    if (_isDesktop) {
      _desktopUser = null;
      _desktopTokens = null;
      _desktopScopes.clear();
      _readAccessGranted = false;
      notifyListeners();
      return;
    }
    await GoogleSignIn.instance.signOut();
    _pluginAccount = null;
    _checkingReadAccess = false;
    _readAccessGranted = false;
    notifyListeners();
  }

  @override
  Future<void> disconnect() async {
    if (_isDesktop) {
      await signOut();
      return;
    }
    await GoogleSignIn.instance.disconnect();
    _pluginAccount = null;
    _checkingReadAccess = false;
    _readAccessGranted = false;
    notifyListeners();
  }

  @override
  Future<void> requestReadAccess() async {
    if (_isDesktop) {
      if (_desktopUser == null) {
        throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
      }
      _checkingReadAccess = true;
      _error = null;
      notifyListeners();
      try {
        await _desktopAuthorize(readAccessScopes);
        _readAccessGranted = true;
      } catch (error) {
        _readAccessGranted = false;
        _error = _friendlyError(error);
        rethrow;
      } finally {
        _checkingReadAccess = false;
        notifyListeners();
      }
      return;
    }
    final current = _pluginAccount;
    if (current == null) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
    }

    _checkingReadAccess = true;
    _error = null;
    notifyListeners();
    try {
      await current.authorizationClient.authorizeScopes(readAccessScopes);
      _readAccessGranted = true;
    } catch (error) {
      _readAccessGranted = false;
      _error = _friendlyError(error);
      rethrow;
    } finally {
      _checkingReadAccess = false;
      notifyListeners();
    }
  }

  Future<void> _checkReadAccess(GoogleSignInAccount current) async {
    try {
      final authorization = await current.authorizationClient
          .authorizationForScopes(readAccessScopes);
      if (_pluginAccount?.id == current.id) {
        _readAccessGranted = authorization != null;
      }
    } catch (_) {
      if (_pluginAccount?.id == current.id) {
        _readAccessGranted = false;
      }
    } finally {
      if (_pluginAccount?.id == current.id) {
        _checkingReadAccess = false;
        notifyListeners();
      }
    }
  }

  @override
  Future<String> accessTokenFor(
    List<String> scopes, {
    bool promptIfNecessary = true,
  }) async {
    if (_isDesktop) {
      return _desktopAccessToken(scopes, promptIfNecessary: promptIfNecessary);
    }
    final current = _pluginAccount;
    if (current == null) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
    }
    final normalizedScopes = scopes.map((scope) => scope.trim()).toSet();
    if (normalizedScopes.isEmpty ||
        normalizedScopes.any((scope) => scope.isEmpty)) {
      throw ArgumentError.value(
        scopes,
        'scopes',
        'ต้องระบุ OAuth scopes ที่ถูกต้อง',
      );
    }
    final headers = await current.authorizationClient.authorizationHeaders(
      normalizedScopes.toList(growable: false),
      promptIfNecessary: promptIfNecessary,
    );
    if (headers == null || _pluginAccount?.id != current.id) {
      throw StateError(
        'สิทธิ์ Google ไม่พร้อมใช้งานหรือบัญชีเปลี่ยนระหว่างยืนยัน',
      );
    }
    String? authorization;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'authorization') {
        authorization = entry.value.trim();
        break;
      }
    }
    final match = authorization == null
        ? null
        : RegExp(
            r'^Bearer\s+(.+)$',
            caseSensitive: false,
          ).firstMatch(authorization);
    final token = match?.group(1)?.trim();
    if (token == null || token.isEmpty) {
      throw StateError(
        'Google ไม่ได้ส่ง access token สำหรับ Calendar verification',
      );
    }
    return token;
  }

  @override
  Future<GoogleApiClient> clientFor(
    List<String> scopes, {
    bool promptIfNecessary = true,
  }) async {
    if (_isDesktop) {
      if (_desktopUser == null) {
        throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
      }
      final accountId = _desktopUser!.id;
      return GoogleApiClient.withHeaderProvider(() async {
        if (_desktopUser?.id != accountId) {
          throw StateError('บัญชี Google เปลี่ยนหรือถูกตัดการเชื่อมต่อ');
        }
        final token = await _desktopAccessToken(
          scopes,
          promptIfNecessary: false,
        );
        return {'Authorization': 'Bearer $token'};
      });
    }
    final current = _pluginAccount;
    if (current == null) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
    }
    final normalizedScopes = scopes.map((scope) => scope.trim()).toSet();
    if (normalizedScopes.isEmpty ||
        normalizedScopes.any((scope) => scope.isEmpty)) {
      throw ArgumentError.value(
        scopes,
        'scopes',
        'ต้องระบุ OAuth scopes ที่ถูกต้อง',
      );
    }
    final headers = await current.authorizationClient.authorizationHeaders(
      normalizedScopes.toList(growable: false),
      promptIfNecessary: promptIfNecessary,
    );
    if (headers == null) {
      throw StateError('ยังไม่ได้อนุญาตสิทธิ์ที่จำเป็น');
    }
    final accountId = current.id;
    return GoogleApiClient.withHeaderProvider(() async {
      final activeAccount = _pluginAccount;
      if (activeAccount == null || activeAccount.id != accountId) {
        throw StateError(
          'บัญชี Google เปลี่ยนหรือถูกตัดการเชื่อมต่อ กรุณาเชื่อมต่อใหม่',
        );
      }
      final refreshedHeaders = await activeAccount.authorizationClient
          .authorizationHeaders(
            normalizedScopes.toList(growable: false),
            promptIfNecessary: false,
          );
      if (refreshedHeaders == null) {
        throw StateError(
          'สิทธิ์ Google หมดอายุหรือถูกเพิกถอน กรุณาเชื่อมต่อบัญชีและอนุญาตใหม่',
        );
      }
      if (_pluginAccount?.id != accountId) {
        throw StateError('บัญชี Google เปลี่ยนระหว่างส่งคำขอ กรุณาลองใหม่');
      }
      return refreshedHeaders;
    });
  }

  Future<void> _desktopAuthorize(List<String> scopes) async {
    final wanted = <String>{
      'openid',
      'email',
      'profile',
      ..._desktopScopes,
      ...scopes,
    };
    final tokens = await DesktopGoogleOAuth.authorize(
      clientId: _desktopClientId,
      clientSecret: _desktopClientSecret,
      scopes: wanted.toList(growable: false),
    );
    _desktopTokens = tokens;
    _desktopScopes
      ..clear()
      ..addAll(wanted);
    final claims = _idTokenClaims(tokens.idToken);
    if (claims != null) {
      _desktopUser = GoogleUser(
        id: claims['sub'] as String? ?? '',
        email: claims['email'] as String? ?? '',
        displayName: claims['name'] as String?,
        photoUrl: claims['picture'] as String?,
      );
    }
    _error = null;
    notifyListeners();
  }

  Map<String, dynamic>? _idTokenClaims(String? idToken) {
    if (idToken == null) return null;
    final parts = idToken.split('.');
    if (parts.length < 2) return null;
    try {
      final payload = base64Url.normalize(parts[1]);
      return jsonDecode(utf8.decode(base64Url.decode(payload)))
          as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<String> _desktopAccessToken(
    List<String> scopes, {
    required bool promptIfNecessary,
  }) async {
    if (_desktopUser == null) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
    }
    final missing = scopes.where((scope) => !_desktopScopes.contains(scope));
    if (missing.isNotEmpty) {
      if (!promptIfNecessary) {
        throw StateError('ยังไม่ได้อนุญาตสิทธิ์ที่จำเป็น');
      }
      await _desktopAuthorize(scopes);
    }
    var tokens = _desktopTokens;
    if (tokens == null) {
      throw StateError('สิทธิ์ Google ไม่พร้อมใช้งาน');
    }
    if (DateTime.now().isAfter(tokens.expiry)) {
      final refreshToken = tokens.refreshToken;
      if (refreshToken == null) {
        if (!promptIfNecessary) {
          throw StateError('สิทธิ์ Google หมดอายุ กรุณาเชื่อมต่อใหม่');
        }
        await _desktopAuthorize(scopes);
        tokens = _desktopTokens!;
      } else {
        tokens = await DesktopGoogleOAuth.refresh(
          clientId: _desktopClientId,
          clientSecret: _desktopClientSecret,
          refreshToken: refreshToken,
        );
        _desktopTokens = tokens;
      }
    }
    return tokens.accessToken;
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    if (text.contains('clientId') || text.contains('client_id')) {
      return 'ยังไม่ได้ตั้งค่า Google OAuth Client ID';
    }
    return text.replaceFirst('Exception: ', '');
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

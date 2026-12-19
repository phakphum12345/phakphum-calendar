import 'package:http/http.dart' as http;

/// Creates Google API clients only while the captured Google account is active.
///
/// A Calendar controller owns one account identity for its lifetime. OAuth
/// scopes may be requested lazily, but a later account switch must never cause
/// a new scope client to be created for a different account under the original
/// controller's Calendar cache namespace.
class AccountBoundGoogleClientFactory {
  AccountBoundGoogleClientFactory({
    required this.accountId,
    required this.activeAccountId,
    required this.clientForScopes,
  }) {
    if (accountId.trim().isEmpty) {
      throw ArgumentError.value(accountId, 'accountId', 'Account ID is required.');
    }
  }

  final String accountId;
  final String? Function() activeAccountId;
  final Future<http.Client> Function(List<String> scopes) clientForScopes;

  Future<http.Client> call(List<String> scopes) async {
    _ensureBoundAccount();
    final client = await clientForScopes(List<String>.unmodifiable(scopes));
    if (activeAccountId() != accountId) {
      client.close();
      throw StateError(
        'The Google account changed while Calendar authorization was being prepared. '
        'Reopen the Calendar workflow for the active account.',
      );
    }
    return client;
  }

  void _ensureBoundAccount() {
    if (activeAccountId() != accountId) {
      throw StateError(
        'This Calendar workflow belongs to a different Google account. '
        'Reopen the workflow after switching accounts.',
      );
    }
  }
}

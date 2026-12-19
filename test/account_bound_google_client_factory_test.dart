import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:phakphum_calendar/core/google/account_bound_google_client_factory.dart';

void main() {
  test('rejects a new scope request after the active account changes', () async {
    var activeAccountId = 'account-a';
    var factoryCalls = 0;
    final factory = AccountBoundGoogleClientFactory(
      accountId: 'account-a',
      activeAccountId: () => activeAccountId,
      clientForScopes: (_) async {
        factoryCalls++;
        return _RecordingClient();
      },
    );

    activeAccountId = 'account-b';
    await expectLater(factory(['calendar.readonly']), throwsStateError);
    expect(factoryCalls, 0);
  });

  test('closes a client if the account changes while authorization is pending',
      () async {
    var activeAccountId = 'account-a';
    final authorization = Completer<http.Client>();
    final created = _RecordingClient();
    final factory = AccountBoundGoogleClientFactory(
      accountId: 'account-a',
      activeAccountId: () => activeAccountId,
      clientForScopes: (_) => authorization.future,
    );

    final pending = factory(['calendar.events']);
    await Future<void>.delayed(Duration.zero);
    activeAccountId = 'account-b';
    authorization.complete(created);

    await expectLater(pending, throwsStateError);
    expect(created.closeCalls, 1);
  });

  test('returns the client when the captured account remains active', () async {
    var activeAccountId = 'account-a';
    final created = _RecordingClient();
    final factory = AccountBoundGoogleClientFactory(
      accountId: 'account-a',
      activeAccountId: () => activeAccountId,
      clientForScopes: (_) async => created,
    );

    final client = await factory(['calendar.readonly']);
    expect(client, same(created));
    client.close();
    expect(created.closeCalls, 1);
  });
}

class _RecordingClient extends http.BaseClient {
  int closeCalls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode('ok')),
      200,
    );
  }

  @override
  void close() {
    closeCalls++;
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_exchange/presentation/widgets/shift_transaction_history_panel.dart';

void main() {
  final transaction = <String, dynamic>{
    'id': 'transaction-1',
    'mode': 'personal',
    'type': 'give_up',
    'status': 'approved',
    'sync_status': 'not_started',
    'version': 2,
    'created_at': '2026-11-17T01:00:00Z',
    'updated_at': '2026-11-17T02:00:00Z',
    'organization_id': null,
    'participants': [
      {'employee_id': 'A', 'role': 'requester', 'name': 'Alice'},
      {'employee_id': 'B', 'role': 'recipient', 'name': 'Bob'},
    ],
    'transfers': [
      {
        'transfer_key': 'transfer-1',
        'shift_id': 'shift-1',
        'from_employee_id': 'A',
        'to_employee_id': 'B',
        'shift_code': 'morning',
        'starts_at': '2026-11-18T01:00:00Z',
        'ends_at': '2026-11-18T09:00:00Z',
        'purpose': 'give_up',
        'fulfilled_at': null,
      },
    ],
    'calendar_events': [
      {
        'transfer_key': 'transfer-1',
        'provider': 'google',
        'calendar_id': 'primary',
        'event_id': 'event-1',
        'sync_id': 'sync-1',
        'etag': 'etag-1',
      },
    ],
    'sync_attempts': [
      {
        'attempt_number': 1,
        'status': 'completed',
      },
    ],
    'timeline': [
      {
        'id': 1,
        'event_type': 'created',
        'transaction_version': 1,
        'actor_name': 'Alice',
        'data': {'mode': 'personal'},
        'occurred_at': '2026-11-17T01:00:00Z',
      },
    ],
  };

  test('preserves request correlation when a GET transport fails', () async {
    String? sentRequestId;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-token',
      httpClient: MockClient((request) async {
        sentRequestId = request.headers['x-request-id'];
        throw http.ClientException('connection closed');
      }),
    );

    await expectLater(
      client.getCurrentUser(),
      throwsA(
        isA<ShiftTransactionApiException>()
            .having((error) => error.statusCode, 'statusCode', 0)
            .having((error) => error.code, 'code', 'network_error')
            .having((error) => error.correlationId, 'correlationId', isNotEmpty),
      ),
    );
    expect(sentRequestId, isNotEmpty);
    client.close();
  });

  test('preserves request correlation for an ambiguous POST without retrying', () async {
    var requestCount = 0;
    String? sentRequestId;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-token',
      httpClient: MockClient((request) async {
        requestCount++;
        sentRequestId = request.headers['x-request-id'];
        throw http.ClientException('connection closed after request dispatch');
      }),
    );

    await expectLater(
      client.confirmTransaction('transaction-1'),
      throwsA(
        isA<ShiftTransactionApiException>()
            .having((error) => error.statusCode, 'statusCode', 0)
            .having((error) => error.code, 'code', 'network_error')
            .having((error) => error.correlationId, 'correlationId', isNotEmpty),
      ),
    );
    expect(sentRequestId, isNotEmpty);
    expect(requestCount, 1);
    client.close();
  });

  test('loads authenticated transaction history and preserves server timeline', () async {
    Uri? requestedUri;
    String? authorization;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requestedUri = request.url;
        authorization = request.headers['Authorization'];
        return http.Response(jsonEncode({'data': [transaction]}), 200);
      }),
    );

    final result = await client.listTransactions(
      mode: 'personal',
      month: '2026-11',
    );

    expect(requestedUri!.path, '/api/v1/shift-transactions');
    expect(requestedUri!.queryParameters, {'mode': 'personal', 'month': '2026-11'});
    expect(authorization, 'Bearer google-id-token');
    expect(result, hasLength(1));
    expect(result.single.id, 'transaction-1');
    expect(result.single.timeline.single['event_type'], 'created');
    expect(result.single.calendarEvents.single['event_id'], 'event-1');
    expect(result.single.calendarEvents.single['etag'], 'etag-1');
    expect(result.single.calendarEvents.single['sync_id'], 'sync-1');
    expect(result.single.syncAttempts.single['attempt_number'], 1);
    expect(result.single.participants.first.containsKey('account_subject'), isFalse);
    client.close();
  });

  test('loads a single transaction using its encoded ID', () async {
    Uri? requestedUri;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test/',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestedUri = request.url;
        return http.Response(jsonEncode({'data': transaction}), 200);
      }),
    );

    final result = await client.getTransaction('transaction-1');

    expect(requestedUri!.path, '/api/v1/shift-transactions/transaction-1');
    expect(result.transfers.single['shift_code'], 'morning');
    client.close();
  });

  test('creates transactions with idempotency and exposes lifecycle actions', () async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({'data': transaction}), 200);
      }),
    );

    await client.createTransaction(
      mode: 'personal',
      type: 'give_up',
      participants: const [
        {'account_subject': 'alice', 'employee_id': 'A', 'role': 'requester'},
        {'account_subject': 'bob', 'employee_id': 'B', 'role': 'recipient'},
      ],
      transfers: const [
        {
          'id': 'transfer-1',
          'shift_id': 'shift-1',
          'from_employee_id': 'A',
          'to_employee_id': 'B',
          'shift_code': 'morning',
          'starts_at': '2026-11-18T08:00:00Z',
          'ends_at': '2026-11-18T16:00:00Z',
          'purpose': 'give_up',
        },
      ],
      idempotencyKey: 'request-unique-001',
    );
    await client.confirmTransaction('transaction-1');
    await client.rejectTransaction('transaction-1', reason: 'Unavailable');
    await client.approveTransaction('transaction-1', note: 'Approved');
    await client.rejectByApprover('transaction-1', reason: 'Policy');
    await client.cancelTransaction('transaction-1');
    await client.startCalendarSync('transaction-1', previewConfirmed: true);
    await client.completeCalendarSync(
      'transaction-1',
      calendarEventIds: const ['event-1'],
    );
    await client.completeCalendarSyncWithEvents(
      'transaction-1',
      calendarEvents: const [
        ShiftTransactionCalendarEventMapping(
          transferId: 'transfer-1',
          provider: 'google',
          calendarId: 'primary',
          eventId: 'provider-event-1',
          etag: 'etag-1',
          syncId: 'canonical-sync-1',
        ),
      ],
    );
    await client.verifyCalendarSync(
      'transaction-1',
      googleAccessToken: 'short-lived-google-access-token',
    );
    await client.failCalendarSync('transaction-1', reason: 'Retry later');
    await client.fulfillTransfer('transaction-1', transferId: 'transfer-1');

    expect(requests, hasLength(12));
    expect(requests.first.method, 'POST');
    expect(requests.first.headers['Authorization'], 'Bearer google-id-token');
    expect(requests.first.headers['Idempotency-Key'], 'request-unique-001');
    expect(jsonDecode(requests.first.body), containsPair('type', 'give_up'));
    expect(requests.map((request) => request.url.path), [
      '/api/v1/shift-transactions',
      '/api/v1/shift-transactions/transaction-1/confirm',
      '/api/v1/shift-transactions/transaction-1/reject',
      '/api/v1/shift-transactions/transaction-1/approve',
      '/api/v1/shift-transactions/transaction-1/reject-by-approver',
      '/api/v1/shift-transactions/transaction-1/cancel',
      '/api/v1/shift-transactions/transaction-1/calendar-sync/start',
      '/api/v1/shift-transactions/transaction-1/calendar-sync/complete',
      '/api/v1/shift-transactions/transaction-1/calendar-sync/complete',
      '/api/v1/shift-transactions/transaction-1/calendar-sync/verify',
      '/api/v1/shift-transactions/transaction-1/calendar-sync/fail',
      '/api/v1/shift-transactions/transaction-1/fulfill',
    ]);
    expect(jsonDecode(requests[6].body), {'preview_confirmed': true});
    expect(jsonDecode(requests[7].body), {'calendar_event_ids': ['event-1']});
    expect(jsonDecode(requests[8].body), {
      'calendar_events': [
        {
          'transfer_id': 'transfer-1',
          'provider': 'google',
          'calendar_id': 'primary',
          'event_id': 'provider-event-1',
          'sync_id': 'canonical-sync-1',
          'etag': 'etag-1',
        },
      ],
    });
    expect(jsonDecode(requests[9].body), {
      'google_access_token': 'short-lived-google-access-token',
    });
    expect(jsonDecode(requests[11].body), {'transfer_id': 'transfer-1'});
    client.close();
  });

  test('rejects duplicate structured transfer mappings before making a request', () {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    expect(
      () => client.completeCalendarSyncWithEvents(
        'transaction-1',
        calendarEvents: const [
          ShiftTransactionCalendarEventMapping(
            transferId: 'transfer-1',
            provider: 'google',
            calendarId: 'primary',
            eventId: 'event-1',
          ),
          ShiftTransactionCalendarEventMapping(
            transferId: 'transfer-1',
            provider: 'google',
            calendarId: 'primary',
            eventId: 'event-2',
          ),
        ],
      ),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('rejects transaction creation without an idempotency key', () async {
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async => http.Response('{}', 200)),
    );

    expect(
      () => client.createTransaction(
        mode: 'personal',
        type: 'give_up',
        participants: const [],
        transfers: const [],
        idempotencyKey: ' ',
      ),
      throwsArgumentError,
    );
    client.close();
  });

  test('loads current account, organizations, and active organization members', () async {
    final requests = <http.Request>[];
    final responses = <Map<String, dynamic>>[
      {
        'data': {'id': '7', 'email': 'alice@example.com', 'name': 'Alice'},
      },
      {
        'data': [
          {
            'id': 'org-uuid',
            'name': 'Radiology',
            'slug': 'radiology',
            'employee_id': 'A',
            'role': 'owner',
          },
        ],
      },
      {
        'data': [
          {
            'user_id': '7',
            'name': 'Alice',
            'email': 'alice@example.com',
            'employee_id': 'A',
            'role': 'owner',
            'status': 'active',
          },
          {
            'user_id': '8',
            'name': 'Bob',
            'email': 'bob@example.com',
            'employee_id': 'B',
            'role': 'staff',
            'status': 'active',
          },
        ],
      },
    ];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode(responses.removeAt(0)), 200);
      }),
    );

    final account = await client.getCurrentUser();
    final organizations = await client.listOrganizations();
    final members = await client.listOrganizationMembers('org-uuid');

    expect(account.id, '7');
    expect(account.email, 'alice@example.com');
    expect(organizations.single.employeeId, 'A');
    expect(organizations.single.role, 'owner');
    expect(members.map((member) => member.userId), ['7', '8']);
    expect(members.last.employeeId, 'B');
    expect(members.last.email, 'bob@example.com');
    expect(requests.map((request) => request.url.path), [
      '/api/v1/me',
      '/api/v1/organizations',
      '/api/v1/organizations/org-uuid/members',
    ]);
    expect(
      requests.every((request) => request.headers['Authorization'] == 'Bearer google-id-token'),
      isTrue,
    );
    client.close();
  });

  test('returns no organizations when the server scope is empty', () async {
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient(
        (request) async => http.Response(jsonEncode({'data': []}), 200),
      ),
    );

    expect(await client.listOrganizations(), isEmpty);
    client.close();
  });

  test('rejects malformed current account responses', () async {
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient(
        (request) async => http.Response(jsonEncode({'data': []}), 200),
      ),
    );

    await expectLater(client.getCurrentUser(), throwsFormatException);
    client.close();
  });

  test('rejects an empty organization ID before making a request', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.listOrganizationMembers(' '),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('does not make a request without a Google ID token', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => null,
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.listTransactions(),
      throwsA(isA<ShiftTransactionApiException>().having(
        (error) => error.statusCode,
        'statusCode',
        401,
      )),
    );
    expect(requestCount, 0);
    client.close();
  });

  test('surfaces server authentication and authorization errors', () async {
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'expired-token',
      httpClient: MockClient((request) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'unauthenticated',
            'message': 'A valid Google ID token is required.',
          },
        }),
        401,
      )),
    );

    await expectLater(
      client.listTransactions(),
      throwsA(isA<ShiftTransactionApiException>().having(
        (error) => error.message,
        'message',
        'A valid Google ID token is required.',
      )),
    );
    client.close();
  });

  test('preserves structured server error code, details, and correlation ID', () async {
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'revision_conflict',
            'message': 'The schedule has changed.',
            'details': {
              'expected_revision': 4,
              'actual_revision': 5,
            },
          },
        }),
        409,
        headers: {'x-request-id': 'server-request-123'},
      )),
    );

    await expectLater(
      client.listTransactions(),
      throwsA(isA<ShiftTransactionApiException>()
          .having((error) => error.statusCode, 'statusCode', 409)
          .having((error) => error.code, 'code', 'revision_conflict')
          .having((error) => error.message, 'message', 'The schedule has changed.')
          .having((error) => error.correlationId, 'correlationId', 'server-request-123')
          .having(
            (error) => error.details,
            'details',
            {'expected_revision': 4, 'actual_revision': 5},
          )),
    );
    client.close();
  });

  test('uses a valid response-body request ID when the header is invalid', () async {
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async => http.Response(
        jsonEncode({
          'request_id': 'body-request-123',
          'error': {
            'code': 'revision_conflict',
            'message': 'The schedule has changed.',
          },
        }),
        409,
        headers: {'x-request-id': 'invalid request id'},
      )),
    );

    await expectLater(
      client.listTransactions(),
      throwsA(isA<ShiftTransactionApiException>().having(
        (error) => error.correlationId,
        'correlationId',
        'body-request-123',
      )),
    );
    client.close();
  });

  test('preserves structured errors for transaction POST and organization PUT', () async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'revision_conflict',
              'message': 'The schedule has changed.',
              'details': {'expected_revision': 4, 'actual_revision': 5},
            },
          }),
          409,
          headers: {
            'x-request-id': request.method == 'POST'
                ? 'post-request-123'
                : 'put-request-123',
          },
        );
      }),
    );

    final structuredError = isA<ShiftTransactionApiException>()
        .having((error) => error.statusCode, 'statusCode', 409)
        .having((error) => error.code, 'code', 'revision_conflict')
        .having((error) => error.message, 'message', 'The schedule has changed.')
        .having(
          (error) => error.details,
          'details',
          {'expected_revision': 4, 'actual_revision': 5},
        );

    await expectLater(
      client.createTransaction(
        mode: 'personal',
        type: 'give_up',
        participants: const [],
        transfers: const [],
        idempotencyKey: 'structured-error-post-001',
      ),
      throwsA(structuredError.having(
        (error) => error.correlationId,
        'correlationId',
        'post-request-123',
      )),
    );

    await expectLater(
      client.linkOrganizationSchedule(
        organizationId: 'org-1',
        scheduleId: 'schedule-1',
      ),
      throwsA(structuredError.having(
        (error) => error.correlationId,
        'correlationId',
        'put-request-123',
      )),
    );

    expect(requests.map((request) => request.method), ['POST', 'PUT']);
    client.close();
  });

  test('reports an unconfigured API URL without network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: '',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.listTransactions(),
      throwsA(isA<ShiftTransactionApiException>()),
    );
    expect(requestCount, 0);
    client.close();
  });

  testWidgets('does not request transaction history when API URL is unconfigured', (tester) async {
    var tokenRequests = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: '',
      idTokenProvider: () async {
        tokenRequests++;
        return 'token';
      },
      httpClient: MockClient((request) async {
        fail('No HTTP request should be made without an API URL.');
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShiftTransactionHistoryPanel(apiClient: client),
        ),
      ),
    );

    expect(find.text('Transaction history is not configured'), findsOneWidget);
    expect(tokenRequests, 0);
    client.close();
  });


  test('lists employment profiles in the authenticated personal scope', () async {
    Uri? requestedUri;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requestedUri = request.url;
        expect(request.headers['Authorization'], 'Bearer google-id-token');
        return http.Response(jsonEncode({
          'data': [
            {
              'id': 'profile-1',
              'employee_id': 'EMP-1',
              'compensation_basis': 'per_shift',
              'base_amount': '1500.0000',
              'version': 1,
            },
          ],
        }), 200);
      }),
    );

    final profiles = await client.listEmploymentProfiles(employeeId: 'EMP-1');

    expect(requestedUri!.path, '/api/v1/shift-pay/employment-profiles');
    expect(requestedUri!.queryParameters, {'employee_id': 'EMP-1'});
    expect(profiles.single['id'], 'profile-1');
    expect(profiles.single['version'], 1);
    client.close();
  });

  test('creates versioned employment profiles with idempotency and separate axes', () async {
    http.Request? captured;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({
          'data': {
            'id': 'profile-2',
            'employee_id': 'EMP-2',
            'employment_relationship': 'independent_contractor',
            'employment_term': 'project',
            'compensation_basis': 'per_task',
            'shift_pay_rule_classification': 'dailyPaid',
            'payment_frequency': 'per_milestone',
            'base_amount': '250.00',
            'version': 2,
          },
        }), 201);
      }),
    );

    final result = await client.createEmploymentProfile(
      employeeId: 'EMP-2',
      employmentRelationship: 'independent_contractor',
      employmentTerm: 'project',
      compensationBasis: 'per_task',
      shiftPayRuleClassification: 'dailyPaid',
      paymentFrequency: 'per_milestone',
      currencyCode: 'THB',
      baseAmount: '250.00',
      payName: 'เวรดึก',
      effectiveFrom: '2026-11-29',
      idempotencyKey: 'employment-profile-test-001',
    );

    expect(captured!.method, 'POST');
    expect(captured!.url.path, '/api/v1/shift-pay/employment-profiles');
    expect(captured!.headers['Authorization'], 'Bearer google-id-token');
    expect(captured!.headers['Idempotency-Key'], 'employment-profile-test-001');
    expect(jsonDecode(captured!.body), {
      'employee_id': 'EMP-2',
      'pay_name': 'เวรดึก',
      'employment_relationship': 'independent_contractor',
      'employment_term': 'project',
      'compensation_basis': 'per_task',
      'shift_pay_rule_classification': 'dailyPaid',
      'payment_frequency': 'per_milestone',
      'currency_code': 'THB',
      'base_amount': '250.00',
      'effective_from': '2026-11-29',
    });
    expect(result['version'], 2);
    client.close();
  });

  test('does not create a profile when API is unconfigured', () async {
    var tokenRequests = 0;
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: '',
      idTokenProvider: () async {
        tokenRequests++;
        return 'google-id-token';
      },
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.createEmploymentProfile(
        employeeId: 'EMP-2',
        employmentRelationship: 'employee',
        employmentTerm: 'permanent',
        compensationBasis: 'per_shift',
        paymentFrequency: 'monthly',
        currencyCode: 'THB',
        baseAmount: '900',
        payName: 'เวรดึก',
        effectiveFrom: '2026-11-29',
        idempotencyKey: 'employment-profile-local-blocked',
      ),
      throwsA(
        isA<ShiftTransactionApiException>()
            .having((error) => error.statusCode, 'statusCode', 503)
            .having((error) => error.code, 'code', 'backend_not_configured'),
      ),
    );
    expect(tokenRequests, 0);
    expect(requestCount, 0);
    client.close();
  });

  test('resolves the effective employment profile for an employee and date', () async {
    Uri? requestedUri;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requestedUri = request.url;
        return http.Response(jsonEncode({
          'data': {
            'id': 'profile-effective',
            'employee_id': 'EMP-1',
            'compensation_basis': 'per_shift',
            'version': 3,
          },
        }), 200);
      }),
    );

    final profile = await client.getEffectiveEmploymentProfile(
      employeeId: 'EMP-1',
      date: '2026-11-29',
    );

    expect(requestedUri!.path, '/api/v1/shift-pay/employment-profiles/effective');
    expect(requestedUri!.queryParameters, {
      'employee_id': 'EMP-1',
      'date': '2026-11-29',
    });
    expect(profile!['version'], 3);
    client.close();
  });

  test('loads and version-safely updates Personal / Hybrid Shift Pay profile', () async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          return http.Response(jsonEncode({
            'data': {'mode': 'personal', 'version': 4, 'personal_rules': []},
          }), 200);
        }
        return http.Response(jsonEncode({
          'data': {'mode': 'hybrid', 'version': 5, 'personal_rules': jsonDecode(request.body)['personal_rules']},
        }), 200);
      }),
    );

    final current = await client.getShiftPayProfile();
    expect(current['version'], 4);
    final rules = [
      {
        'id': 'night-ward',
        'employment_type': 'dailyPaid',
        'day_category': 'regularWeekday',
        'shift_type_id': 'night',
        'fixed_amount': 850,
      },
    ];
    final updated = await client.updateShiftPayProfile(
      expectedVersion: 4,
      mode: 'hybrid',
      organizationId: 'org-1',
      personalRules: rules,
    );

    expect(updated['version'], 5);
    expect(requests.map((request) => request.method), ['GET', 'PUT']);
    expect(requests.last.url.path, '/api/v1/shift-pay/profile');
    expect(requests.last.headers['Authorization'], 'Bearer google-id-token');
    final body = jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(body['expected_version'], 4);
    expect(body['mode'], 'hybrid');
    expect(body['organization_id'], 'org-1');
    expect(body['personal_rules'], rules);
    client.close();
  });

  test('loads and version-safely updates organization Shift Pay rules', () async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({
          'data': {
            'organization_id': 'org-one',
            'version': request.method == 'GET' ? 2 : 3,
            'rules': request.method == 'GET' ? [] : jsonDecode(request.body)['rules'],
          },
        }), 200);
      }),
    );

    final current = await client.getOrganizationShiftPayRules('org-one');
    expect(current['version'], 2);
    final rules = [
      {
        'id': 'holiday-night',
        'employment_type': 'salaried',
        'day_category': 'officialHoliday',
        'shift_type_id': 'night',
        'fixed_amount': 1200,
      },
    ];
    final updated = await client.updateOrganizationShiftPayRules(
      organizationId: 'org-one',
      expectedVersion: 2,
      rules: rules,
      weeklyDaysOff: const [6, 7],
      dateOverrides: const {'2026-12-05': 'officialHoliday'},
    );

    expect(updated['version'], 3);
    expect(requests.first.url.path, '/api/v1/organizations/org-one/shift-pay-rules');
    expect(requests.last.url.path, '/api/v1/organizations/org-one/shift-pay-rules');
    expect(jsonDecode(requests.last.body)['expected_version'], 2);
    expect(jsonDecode(requests.last.body)['rules'], rules);
    expect(jsonDecode(requests.last.body)['weekly_days_off'], [6, 7]);
    expect(
      jsonDecode(requests.last.body)['date_overrides'],
      {'2026-12-05': 'officialHoliday'},
    );
    client.close();
  });

  test('rejects empty employment profile idempotency keys before network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.createEmploymentProfile(
        employeeId: 'EMP-1',
        employmentRelationship: 'employee',
        employmentTerm: 'permanent',
        compensationBasis: 'monthly_salary',
        paymentFrequency: 'monthly',
        currencyCode: 'THB',
        baseAmount: '30000',
        effectiveFrom: '2026-11-29',
        idempotencyKey: ' ',
      ),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });
  test('links an organization Schedule with an authenticated PUT request', () async {
    http.Request? captured;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({
          'data': {
            'organization_id': 'org-1',
            'schedule_id': 'roster-1',
            'schedule_generation': 2,
            'schedule_fingerprint': List.filled(64, 'a').join(),
          },
        }), 201);
      }),
    );

    final result = await client.linkOrganizationSchedule(
      organizationId: 'org-1',
      scheduleId: 'roster-1',
    );

    expect(captured!.method, 'PUT');
    expect(captured!.url.path, '/api/v1/organizations/org-1/schedules/roster-1/link');
    expect(captured!.headers['Authorization'], 'Bearer google-id-token');
    expect(result['schedule_generation'], 2);
    client.close();
  });

  test('submits own work confirmation with an idempotency key and no employee override', () async {
    http.Request? captured;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({
          'data': {
            'id': 'confirmation-1',
            'employee_id': 'E001',
            'status': 'pending',
          },
        }), 201);
      }),
    );

    final result = await client.submitWorkConfirmation(
      organizationId: 'org-1',
      scheduleId: 'roster-1',
      date: '2026-11-28',
      shiftTypeId: 'night',
      location: 'Ward A',
      idempotencyKey: 'worked-shift-001',
    );

    expect(captured!.method, 'POST');
    expect(captured!.url.path, '/api/v1/organizations/org-1/work-confirmations');
    expect(captured!.headers['Idempotency-Key'], 'worked-shift-001');
    expect(jsonDecode(captured!.body), {
      'schedule_id': 'roster-1',
      'date': '2026-11-28',
      'shift_type_id': 'night',
      'location': 'Ward A',
    });
    expect(result['employee_id'], 'E001');
    client.close();
  });

  test('loads the manager queue and submits approval or rejection actions', () async {
    final requests = <http.Request>[];
    final responses = [
      {'data': [{'id': 'confirmation-1', 'status': 'pending'}]},
      {'data': {'id': 'confirmation-1', 'status': 'approved'}},
      {'data': {'id': 'confirmation-2', 'status': 'rejected'}},
    ];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode(responses.removeAt(0)), 200);
      }),
    );

    final queue = await client.listWorkConfirmations(
      organizationId: 'org-1',
      status: 'pending',
    );
    final approved = await client.approveWorkConfirmation(
      organizationId: 'org-1',
      confirmationId: 'confirmation-1',
    );
    final rejected = await client.rejectWorkConfirmation(
      organizationId: 'org-1',
      confirmationId: 'confirmation-2',
      reason: 'ไม่มีหลักฐานการปฏิบัติงานครบถ้วน',
    );

    expect(queue.single['status'], 'pending');
    expect(approved['status'], 'approved');
    expect(rejected['status'], 'rejected');
    expect(requests.map((request) => request.method), ['GET', 'POST', 'POST']);
    expect(requests[0].url.queryParameters, {'status': 'pending'});
    expect(requests[1].url.path, endsWith('/confirmation-1/approve'));
    expect(jsonDecode(requests[2].body), {'reason': 'ไม่มีหลักฐานการปฏิบัติงานครบถ้วน'});
    client.close();
  });

  test('rejects invalid work confirmation requests before network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.submitWorkConfirmation(
        organizationId: 'org-1',
        scheduleId: 'roster-1',
        date: '2026-11-28',
        shiftTypeId: 'night',
        idempotencyKey: ' ',
      ),
      throwsArgumentError,
    );
    await expectLater(
      client.rejectWorkConfirmation(
        organizationId: 'org-1',
        confirmationId: 'confirmation-1',
        reason: ' ',
      ),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('lists owned calculation snapshots and direct correction history', () async {
    final requests = <http.Request>[];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/shift-pay/snapshots') {
          return http.Response(jsonEncode({'data': [{'id': 'snapshot-1'}]}), 200);
        }
        if (request.url.path ==
            '/api/v1/shift-pay/snapshots/snapshot-1/corrections') {
          return http.Response(jsonEncode({'data': [{'id': 'correction-1'}]}), 200);
        }
        return http.Response(jsonEncode({'error': {'message': 'Not found'}}), 404);
      }),
    );

    final snapshots = await client.listShiftPayCalculationSnapshots();
    final corrections = await client.listShiftPayCalculationCorrections('snapshot-1');

    expect(snapshots.single['id'], 'snapshot-1');
    expect(corrections.single['id'], 'correction-1');
    expect(requests.map((request) => request.url.path), [
      '/api/v1/shift-pay/snapshots',
      '/api/v1/shift-pay/snapshots/snapshot-1/corrections',
    ]);
    expect(requests.every((request) => request.headers['Authorization'] ==
        'Bearer google-id-token'), isTrue);
    client.close();
  });

  test('rejects invalid calculation snapshot IDs and page limits before network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response(jsonEncode({'data': []}), 200);
      }),
    );

    await expectLater(
      client.listShiftPayCalculationCorrections('bad/id'),
      throwsArgumentError,
    );
    await expectLater(
      client.listShiftPayCalculationSnapshots(limit: 101),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('lists, issues and reads immutable monthly statements', () async {
    final requests = <http.Request>[];
    final responses = [
      {'data': [{'id': 'statement-1', 'status': 'issued'}]},
      {'data': {'id': 'statement-1', 'status': 'issued'}},
      {'data': {'id': 'statement-1', 'status': 'issued'}},
    ];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode(responses.removeAt(0)), 200);
      }),
    );

    final listed = await client.listMonthlyStatements(
      organizationId: 'org-1',
      employeeId: 'E001',
      period: '2026-11',
    );
    final issued = await client.issueMonthlyStatement(
      organizationId: 'org-1',
      employeeId: 'E001',
      period: '2026-11',
      idempotencyKey: 'statement-2026-11-E001',
    );
    final detail = await client.getMonthlyStatement(
      organizationId: 'org-1',
      statementId: 'statement-1',
    );

    expect(listed.single['status'], 'issued');
    expect(issued['id'], 'statement-1');
    expect(detail['id'], 'statement-1');
    expect(requests.map((request) => request.method), ['GET', 'POST', 'GET']);
    expect(requests[0].url.path, '/api/v1/organizations/org-1/shift-pay/statements');
    expect(requests[0].url.queryParameters, {
      'employee_id': 'E001',
      'period': '2026-11',
    });
    expect(requests[1].headers['Authorization'], 'Bearer google-id-token');
    expect(requests[1].headers['Idempotency-Key'], 'statement-2026-11-E001');
    expect(jsonDecode(requests[1].body), {
      'employee_id': 'E001',
      'period': '2026-11',
    });
    expect(requests[2].url.path, endsWith('/statements/statement-1'));
    client.close();
  });

  test('lists only the authenticated employee monthly statements endpoint', () async {
    http.Request? captured;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({'data': []}), 200);
      }),
    );

    final statements = await client.listMyMonthlyStatements(
      organizationId: 'org-1',
      period: '2026-11',
    );

    expect(statements, isEmpty);
    expect(captured!.method, 'GET');
    expect(captured!.url.path,
        '/api/v1/organizations/org-1/shift-pay/my-statements');
    expect(captured!.url.queryParameters, {'period': '2026-11'});
    expect(captured!.headers['Authorization'], 'Bearer google-id-token');
    client.close();
  });

  test('lists and creates authenticated personal shift-pay estimates', () async {
    final requests = <http.Request>[];
    final responses = [
      {'data': [{'id': 'estimate-1', 'status': 'estimate'}]},
      {'data': {'id': 'estimate-1', 'status': 'estimate'}},
    ];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        final statusCode = request.method == 'POST' ? 201 : 200;
        return http.Response(jsonEncode(responses.removeAt(0)), statusCode);
      }),
    );

    final listed = await client.listPersonalShiftPayEstimates(period: '2026-11');
    final created = await client.createPersonalShiftPayEstimate(
      profileId: 'profile-1',
      period: '2026-11',
      workItems: const [
        {'date': '2026-11-03', 'units': '1.0000'},
      ],
      idempotencyKey: 'personal-estimate-2026-11-001',
    );

    expect(listed.single['id'], 'estimate-1');
    expect(created['status'], 'estimate');
    expect(requests.map((request) => request.method), ['GET', 'POST']);
    expect(requests[0].url.path, '/api/v1/shift-pay/personal-estimates');
    expect(requests[0].url.queryParameters, {'period': '2026-11', 'limit': '50'});
    expect(requests[1].url.path, '/api/v1/shift-pay/personal-estimates');
    expect(requests[1].headers['Authorization'], 'Bearer google-id-token');
    expect(requests[1].headers['Idempotency-Key'], 'personal-estimate-2026-11-001');
    expect(jsonDecode(requests[1].body), {
      'profile_id': 'profile-1',
      'period': '2026-11',
      'work_items': [
        {'date': '2026-11-03', 'units': '1.0000'},
      ],
    });
    client.close();
  });

  test('lists, issues and corrects private personal statements', () async {
    final requests = <http.Request>[];
    final responses = [
      {
        'data': [
          {'id': 'statement-1', 'estimate_id': 'estimate-1', 'status': 'issued'},
        ],
      },
      {'data': {'id': 'statement-1', 'estimate_id': 'estimate-1', 'status': 'issued'}},
      {'data': {'id': 'statement-2', 'estimate_id': 'estimate-2', 'version': 2}},
    ];
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        requests.add(request);
        final statusCode = request.method == 'POST' ? 201 : 200;
        return http.Response(jsonEncode(responses.removeAt(0)), statusCode);
      }),
    );

    final listed = await client.listPersonalShiftPayStatements(period: '2026-11');
    final issued = await client.issuePersonalShiftPayStatement(
      estimateId: 'estimate-1',
      idempotencyKey: 'personal-statement-issue-001',
    );
    final corrected = await client.correctPersonalShiftPayStatement(
      statementId: 'statement-1',
      estimateId: 'estimate-2',
      reason: 'Corrected self-reported inputs',
      idempotencyKey: 'personal-statement-correction-001',
    );

    expect(listed.single['id'], 'statement-1');
    expect(issued['status'], 'issued');
    expect(corrected['version'], 2);
    expect(requests[0].url.path, '/api/v1/shift-pay/personal-statements');
    expect(requests[0].url.queryParameters, {'period': '2026-11', 'limit': '50'});
    expect(requests[1].url.path, '/api/v1/shift-pay/personal-statements');
    expect(requests[1].headers['Authorization'], 'Bearer google-id-token');
    expect(requests[1].headers['Idempotency-Key'], 'personal-statement-issue-001');
    expect(jsonDecode(requests[1].body), {'estimate_id': 'estimate-1'});
    expect(
      requests[2].url.path,
      '/api/v1/shift-pay/personal-statements/statement-1/corrections',
    );
    expect(requests[2].headers['Idempotency-Key'], 'personal-statement-correction-001');
    expect(jsonDecode(requests[2].body), {
      'estimate_id': 'estimate-2',
      'reason': 'Corrected self-reported inputs',
    });
    client.close();
  });

  test('rejects invalid personal statement arguments before network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.issuePersonalShiftPayStatement(
        estimateId: 'bad/id',
        idempotencyKey: 'personal-statement-001',
      ),
      throwsArgumentError,
    );
    await expectLater(
      client.correctPersonalShiftPayStatement(
        statementId: 'statement-1',
        estimateId: 'estimate-1',
        reason: ' ',
        idempotencyKey: 'personal-statement-correction-001',
      ),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('rejects invalid personal estimate arguments before network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response(jsonEncode({'data': []}), 200);
      }),
    );

    await expectLater(
      client.createPersonalShiftPayEstimate(
        profileId: 'bad/id',
        period: '2026-11',
        idempotencyKey: 'estimate-001',
      ),
      throwsArgumentError,
    );
    await expectLater(
      client.listPersonalShiftPayEstimates(limit: 101),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('rejects an empty monthly statement idempotency key before network access', () async {
    var requestCount = 0;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'token',
      httpClient: MockClient((request) async {
        requestCount++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.issueMonthlyStatement(
        organizationId: 'org-1',
        employeeId: 'E001',
        period: '2026-11',
        idempotencyKey: ' ',
      ),
      throwsArgumentError,
    );
    expect(requestCount, 0);
    client.close();
  });

  test('creates an immutable monthly statement correction with reason and idempotency', () async {
    http.Request? captured;
    final client = ShiftTransactionApiClient(
      baseUrl: 'https://calendar.example.test',
      idTokenProvider: () async => 'google-id-token',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({
          'data': {
            'id': 'statement-2',
            'version': 2,
            'supersedes_statement_id': 'statement-1',
            'correction_reason': 'Corrected rate',
          },
        }), 201);
      }),
    );

    final result = await client.correctMonthlyStatement(
      organizationId: 'org-1',
      statementId: 'statement-1',
      reason: 'Corrected rate',
      idempotencyKey: 'statement-correction-001',
    );

    expect(captured!.method, 'POST');
    expect(captured!.url.path, endsWith('/statements/statement-1/corrections'));
    expect(captured!.headers['Authorization'], 'Bearer google-id-token');
    expect(captured!.headers['Idempotency-Key'], 'statement-correction-001');
    expect(jsonDecode(captured!.body), {'reason': 'Corrected rate'});
    expect(result['version'], 2);
    expect(result['supersedes_statement_id'], 'statement-1');
    client.close();
  });

}

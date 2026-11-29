import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_day.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_assignment.dart';
import 'package:phakphum_calendar/domain/entities/shift_type.dart';
import 'package:phakphum_calendar/core/di/app_dependencies.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_operation.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_repository.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_entry.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_repository.dart';
import 'package:phakphum_calendar/features/shift_exchange/application/shift_transaction_calendar_sync_mapper.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import 'package:phakphum_calendar/features/shift_exchange/presentation/widgets/shift_transaction_history_panel.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final pastDay = now.subtract(const Duration(days: 2));
  final date = DateTime(pastDay.year, pastDay.month, pastDay.day);
  final shift = ShiftType(
    id: 'morning',
    code: 'M',
    name: 'Morning',
    color: 0,
    startTime: const Duration(hours: 8),
    endTime: const Duration(hours: 16),
    workingHours: 8,
  );
  final bob = Employee(
    id: 'legacy:B',
    employeeCode: 'B',
    firstName: 'Bob',
    lastName: '',
    nickname: '',
    department: const Department(id: 'D', code: 'D', name: 'Department'),
    position: 'Staff',
  );
  final schedule = Schedule(
    id: 'schedule-1',
    name: 'November roster',
    months: [
      ScheduleMonth.empty(date).replaceDay(
        ScheduleDay(
          date: date,
          assignments: [ShiftAssignment(employee: bob, shift: shift)],
        ),
      ),
    ],
  );

  var currentUserRole = 'recipient';

  Map<String, dynamic> transactionJson({
    String status = 'pending_response',
    String syncStatus = 'not_started',
    int version = 1,
    bool recipientConfirmed = false,
    String? fulfilledAt,
    List<Map<String, dynamic>> calendarEvents = const [],
  }) => {
    'id': '11111111-1111-4111-8111-111111111111',
    'mode': 'personal',
    'type': 'give_up',
    'status': status,
    'sync_status': syncStatus,
    'version': version,
    'created_at': '2026-11-18T00:00:00Z',
    'updated_at': '2026-11-18T00:00:00Z',
    'organization_id': null,
    'participants': [
      {
        'employee_id': 'A',
        'role': 'requester',
        'name': 'Alice',
        'confirmed_at': '2026-11-18T00:10:00Z',
        'is_current_user': currentUserRole == 'requester',
      },
      {
        'employee_id': 'B',
        'role': 'recipient',
        'name': 'Bob',
        'confirmed_at': recipientConfirmed ? '2026-11-18T00:11:00Z' : null,
        'is_current_user': currentUserRole == 'recipient',
      },
    ],
    'transfers': [
      {
        'transfer_key': 'transfer-1',
        'shift_id': 'source-shift-identity',
        'from_employee_id': 'A',
        'to_employee_id': 'B',
        'shift_code': 'M',
        'starts_at': date.add(const Duration(hours: 8)).toIso8601String(),
        'ends_at': date.add(const Duration(hours: 16)).toIso8601String(),
        'purpose': 'give_up',
        'fulfilled_at': fulfilledAt,
      },
    ],
    'timeline': [],
    'calendar_events': calendarEvents,
  };

  testWidgets(
    'approved shift transfer stays read-only until confirmation, then syncs and records read-back Event ID',
    (tester) async {
      final gateway = _FakeCalendarGateway();
      final dependencies = AppDependencies(
        scheduleRules: const [],
        syncHistoryRepository: _MemorySyncHistoryRepository(),
        failedSyncRepository: _MemoryFailedSyncRepository(),
      );
      final mapper = const ShiftTransactionCalendarSyncMapper();
      final transferSnapshot = ShiftTransactionSnapshot.fromJson(
        transactionJson(),
      );
      final transferTargets = mapper.mapTargets(
        schedule: schedule,
        transaction: transferSnapshot,
      );

      var current = transactionJson();
      final postPaths = <String>[];
      final apiClient = ShiftTransactionApiClient(
        baseUrl: 'https://calendar.example.test',
        idTokenProvider: () async => 'test-token',
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(jsonEncode({'data': [current]}), 200);
          }
          postPaths.add(request.url.path);
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (request.url.path.endsWith('/confirm')) {
            // The recipient confirms first; the requester then owns Calendar
            // synchronization and server-side provider verification.
            currentUserRole = 'requester';
            current = transactionJson(
              status: 'approved',
              version: 2,
              recipientConfirmed: true,
            );
            return http.Response(jsonEncode({'data': current}), 200);
          }
          if (request.url.path.endsWith('/calendar-sync/start')) {
            expect(body['preview_confirmed'], isTrue);
            current = transactionJson(
              status: 'approved',
              syncStatus: 'pending',
              version: 3,
              recipientConfirmed: true,
            );
            gateway.syncStarted = true;
            return http.Response(jsonEncode({'data': current}), 200);
          }
          if (request.url.path.endsWith('/calendar-sync/complete')) {
            expect(gateway.writeCount, 1);
            expect(body['calendar_events'], [
              {
                'transfer_id': 'transfer-1',
                'provider': 'google',
                'calendar_id': 'primary',
                'event_id': 'provider-event-1',
                'sync_id': transferTargets.single.syncId,
              },
            ]);
            current = transactionJson(
              status: 'approved',
              syncStatus: 'synced',
              version: 4,
              recipientConfirmed: true,
              calendarEvents: [
                {
                  'transfer_key': 'transfer-1',
                  'provider': 'google',
                  'event_id': 'provider-event-1',
                  'sync_id': transferTargets.single.syncId,
                  'verification_status': 'unverified',
                },
              ],
            );
            return http.Response(jsonEncode({'data': current}), 200);
          }
          if (request.url.path.endsWith('/fulfill')) {
            expect(body['transfer_id'], 'transfer-1');
            current = transactionJson(
              status: 'completed',
              syncStatus: 'synced',
              version: 6,
              recipientConfirmed: true,
              fulfilledAt: DateTime.now().toIso8601String(),
              calendarEvents: current['calendar_events'] as List<Map<String, dynamic>>,
            );
            return http.Response(jsonEncode({'data': current}), 200);
          }
          return http.Response('Not found', 404);
        }),
      );
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: ShiftTransactionHistoryPanel(
              apiClient: apiClient,
              onVerifyTransaction: (transaction) async {
                expect(transaction.calendarEvents.single['verification_status'], 'unverified');
                postPaths.add(
                  '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/calendar-sync/verify',
                );
                // The follow-up GET must expose the independently verified
                // mapping to the recipient's view of this transaction.
                // Set the acting identity before serializing the response so
                // the snapshot does not retain the requester's participant flag.
                currentUserRole = 'recipient';
                current = transactionJson(
                  status: 'approved',
                  syncStatus: 'synced',
                  version: 5,
                  recipientConfirmed: true,
                  calendarEvents: [
                    {
                      'transfer_key': 'transfer-1',
                      'provider': 'google',
                      'event_id': 'provider-event-1',
                      'sync_id': transferTargets.single.syncId,
                      'verification_status': 'verified',
                      'verified_at': DateTime.now().toIso8601String(),
                    },
                  ],
                );
                final recipientSnapshot = ShiftTransactionSnapshot.fromJson(current);
                expect(
                  recipientSnapshot.participants.singleWhere(
                    (participant) => participant['role'] == 'recipient',
                  )['is_current_user'],
                  isTrue,
                );
                expect(
                  recipientSnapshot.calendarEvents.single['verification_status'],
                  'verified',
                );
              },
              onSyncTransaction: (transaction) async {
                final workflow = dependencies.createShiftCalendarWorkflowController(gateway);
                await workflow.prepareSchedule(schedule);
                final preparation = workflow.schedulePreparation!;
                expect(gateway.writeCount, 0);
                final confirmed = await showDialog<bool>(
                  context: navigatorKey.currentContext!,
                  builder: (context) => AlertDialog(
                    title: const Text('Review Calendar preview'),
                    content: Text(
                      'Insert ${preparation.diff.toAdd.length} · '
                      'Update ${preparation.diff.toUpdate.length} · '
                      'Delete ${preparation.diff.toDelete.length}',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel preview'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('Confirm and sync'),
                      ),
                    ],
                  ),
                );
                if (confirmed != true) {
                  workflow.dispose();
                  return;
                }

                try {
                  await apiClient.startCalendarSync(
                    transaction.id,
                    previewConfirmed: true,
                  );
                  await workflow.synchronize();
                  final result = workflow.lastResult!;
                  expect(result.hasFailures, isFalse);
                  final verification = dependencies.createShiftCalendarWorkflowController(gateway);
                  try {
                    await verification.prepareSchedule(schedule);
                    final readBack = verification.schedulePreparation!;
                    final eventIds = [
                      for (final target in transferTargets)
                        readBack.existingEventIdsBySyncId[target.syncId]!,
                    ];
                    expect(eventIds, ['provider-event-1']);
                    expect(
                      result.operations.single.providerEventId,
                      eventIds.single,
                    );
                    await apiClient.completeCalendarSyncWithEvents(
                      transaction.id,
                      calendarEvents: [
                        for (var index = 0; index < transferTargets.length; index++)
                          ShiftTransactionCalendarEventMapping(
                            transferId: transferTargets[index].transferId,
                            provider: 'google',
                            calendarId: 'primary',
                            eventId: eventIds[index],
                            syncId: transferTargets[index].syncId,
                          ),
                      ],
                    );
                  } finally {
                    verification.dispose();
                  }
                } finally {
                  workflow.dispose();
                }
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Give up · pending_response'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm'), findsOneWidget);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(postPaths, [
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/confirm',
      ]);

      await tester.tap(find.text('Give up · approved'));
      await tester.pumpAndSettle();
      expect(find.text('Preview & sync Calendar'), findsOneWidget);
      await tester.tap(find.text('Preview & sync Calendar'));
      await tester.pumpAndSettle();

      expect(find.text('Review Calendar preview'), findsOneWidget);
      expect(gateway.writeCount, 0);
      expect(postPaths, [
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/confirm',
      ]);

      await tester.tap(find.text('Cancel preview'));
      await tester.pumpAndSettle();
      expect(gateway.writeCount, 0);
      expect(postPaths, [
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/confirm',
      ]);

      await tester.tap(find.text('Give up · approved'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview & sync Calendar'));
      await tester.pumpAndSettle();
      expect(find.text('Review Calendar preview'), findsOneWidget);
      expect(gateway.writeCount, 0);

      await tester.tap(find.text('Confirm and sync'));
      await tester.pumpAndSettle();

      expect(gateway.syncStarted, isTrue);
      expect(gateway.writeCount, 1);
      expect(postPaths, [
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/confirm',
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/calendar-sync/start',
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/calendar-sync/complete',
      ]);
      expect(current['sync_status'], 'synced');
      await tester.tap(find.text('Give up · approved'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm fulfillment'), findsNothing);
      expect(find.text('Verify Google Calendar events'), findsOneWidget);
      await tester.tap(find.text('Verify Google Calendar events'));
      await tester.pumpAndSettle();
      expect(postPaths.last,
        '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/calendar-sync/verify',
      );
      // The server refresh rebuilds the ExpansionTile in its collapsed
      // state, so reopen it before checking the recipient-only action.
      await tester.tap(find.text('Give up · approved'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm fulfillment'), findsOneWidget);
      await tester.tap(find.text('Confirm fulfillment'));
      await tester.pumpAndSettle();
      expect(postPaths.last, '/api/v1/shift-transactions/11111111-1111-4111-8111-111111111111/fulfill');
      expect(current['status'], 'completed');
      expect(current['transfers'][0]['fulfilled_at'], isNotNull);
      apiClient.close();
    },
  );
}

class _FakeCalendarGateway implements CalendarSyncGateway {
  final List<ManagedCalendarEvent> events = [];
  int writeCount = 0;
  bool syncStarted = false;

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) async {
    expect(syncStarted, isTrue, reason: 'Calendar writes must follow API sync-start after explicit confirmation.');
    writeCount++;
    final event = ManagedCalendarEvent(
      eventId: 'provider-event-1',
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
    );
    events.add(event);
    return event;
  }

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) async {
    expect(syncStarted, isTrue);
    writeCount++;
    final event = ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
    );
    events.removeWhere((item) => item.eventId == eventId);
    events.add(event);
    return event;
  }

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) async {
    expect(syncStarted, isTrue);
    writeCount++;
    events.removeWhere((item) => item.eventId == eventId);
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async => [
    for (final event in events)
      if (!event.start.isBefore(timeMin) && event.start.isBefore(timeMax))
        event,
  ];
}

class _MemorySyncHistoryRepository implements SyncHistoryRepository {
  final Map<String, SyncHistoryEntry> entries = {};

  @override
  Future<SyncHistoryEntry?> findById(String id) async => entries[id];

  @override
  Future<List<SyncHistoryEntry>> list({int limit = 100}) async =>
      entries.values.take(limit).toList(growable: false);

  @override
  Future<void> save(SyncHistoryEntry entry) async {
    entries[entry.id] = entry;
  }
}

class _MemoryFailedSyncRepository implements FailedSyncRepository {
  final Map<String, List<FailedSyncOperation>> operations = {};

  @override
  Future<void> replaceForHistory(
    String historyId,
    List<FailedSyncOperation> next,
  ) async {
    operations[historyId] = List.unmodifiable(next);
  }

  @override
  Future<List<FailedSyncOperation>> listForHistory(String historyId) async =>
      operations[historyId] ?? const [];

  @override
  Future<void> clearHistory(String historyId) async {
    operations.remove(historyId);
  }
}

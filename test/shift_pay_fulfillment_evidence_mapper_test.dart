import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_exchange/application/shift_pay_fulfillment_evidence_mapper.dart';
import 'package:phakphum_calendar/features/shift_exchange/infrastructure/shift_transaction_api_client.dart';

void main() {
  const mapper = ShiftPayFulfillmentEvidenceMapper();

  ShiftTransactionSnapshot snapshot({
    String status = 'completed',
    String syncStatus = 'synced',
    bool includeContext = true,
    bool fulfilled = true,
  }) {
    return ShiftTransactionSnapshot.fromJson({
      'id': 'transaction-1',
      'mode': 'personal',
      'type': 'give_up',
      'status': status,
      'sync_status': syncStatus,
      'version': 4,
      'created_at': '2026-11-28T00:00:00Z',
      'updated_at': '2026-11-29T00:00:00Z',
      'metadata': {'schedule_id': 'schedule-main'},
      'participants': const [],
      'timeline': const [],
      'transfers': [
        {
          'transfer_key': 'transfer-1',
          'to_employee_id': 'employee-b',
          'starts_at': '2026-11-28T01:00:00Z',
          'ends_at': '2026-11-28T09:00:00Z',
          if (includeContext) 'shift_type_id': 'night-duty',
          if (includeContext) 'location': 'ward-3',
          if (fulfilled) 'fulfilled_at': '2026-11-28T09:05:00Z',
        },
      ],
    });
  }

  test('maps only approved synced fulfilled transfers with exact context', () {
    final evidence = mapper.fromTransactions([snapshot()]);

    expect(evidence, hasLength(1));
    expect(evidence.single.scheduleId, 'schedule-main');
    expect(evidence.single.employeeId, 'employee-b');
    expect(evidence.single.recipientEmployeeId, 'employee-b');
    expect(evidence.single.shiftTypeId, 'night-duty');
    expect(evidence.single.location, 'ward-3');
    expect(evidence.single.fulfilledAt, DateTime.parse('2026-11-28T09:05:00Z'));
  });

  test('does not create evidence from Calendar sync without fulfillment', () {
    expect(mapper.fromTransactions([snapshot(fulfilled: false)]), isEmpty);
  });

  test('does not create evidence when transfer context is incomplete', () {
    expect(mapper.fromTransactions([snapshot(includeContext: false)]), isEmpty);
  });

  test('does not create evidence for unapproved or unsynced transactions', () {
    expect(mapper.fromTransactions([snapshot(status: 'pending_approval')]), isEmpty);
    expect(mapper.fromTransactions([snapshot(syncStatus: 'failed')]), isEmpty);
  });
}

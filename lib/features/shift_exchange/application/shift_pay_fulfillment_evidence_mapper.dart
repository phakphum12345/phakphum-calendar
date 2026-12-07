import '../../../domain/services/shift_pay_fulfillment_evidence.dart';
import '../infrastructure/shift_transaction_api_client.dart';

/// Maps server-confirmed transfer fulfillment into Shift Pay evidence.
///
/// This adapter intentionally fails closed: incomplete assignment context,
/// an unapproved transaction, unsynced Calendar state, or a missing
/// fulfillment timestamp produces no evidence.
class ShiftPayFulfillmentEvidenceMapper {
  const ShiftPayFulfillmentEvidenceMapper();

  List<ShiftPayFulfillmentEvidence> fromTransactions(
    Iterable<ShiftTransactionSnapshot> transactions,
  ) {
    final evidence = <ShiftPayFulfillmentEvidence>[];
    for (final transaction in transactions) {
      if (transaction.status != 'approved' &&
          transaction.status != 'completed') {
        continue;
      }
      if (transaction.syncStatus != 'synced') continue;
      final scheduleId = transaction.metadata?['schedule_id']?.toString();
      if (scheduleId == null || scheduleId.trim().isEmpty) continue;

      for (final transfer in transaction.transfers) {
        final shiftTypeId = transfer['shift_type_id']?.toString();
        final employeeId = transfer['to_employee_id']?.toString();
        final location = transfer['location']?.toString();
        final startsAt = DateTime.tryParse(
          transfer['starts_at']?.toString() ?? '',
        );
        final fulfilledAt = DateTime.tryParse(
          transfer['fulfilled_at']?.toString() ?? '',
        );
        if (shiftTypeId == null ||
            shiftTypeId.trim().isEmpty ||
            employeeId == null ||
            employeeId.trim().isEmpty ||
            startsAt == null ||
            fulfilledAt == null) {
          continue;
        }

        evidence.add(
          ShiftPayFulfillmentEvidence(
            scheduleId: scheduleId,
            date: startsAt.toLocal(),
            employeeId: employeeId,
            shiftTypeId: shiftTypeId,
            location: location,
            recipientEmployeeId: employeeId,
            transactionStatus: transaction.status,
            syncStatus: transaction.syncStatus,
            fulfilledAt: fulfilledAt,
          ),
        );
      }
    }
    return List.unmodifiable(evidence);
  }
}

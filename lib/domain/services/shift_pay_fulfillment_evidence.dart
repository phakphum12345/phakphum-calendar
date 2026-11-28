import '../entities/schedule_day.dart';
import '../entities/shift_assignment.dart';

/// A read-only proof that a roster assignment was actually handed over.
///
/// Calendar synchronization alone is deliberately insufficient. Evidence is
/// accepted only when the corresponding transaction is approved/completed,
/// its Calendar sync is recorded as synced, and the receiving employee
/// explicitly confirmed fulfillment after the scheduled shift ended.
class ShiftPayFulfillmentEvidence {
  const ShiftPayFulfillmentEvidence({
    required this.scheduleId,
    required this.date,
    required this.employeeId,
    required this.shiftTypeId,
    required this.location,
    required this.recipientEmployeeId,
    required this.transactionStatus,
    required this.syncStatus,
    required this.fulfilledAt,
  });

  final String scheduleId;
  final DateTime date;
  final String employeeId;
  final String shiftTypeId;
  final String? location;
  final String recipientEmployeeId;
  final String transactionStatus;
  final String syncStatus;
  final DateTime? fulfilledAt;

  bool confirms({
    required String scheduleId,
    required ScheduleDay day,
    required ShiftAssignment assignment,
  }) {
    final fulfilled = fulfilledAt;
    if (fulfilled == null ||
        transactionStatus != 'approved' && transactionStatus != 'completed' ||
        syncStatus != 'synced' ||
        recipientEmployeeId != assignment.employee.id ||
        employeeId != assignment.employee.id ||
        this.scheduleId != scheduleId ||
        shiftTypeId != assignment.shift.id ||
        location != assignment.location ||
        !_sameDate(date, day.date)) {
      return false;
    }

    // The API enforces this too. Keep the client-side guard so stale or
    // malformed evidence cannot make a future shift payable.
    final shiftEnd = DateTime(
      day.date.year,
      day.date.month,
      day.date.day,
    ).add(assignment.shift.endTime);
    final normalizedEnd = assignment.shift.endTime <= assignment.shift.startTime
        ? shiftEnd.add(const Duration(days: 1))
        : shiftEnd;
    return !fulfilled.isBefore(normalizedEnd);
  }

  static bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

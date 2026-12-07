import '../entities/schedule_day.dart';
import '../entities/shift_assignment.dart';

/// Approved employee self-attestation reviewed by a different organization
/// account. This is distinct from transfer fulfillment: Calendar sync is not
/// required, but the backend-approved timestamp and scheduled end are.
class ShiftPayWorkConfirmationEvidence {
  const ShiftPayWorkConfirmationEvidence({
    required this.confirmationId,
    required this.scheduleId,
    required this.scheduleGeneration,
    required this.scheduleFingerprint,
    required this.date,
    required this.employeeId,
    required this.shiftTypeId,
    required this.location,
    required this.status,
    required this.submittedByUserId,
    required this.submittedAt,
    required this.reviewedByUserId,
    required this.reviewedAt,
    required this.scheduledEndAt,
  });

  final String confirmationId;
  final String scheduleId;
  final int scheduleGeneration;
  final String scheduleFingerprint;
  final DateTime date;
  final String employeeId;
  final String shiftTypeId;
  final String? location;
  final String status;
  final String submittedByUserId;
  final DateTime? submittedAt;
  final String? reviewedByUserId;
  final DateTime? reviewedAt;
  final DateTime? scheduledEndAt;

  bool confirms({
    required String scheduleId,
    required int scheduleGeneration,
    required String scheduleFingerprint,
    required ScheduleDay day,
    required ShiftAssignment assignment,
  }) {
    final submitted = submittedAt;
    final reviewed = reviewedAt;
    final scheduledEnd = scheduledEndAt;
    final reviewer = reviewedByUserId;
    final sameEmployee = employeeId == assignment.employee.id ||
        (assignment.employee.employeeCode.isNotEmpty &&
            employeeId == assignment.employee.employeeCode);

    if (confirmationId.trim().isEmpty ||
        status != 'approved' ||
        reviewer == null ||
        reviewer.trim().isEmpty ||
        submittedByUserId.trim().isEmpty ||
        reviewer == submittedByUserId ||
        submitted == null ||
        reviewed == null ||
        scheduledEnd == null ||
        submitted.isBefore(scheduledEnd) ||
        reviewed.isBefore(scheduledEnd) ||
        !sameEmployee ||
        this.scheduleId != scheduleId ||
        this.scheduleGeneration != scheduleGeneration ||
        this.scheduleFingerprint != scheduleFingerprint ||
        shiftTypeId != assignment.shift.id ||
        location != assignment.location ||
        !_sameDate(date, day.date)) {
      return false;
    }

    return true;
  }

  static bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

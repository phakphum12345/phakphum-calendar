import '../../../domain/services/shift_pay_work_confirmation_evidence.dart';

/// Converts persisted organization confirmation responses into statement
/// evidence. Incomplete, rejected, self-reviewed or pre-shift records fail closed.
class ShiftPayWorkConfirmationEvidenceMapper {
  const ShiftPayWorkConfirmationEvidenceMapper();

  List<ShiftPayWorkConfirmationEvidence> fromConfirmations(
    Iterable<Map<String, dynamic>> confirmations,
  ) {
    final evidence = <ShiftPayWorkConfirmationEvidence>[];
    for (final confirmation in confirmations) {
      final confirmationId = confirmation['id']?.toString();
      final scheduleId = confirmation['schedule_id']?.toString();
      final scheduleGeneration = (confirmation['schedule_generation'] as num?)?.toInt();
      final scheduleFingerprint = confirmation['schedule_fingerprint']?.toString();
      final employeeId = confirmation['employee_id']?.toString();
      final shiftTypeId = confirmation['shift_type_id']?.toString();
      final date = DateTime.tryParse(confirmation['date']?.toString() ?? '');
      final submittedAt = DateTime.tryParse(
        confirmation['submitted_at']?.toString() ?? '',
      );
      final reviewedAt = DateTime.tryParse(
        confirmation['reviewed_at']?.toString() ?? '',
      );
      final scheduledEndAt = DateTime.tryParse(
        confirmation['scheduled_end_at']?.toString() ?? '',
      );
      final reviewerId = confirmation['reviewed_by_user_id']?.toString();
      final submitterId = confirmation['submitted_by_user_id']?.toString();
      if (confirmationId == null ||
          confirmationId.trim().isEmpty ||
          scheduleId == null ||
          scheduleId.trim().isEmpty ||
          scheduleGeneration == null ||
          scheduleGeneration < 1 ||
          scheduleFingerprint == null ||
          !RegExp(r'^[a-f0-9]{64}
          employeeId == null ||
          employeeId.trim().isEmpty ||
          shiftTypeId == null ||
          shiftTypeId.trim().isEmpty ||
          date == null ||
          submittedAt == null ||
          reviewedAt == null ||
          scheduledEndAt == null ||
          reviewerId == null ||
          submitterId == null) {
        continue;
      }

      evidence.add(
        ShiftPayWorkConfirmationEvidence(
          confirmationId: confirmationId,
          scheduleId: scheduleId,
          scheduleGeneration: scheduleGeneration,
          scheduleFingerprint: scheduleFingerprint,
          date: date,
          employeeId: employeeId,
          shiftTypeId: shiftTypeId,
          location: confirmation['location']?.toString(),
          status: confirmation['status']?.toString() ?? '',
          submittedByUserId: submitterId,
          submittedAt: submittedAt,
          reviewedByUserId: reviewerId,
          reviewedAt: reviewedAt,
          scheduledEndAt: scheduledEndAt,
        ),
      );
    }
    return List.unmodifiable(evidence);
  }
}
).hasMatch(scheduleFingerprint) ||
          employeeId == null ||
          employeeId.trim().isEmpty ||
          shiftTypeId == null ||
          shiftTypeId.trim().isEmpty ||
          date == null ||
          submittedAt == null ||
          reviewedAt == null ||
          scheduledEndAt == null ||
          reviewerId == null ||
          submitterId == null) {
        continue;
      }

      evidence.add(
        ShiftPayWorkConfirmationEvidence(
          confirmationId: confirmationId,
          scheduleId: scheduleId,
          scheduleGeneration: scheduleGeneration,
          scheduleFingerprint: scheduleFingerprint,
          date: date,
          employeeId: employeeId,
          shiftTypeId: shiftTypeId,
          location: confirmation['location']?.toString(),
          status: confirmation['status']?.toString() ?? '',
          submittedByUserId: submitterId,
          submittedAt: submittedAt,
          reviewedByUserId: reviewerId,
          reviewedAt: reviewedAt,
          scheduledEndAt: scheduledEndAt,
        ),
      );
    }
    return List.unmodifiable(evidence);
  }
}

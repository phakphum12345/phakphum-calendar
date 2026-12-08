import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';

void main() {
  test('records reviewer-confirmed date, employee and shift evidence', () {
    final reviewedAt = DateTime.utc(2026, 12, 8);
    final mapping = GridRosterOcrCellMapping(
      sourceAssignmentId: 'source-assignment-1',
      sourceFingerprint: 'sha256:source',
      coordinateSpace: 'cropped_image_normalized_top_left',
      dateObservationId: 'obs-date',
      employeeObservationId: 'obs-employee',
      shiftObservationId: 'obs-shift',
      reviewerId: 'reviewer-1',
      reviewedAtUtc: reviewedAt,
    );

    expect(mapping.sourceAssignmentId, 'source-assignment-1');
    expect(mapping.dateObservationId, 'obs-date');
    expect(mapping.employeeObservationId, 'obs-employee');
    expect(mapping.shiftObservationId, 'obs-shift');
    expect(mapping.reviewedAtUtc.isUtc, isTrue);
  });

  test('rejects empty evidence references rather than guessing', () {
    expect(
      () => GridRosterOcrCellMapping(
        sourceAssignmentId: 'source-assignment-1',
        sourceFingerprint: 'sha256:source',
        coordinateSpace: 'cropped_image_normalized_top_left',
        dateObservationId: '',
        employeeObservationId: 'obs-employee',
        shiftObservationId: 'obs-shift',
        reviewerId: 'reviewer-1',
        reviewedAtUtc: DateTime.utc(2026, 12, 8),
      ),
      throwsArgumentError,
    );
  });
}

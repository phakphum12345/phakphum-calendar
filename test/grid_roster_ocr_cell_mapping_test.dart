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


  test('supports multiple observations per semantic role without duplicates', () {
    final mapping = GridRosterOcrCellMapping(
      sourceAssignmentId: 'source-assignment-2',
      sourceFingerprint: 'sha256:source',
      coordinateSpace: 'cropped_image_normalized_top_left',
      dateObservationIds: const ['obs-month', 'obs-day'],
      employeeObservationIds: const ['obs-first-name', 'obs-last-name'],
      shiftObservationIds: const ['obs-shift-prefix', 'obs-shift-period'],
      reviewerId: 'reviewer-2',
      reviewedAtUtc: DateTime.utc(2026, 12, 8),
    );

    expect(mapping.dateObservationIds, ['obs-month', 'obs-day']);
    expect(mapping.employeeObservationIds, ['obs-first-name', 'obs-last-name']);
    expect(mapping.shiftObservationIds, ['obs-shift-prefix', 'obs-shift-period']);
    expect(mapping.dateObservationId, 'obs-month');
    expect(() => mapping.dateObservationIds.add('mutate'), throwsUnsupportedError);
  });

  test('rejects duplicate or empty observation ids in a semantic role', () {
    expect(
      () => GridRosterOcrCellMapping(
        sourceAssignmentId: 'source-assignment-3',
        sourceFingerprint: 'sha256:source',
        coordinateSpace: 'cropped_image_normalized_top_left',
        dateObservationIds: const ['obs-date', 'obs-date'],
        employeeObservationIds: const ['obs-employee'],
        shiftObservationIds: const ['obs-shift'],
        reviewerId: 'reviewer-3',
        reviewedAtUtc: DateTime.utc(2026, 12, 8),
      ),
      throwsArgumentError,
    );
    expect(
      () => GridRosterOcrCellMapping(
        sourceAssignmentId: 'source-assignment-4',
        sourceFingerprint: 'sha256:source',
        coordinateSpace: 'cropped_image_normalized_top_left',
        dateObservationIds: const [''],
        employeeObservationIds: const ['obs-employee'],
        shiftObservationIds: const ['obs-shift'],
        reviewerId: 'reviewer-4',
        reviewedAtUtc: DateTime.utc(2026, 12, 8),
      ),
      throwsArgumentError,
    );
  });

  test('rejects reusing one OCR observation across semantic roles', () {
    expect(
      () => GridRosterOcrCellMapping(
        sourceAssignmentId: 'source-assignment-5',
        sourceFingerprint: 'sha256:source',
        coordinateSpace: 'cropped_image_normalized_top_left',
        dateObservationId: 'obs-shared',
        employeeObservationId: 'obs-shared',
        shiftObservationId: 'obs-shift',
        reviewerId: 'reviewer-5',
        reviewedAtUtc: DateTime.utc(2026, 12, 8),
      ),
      throwsArgumentError,
    );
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

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_import_provenance_json_codec.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

class _MemoryStore implements ScheduleKeyValueStore, ScheduleKeyEnumerator {
  final values = <String, String>{};

  @override
  Future<Set<String>> getKeys() async => values.keys.toSet();

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

const _coordinateSpace = 'cropped_image_normalized_top_left';
final _reviewedAt = DateTime.utc(2026, 12, 8, 10, 30);

List<RosterSourceObservation> _observations() => [
  RosterSourceObservation(
    id: 'date-month',
    text: 'ธันวาคม',
    bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.2, bottom: 0.15),
    coordinateSpace: _coordinateSpace,
  ),
  RosterSourceObservation(
    id: 'date-day',
    text: '09',
    bounds: RosterSourceBounds(left: 0.2, top: 0.1, right: 0.24, bottom: 0.15),
    coordinateSpace: _coordinateSpace,
  ),
  RosterSourceObservation(
    id: 'employee-prefix',
    text: 'นพ.',
    bounds: RosterSourceBounds(left: 0.1, top: 0.2, right: 0.15, bottom: 0.25),
    coordinateSpace: _coordinateSpace,
  ),
  RosterSourceObservation(
    id: 'employee-name',
    text: 'สมชาย',
    bounds: RosterSourceBounds(left: 0.15, top: 0.2, right: 0.25, bottom: 0.25),
    coordinateSpace: _coordinateSpace,
  ),
  RosterSourceObservation(
    id: 'shift-code',
    text: 'AP',
    bounds: RosterSourceBounds(left: 0.3, top: 0.2, right: 0.35, bottom: 0.25),
    coordinateSpace: _coordinateSpace,
  ),
  RosterSourceObservation(
    id: 'shift-period',
    text: 'บ่าย',
    bounds: RosterSourceBounds(left: 0.35, top: 0.2, right: 0.42, bottom: 0.25),
    coordinateSpace: _coordinateSpace,
  ),
  RosterSourceObservation(
    id: 'blank-spacer',
    text: '[redacted]',
    bounds: RosterSourceBounds(left: 0.45, top: 0.1, right: 0.48, bottom: 0.3),
    coordinateSpace: _coordinateSpace,
    textRedacted: true,
  ),
];

GridRosterOcrLayoutReview _layoutReview() => GridRosterOcrLayoutReview(
  sourceFingerprint: 'sha256:ocr-source',
  coordinateSpace: _coordinateSpace,
  orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
  dateHeaderIndex: 0,
  employeeHeaderIndex: 0,
  reviewerId: 'layout-reviewer',
  reviewedAtUtc: _reviewedAt,
  sourceObservationIds: const [
    'date-month',
    'date-day',
    'employee-prefix',
    'employee-name',
    'shift-code',
    'shift-period',
    'blank-spacer',
  ],
);

GridRosterOcrCellMapping _cellMapping() => GridRosterOcrCellMapping(
  sourceAssignmentId: 'section-a:B12',
  sourceFingerprint: 'sha256:ocr-source',
  coordinateSpace: _coordinateSpace,
  dateObservationIds: const ['date-month', 'date-day'],
  employeeObservationIds: const ['employee-prefix', 'employee-name'],
  shiftObservationIds: const ['shift-code', 'shift-period'],
  reviewerId: 'assignment-reviewer',
  reviewedAtUtc: _reviewedAt,
);

GridRosterImportProvenance _provenance({
  required GridRosterImportLifecycle lifecycle,
  bool sectionScoped = false,
}) {
  return GridRosterImportProvenance(
    importRunId: 'ocr-multi-observation-run',
    sourceFingerprint: 'sha256:ocr-source',
    parserVersion: 'grid-parser/1',
    createdAtUtc: DateTime.utc(2026, 12, 8, 10),
    targetScheduleId: 'schedule-ocr',
    targetScheduleRevision: 'revision-1',
    lifecycle: lifecycle,
    acceptedScheduleFingerprint: lifecycle == GridRosterImportLifecycle.committed
        ? 'sha256:accepted-schedule'
        : null,
    ocrLayoutReview: sectionScoped ? null : _layoutReview(),
    sectionOcrLayoutReviews: sectionScoped
        ? [
            GridRosterSectionOcrLayoutReview(
              sectionId: 'section-a',
              layoutReview: _layoutReview(),
            ),
          ]
        : const [],
    sourceObservations: _observations(),
    sections: [
      GridRosterProvenanceSection(
        sectionId: 'section-a',
        title: 'Clinic',
        readinessCode: 'ready',
        reasonCodes: const [],
        ocrObservationIds: const [
          'date-month',
          'date-day',
          'employee-prefix',
          'employee-name',
          'shift-code',
          'shift-period',
        ],
      ),
    ],
    assignments: [
      GridRosterAssignmentProvenance(
        sourceAssignmentId: 'section-a:B12',
        sectionId: 'section-a',
        sourceCellReference: 'image:page-1:block-12',
        sourceLocationKind: RosterSourceLocationKind.imageBoundingBox,
        sourceBounds: RosterSourceBounds(
          left: 0.1,
          top: 0.2,
          right: 0.42,
          bottom: 0.25,
        ),
        assignmentDate: DateTime.utc(2026, 12, 9),
        canonicalEmployeeId: 'employee-1',
        shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
        reviewDecision: GridRosterReviewDecision.include,
        reviewerId: 'assignment-reviewer',
        reviewedAtUtc: _reviewedAt,
        ocrCellMapping: _cellMapping(),
      ),
    ],
    diagnostics: const [],
  );
}

void main() {
  test('JSON codec round-trips multiple OCR observations for each cell role', () {
    const codec = GridRosterImportProvenanceJsonCodec();
    final original = _provenance(lifecycle: GridRosterImportLifecycle.prepared);
    final decoded = codec.decode(codec.encode(original));
    final mapping = decoded.assignments.single.ocrCellMapping!;

    expect(mapping.dateObservationIds, ['date-month', 'date-day']);
    expect(mapping.employeeObservationIds, ['employee-prefix', 'employee-name']);
    expect(mapping.shiftObservationIds, ['shift-code', 'shift-period']);
    expect(mapping.reviewerId, 'assignment-reviewer');
    expect(mapping.reviewedAtUtc, _reviewedAt);
    expect(decoded.sections.single.ocrObservationIds, [
      'date-month',
      'date-day',
      'employee-prefix',
      'employee-name',
      'shift-code',
      'shift-period',
    ]);
  });

  test('section-scoped OCR layout survives codec and journal recovery', () async {
    const codec = GridRosterImportProvenanceJsonCodec();
    final prepared = _provenance(
      lifecycle: GridRosterImportLifecycle.prepared,
      sectionScoped: true,
    );
    final decoded = codec.decode(codec.encode(prepared));
    expect(decoded.ocrLayoutReview, isNull);
    expect(decoded.sectionOcrLayoutReviews, hasLength(1));
    expect(decoded.sectionOcrLayoutReviews.single.sectionId, 'section-a');
    expect(
      decoded.sectionOcrLayoutReviews.single.layoutReview.sourceObservationIds,
      _layoutReview().sourceObservationIds,
    );

    final store = _MemoryStore();
    final journal = GridRosterBundleJournal(store: store);
    final committed = _provenance(
      lifecycle: GridRosterImportLifecycle.committed,
      sectionScoped: true,
    );
    await journal.commit(
      schedule: Schedule(id: 'schedule-ocr', name: 'OCR roster'),
      preparedProvenance: prepared,
      committedProvenance: committed,
      currentTargetRevision: 'revision-1',
    );
    final recovered = await journal.recover('schedule-ocr');
    expect(recovered!.provenance.sectionOcrLayoutReviews, hasLength(1));
    expect(recovered.provenance.sectionOcrLayoutReviews.single.sectionId, 'section-a');
  });

  test('mapping reviewer and timestamp must match assignment attestation', () {
    expect(
      () => GridRosterImportProvenance(
        importRunId: 'tampered-run',
        sourceFingerprint: 'sha256:ocr-source',
        parserVersion: 'grid-parser/1',
        createdAtUtc: DateTime.utc(2026, 12, 8, 10),
        targetScheduleId: 'schedule-ocr',
        targetScheduleRevision: 'revision-1',
        lifecycle: GridRosterImportLifecycle.prepared,
        ocrLayoutReview: _layoutReview(),
        sourceObservations: _observations(),
        sections: [
          GridRosterProvenanceSection(
            sectionId: 'section-a',
            title: 'Clinic',
            readinessCode: 'ready',
            reasonCodes: const [],
          ),
        ],
        assignments: [
          GridRosterAssignmentProvenance(
            sourceAssignmentId: 'section-a:B12',
            sectionId: 'section-a',
            reviewDecision: GridRosterReviewDecision.include,
            shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
            canonicalEmployeeId: 'employee-1',
            reviewerId: 'different-reviewer',
            reviewedAtUtc: _reviewedAt,
            ocrCellMapping: _cellMapping(),
          ),
        ],
        diagnostics: const [],
      ),
      throwsArgumentError,
    );
  });

  test('journal commit and recovery preserve multi-observation OCR mapping', () async {
    final store = _MemoryStore();
    final journal = GridRosterBundleJournal(store: store);
    final prepared = _provenance(
      lifecycle: GridRosterImportLifecycle.prepared,
    );
    final committed = _provenance(
      lifecycle: GridRosterImportLifecycle.committed,
    );

    await journal.commit(
      schedule: Schedule(id: 'schedule-ocr', name: 'OCR roster'),
      preparedProvenance: prepared,
      committedProvenance: committed,
      currentTargetRevision: 'revision-1',
    );

    final recovered = await journal.recover('schedule-ocr');
    final mapping = recovered!.provenance.assignments.single.ocrCellMapping!;

    expect(mapping.dateObservationIds, ['date-month', 'date-day']);
    expect(mapping.employeeObservationIds, ['employee-prefix', 'employee-name']);
    expect(mapping.shiftObservationIds, ['shift-code', 'shift-period']);
    expect(recovered.provenance.ocrLayoutReview?.sourceObservationIds, [
      'date-month',
      'date-day',
      'employee-prefix',
      'employee-name',
      'shift-code',
      'shift-period',
      'blank-spacer',
    ]);
    expect(recovered.provenance.sourceObservations.map((item) => item.id),
        contains('blank-spacer'));
    expect(recovered.provenance.sections.single.ocrObservationIds,
        isNot(contains('blank-spacer')));
  });
}

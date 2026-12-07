import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_layout_candidate.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('builds review-only row and alignment bands from OCR geometry', () {
    final result = RosterOcrResult(
      text: 'Employee 01/12/2569 D\nSomchai 02/12/2569 N',
      observations: [
        RosterOcrObservation(
          text: 'Employee',
          bounds: RosterSourceBounds(left: 0.05, top: 0.10, right: 0.20, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.40, top: 0.10, right: 0.52, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: 'D',
          bounds: RosterSourceBounds(left: 0.75, top: 0.10, right: 0.78, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.052, top: 0.30, right: 0.19, bottom: 0.36),
        ),
        RosterOcrObservation(
          text: '02/12/2569',
          bounds: RosterSourceBounds(left: 0.402, top: 0.30, right: 0.522, bottom: 0.36),
        ),
        RosterOcrObservation(
          text: 'N',
          bounds: RosterSourceBounds(left: 0.748, top: 0.30, right: 0.78, bottom: 0.36),
        ),
      ],
    );

    final candidate = RosterOcrLayoutCandidate.build(
      visualLines: result.visualLines,
    );

    expect(candidate.evidenceKind, 'heuristic_ocr_alignment_candidate');
    expect(candidate.rows, hasLength(2));
    expect(candidate.columns, hasLength(3));
    expect(candidate.slots, hasLength(6));
    expect(
      candidate.slots.map((slot) => slot.displayText),
      ['Employee', '01/12/2569', 'D', 'Somchai', '02/12/2569', 'N'],
    );
    expect(candidate.hasTwoDimensionalEvidence, isTrue);
    expect(candidate.columns.map((band) => band.observations.length), [2, 2, 2]);
    expect(candidate.columns.first.observations.first.text, 'Employee');
    expect(candidate.columns.first.observations.last.text, 'Somchai');
    expect(candidate.warnings.join(' '), contains('ไม่ใช่ขอบเขตเซลล์จริง'));
    // The candidate keeps the original observations; it does not synthesize
    // rectangles or replace the provider evidence with inferred cells.
    expect(
      candidate.columns.expand((band) => band.observations).toSet(),
      result.observations.toSet(),
    );
  });

  test('keeps text-only and single-line OCR as insufficient geometry', () {
    final empty = RosterOcrLayoutCandidate.build(visualLines: const []);
    expect(empty.hasTwoDimensionalEvidence, isFalse);
    expect(empty.columns, isEmpty);
    expect(empty.slots, isEmpty);

    final oneLine = RosterOcrResult(
      text: 'Employee 01/12/2569',
      observations: [
        RosterOcrObservation(
          text: 'Employee',
          bounds: RosterSourceBounds(left: 0.05, top: 0.1, right: 0.2, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.4, top: 0.1, right: 0.55, bottom: 0.16),
        ),
      ],
    );
    final candidate = RosterOcrLayoutCandidate.build(
      visualLines: oneLine.visualLines,
    );
    expect(candidate.rows, hasLength(1));
    expect(candidate.slots, hasLength(2));
    expect(candidate.hasTwoDimensionalEvidence, isFalse);
    expect(candidate.warnings.join(' '), contains('น้อยกว่า 2 แถว'));
  });

  test('retains stable source observation IDs in layout candidates', () {
    final source = [
      RosterSourceObservation(
        id: 'provider-word-17',
        text: 'Employee',
        bounds: RosterSourceBounds(
          left: 0.05,
          top: 0.10,
          right: 0.20,
          bottom: 0.16,
        ),
      ),
      RosterSourceObservation(
        id: 'provider-word-18',
        text: 'Somchai',
        bounds: RosterSourceBounds(
          left: 0.052,
          top: 0.30,
          right: 0.19,
          bottom: 0.36,
        ),
      ),
    ];

    final candidate =
        RosterOcrLayoutCandidate.buildFromSourceObservations(source);
    final retainedIds = candidate.columns
        .expand((band) => band.observations)
        .map((observation) => observation.id)
        .toSet();

    expect(retainedIds, {'provider-word-17', 'provider-word-18'});
  });

  test('refuses to combine observations from different coordinate spaces', () {
    final observations = [
      RosterSourceObservation(
        id: 'cropped-1',
        text: 'Employee',
        bounds: RosterSourceBounds(
          left: 0.05,
          top: 0.10,
          right: 0.20,
          bottom: 0.16,
        ),
      ),
      RosterSourceObservation(
        id: 'original-1',
        text: '01/12/2569',
        bounds: RosterSourceBounds(
          left: 0.40,
          top: 0.10,
          right: 0.55,
          bottom: 0.16,
        ),
        coordinateSpace: 'original_image_normalized_top_left',
      ),
    ];

    expect(
      () => RosterOcrLayoutCandidate.buildFromSourceObservations(observations),
      throwsArgumentError,
    );
  });
}

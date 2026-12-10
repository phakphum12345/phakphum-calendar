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

  test('retains vertical roster geometry without assuming a date axis', () {
    final result = RosterOcrResult(
      text: 'Date Employee\\n01/12 Somchai\\n02/12 Anan',
      observations: [
        RosterOcrObservation(
          text: 'Date',
          bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.22, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: 'Employee',
          bounds: RosterSourceBounds(left: 0.62, top: 0.10, right: 0.82, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.10, top: 0.30, right: 0.22, bottom: 0.36),
        ),
        RosterOcrObservation(
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.62, top: 0.30, right: 0.82, bottom: 0.36),
        ),
        RosterOcrObservation(
          text: '02/12/2569',
          bounds: RosterSourceBounds(left: 0.10, top: 0.50, right: 0.22, bottom: 0.56),
        ),
        RosterOcrObservation(
          text: 'Anan',
          bounds: RosterSourceBounds(left: 0.62, top: 0.50, right: 0.82, bottom: 0.56),
        ),
      ],
    );

    final candidate = RosterOcrLayoutCandidate.build(
      visualLines: result.visualLines,
    );

    expect(candidate.rows, hasLength(3));
    expect(candidate.columns, hasLength(2));
    expect(candidate.slots, hasLength(6));
    expect(candidate.hasTwoDimensionalEvidence, isTrue);
    expect(candidate.evidenceKind, 'heuristic_ocr_alignment_candidate');
    expect(candidate.warnings.join(' '), contains('ยังไม่ระบุว่าแนวใดเป็นชื่อบุคลากร'));
  });

  test('keeps mixed and merged-header observations as untrusted layout hypotheses', () {
    final result = RosterOcrResult(
      text: 'November GEN\\n01 02 D\\nSomchai N',
      observations: [
        RosterOcrObservation(
          text: 'November 2569',
          bounds: RosterSourceBounds(left: 0.08, top: 0.08, right: 0.50, bottom: 0.15),
        ),
        RosterOcrObservation(
          text: 'GEN',
          bounds: RosterSourceBounds(left: 0.62, top: 0.08, right: 0.82, bottom: 0.15),
        ),
        RosterOcrObservation(
          text: '01',
          bounds: RosterSourceBounds(left: 0.08, top: 0.28, right: 0.18, bottom: 0.34),
        ),
        RosterOcrObservation(
          text: '02',
          bounds: RosterSourceBounds(left: 0.34, top: 0.28, right: 0.44, bottom: 0.34),
        ),
        RosterOcrObservation(
          text: 'D',
          bounds: RosterSourceBounds(left: 0.70, top: 0.28, right: 0.74, bottom: 0.34),
        ),
        RosterOcrObservation(
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.08, top: 0.48, right: 0.28, bottom: 0.54),
        ),
        RosterOcrObservation(
          text: 'N',
          bounds: RosterSourceBounds(left: 0.70, top: 0.48, right: 0.74, bottom: 0.54),
        ),
      ],
    );

    final candidate = RosterOcrLayoutCandidate.build(
      visualLines: result.visualLines,
    );

    expect(candidate.hasTwoDimensionalEvidence, isTrue);
    expect(candidate.slots.length, lessThan(3 * candidate.columns.length));
    expect(candidate.warnings.join(' '), contains('ไม่ใช่ขอบเขตเซลล์จริง'));
    // Merged headers and missing intersections are not expanded into cells.
    expect(candidate.slots.every((slot) => slot.observations.isNotEmpty), isTrue);
  });

  test('does not synthesize observations for blank spacer columns', () {
    final result = RosterOcrResult(
      text: 'Employee Date\\nSomchai D',
      observations: [
        RosterOcrObservation(
          text: 'Employee',
          bounds: RosterSourceBounds(left: 0.08, top: 0.10, right: 0.28, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.82, top: 0.10, right: 0.94, bottom: 0.16),
        ),
        RosterOcrObservation(
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.08, top: 0.30, right: 0.28, bottom: 0.36),
        ),
        RosterOcrObservation(
          text: 'D',
          bounds: RosterSourceBounds(left: 0.82, top: 0.30, right: 0.86, bottom: 0.36),
        ),
      ],
    );

    final candidate = RosterOcrLayoutCandidate.build(
      visualLines: result.visualLines,
    );

    expect(candidate.columns, hasLength(2));
    expect(candidate.slots, hasLength(4));
    expect(candidate.slots.every((slot) => slot.observations.isNotEmpty), isTrue);
    expect(candidate.columns.map((band) => band.left), [0.08, 0.82]);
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

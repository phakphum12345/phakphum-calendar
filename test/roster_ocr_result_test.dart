import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('keeps OCR text and provider geometry as separate evidence', () {
    final result = RosterOcrResult(
      text: 'สมชาย | 01/12/2569 | ช',
      observations: [
        RosterOcrObservation(
          text: 'สมชาย',
          bounds: RosterSourceBounds(
            left: 0.04,
            top: 0.2,
            right: 0.22,
            bottom: 0.28,
          ),
          confidence: 97.5,
        ),
      ],
    );

    expect(result.text, 'สมชาย | 01/12/2569 | ช');
    expect(result.hasGeometricEvidence, isTrue);
    expect(result.observations.single.text, 'สมชาย');
    expect(result.observations.single.bounds.left, 0.04);
    expect(result.observations.single.bounds.top, 0.2);
    expect(result.observations.single.confidence, 97.5);
  });

  test('allows text-only OCR without fabricating geometric evidence', () {
    final result = RosterOcrResult(text: 'Employee | 01/12/2569', observations: []);

    expect(result.hasGeometricEvidence, isFalse);
    expect(result.observations, isEmpty);
  });

  test('rejects empty observation text and invalid confidence', () {
    expect(
      () => RosterOcrObservation(
        text: ' ',
        bounds: RosterSourceBounds(
          left: 0.1,
          top: 0.1,
          right: 0.2,
          bottom: 0.2,
        ),
      ),
      throwsArgumentError,
    );
    expect(
      () => RosterOcrObservation(
        text: 'word',
        bounds: RosterSourceBounds(
          left: 0.1,
          top: 0.1,
          right: 0.2,
          bottom: 0.2,
        ),
        confidence: 101,
      ),
      throwsArgumentError,
    );
  });
}

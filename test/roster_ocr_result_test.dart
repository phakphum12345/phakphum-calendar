import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('decodes normalized OCR observations without treating them as cells', () {
    final result = RosterOcrResult.fromJson('''
      {"text":"Somchai | 01/12/2569","observations":[{
        "text":"Somchai",
        "bounds":{"left":0.1,"top":0.2,"right":0.4,"bottom":0.3},
        "confidence":94.0
      }]}
    ''');

    expect(result.text, 'Somchai | 01/12/2569');
    expect(result.observations.single.bounds.right, 0.4);
    expect(result.observations.single.confidence, 94);
    expect(result.hasGeometricEvidence, isTrue);
  });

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
    expect(result.observations.single.text, 'สมชาย');
    expect(result.observations.single.bounds.left, 0.04);
    expect(result.observations.single.bounds.top, 0.2);
    expect(result.observations.single.confidence, 97.5);
  });

  test('supports text-only output without fabricating geometric evidence', () {
    final result = RosterOcrResult(
      text: 'Employee | 01/12/2569',
      observations: [],
    );

    expect(result.hasGeometricEvidence, isFalse);
    expect(result.observations, isEmpty);
  });

  test('rejects malformed payloads, empty observations, and invalid confidence', () {
    expect(
      () => RosterOcrResult.fromJson('{"text":"x","observations":[{}]}'),
      throwsFormatException,
    );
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
    expect(
      () => RosterSourceBounds(
        left: 0.8,
        top: 0.1,
        right: 0.2,
        bottom: 0.9,
      ),
      throwsArgumentError,
    );
  });
}

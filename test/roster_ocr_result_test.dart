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
    expect(result.sourceObservations.single.id, 'ocr-observation-0001');
    expect(result.sourceObservations.single.coordinateSpace, 'cropped_image_normalized_top_left');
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

  test('groups OCR word boxes into visual lines without creating roster cells', () {
    final result = RosterOcrResult(
      text: 'Somchai 01/12/2569 D\nSuda 02/12/2569 N',
      observations: [
        RosterOcrObservation(
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.05, top: 0.10, right: 0.25, bottom: 0.16),
          confidence: 98,
        ),
        RosterOcrObservation(
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.40, top: 0.105, right: 0.58, bottom: 0.155),
          confidence: 96,
        ),
        RosterOcrObservation(
          text: 'D',
          bounds: RosterSourceBounds(left: 0.75, top: 0.11, right: 0.79, bottom: 0.16),
          confidence: 95,
        ),
        RosterOcrObservation(
          text: 'Suda',
          bounds: RosterSourceBounds(left: 0.05, top: 0.30, right: 0.18, bottom: 0.36),
          confidence: 97,
        ),
        RosterOcrObservation(
          text: '02/12/2569',
          bounds: RosterSourceBounds(left: 0.40, top: 0.305, right: 0.58, bottom: 0.355),
          confidence: 94,
        ),
      ],
    );

    final lines = result.visualLines;
    expect(lines, hasLength(2));
    expect(lines.first.text, 'Somchai 01/12/2569 D');
    expect(lines.last.text, 'Suda 02/12/2569');
    expect(lines.first.bounds.left, 0.05);
    expect(lines.first.bounds.right, 0.79);
    expect(lines.first.evidenceKind, 'heuristic_visual_text_line');
    expect(lines.first.observations, hasLength(3));
    // Original provider observations remain unchanged and independently addressable.
    expect(result.sourceObservations, hasLength(5));
  });

  test('does not merge vertically separated OCR rows', () {
    final result = RosterOcrResult(
      text: 'A\nB',
      observations: [
        RosterOcrObservation(
          text: 'A',
          bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.2, bottom: 0.15),
        ),
        RosterOcrObservation(
          text: 'B',
          bounds: RosterSourceBounds(left: 0.1, top: 0.3, right: 0.2, bottom: 0.35),
        ),
      ],
    );

    expect(result.visualLines, hasLength(2));
  });

  test('supports text-only output without fabricating geometric evidence', () {
    final result = RosterOcrResult(
      text: 'Employee | 01/12/2569',
      observations: [],
    );

    expect(result.hasGeometricEvidence, isFalse);
    expect(result.observations, isEmpty);
  });

  test(
    'retains image lineage without inventing an unavailable crop transform',
    () {
      final provenance = RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'sha256:original',
        croppedFingerprint: 'sha256:cropped',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      );
      expect(provenance.originalFingerprint, 'sha256:original');
      expect(provenance.croppedFingerprint, 'sha256:cropped');
      expect(provenance.originalWidth, 1600);
      expect(provenance.croppedHeight, 600);
      expect(provenance.hasOriginalImageTransform, isFalse);
      expect(provenance.toMap()['cropTransformStatus'], 'unknown');
      expect(
        provenance.toMap()['ocrGeometryCoordinateSpace'],
        'cropped_image_normalized',
      );
      expect(provenance.toMap()['cropRectInOriginalImage'], isNull);
    },
  );

  test('rejects invalid image dimensions and crop rectangles outside the source', () {
    expect(
      () => RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'original',
        croppedFingerprint: 'cropped',
        originalWidth: 0,
        originalHeight: 100,
        croppedWidth: 10,
        croppedHeight: 10,
        cropRectInOriginalImage: null,
      ),
      throwsArgumentError,
    );
    expect(
      () => RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'original',
        croppedFingerprint: 'cropped',
        originalWidth: 100,
        originalHeight: 100,
        croppedWidth: 10,
        croppedHeight: 10,
        cropRectInOriginalImage: RosterImagePixelRect(
          left: 0,
          top: 0,
          right: 101,
          bottom: 50,
        ),
      ),
      throwsArgumentError,
    );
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

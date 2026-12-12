import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('distinguishes original grid cells from OCR text sequence positions', () {
    final original = RosterSourceLocation.originalGridCell(
      reference: 'B12',
      rowIndex: 11,
      columnIndex: 1,
    );
    final recognized = RosterSourceLocation.ocrTextSequence(
      reference: 'OCR-TEXT:R2C2',
      rowIndex: 1,
      columnIndex: 1,
    );

    expect(original.kind, RosterSourceLocationKind.originalGridCell);
    expect(recognized.kind, RosterSourceLocationKind.ocrTextSequence);
    expect(recognized.bounds, isNull);
  });

  test('accepts normalized image bounds only when they form a valid rectangle', () {
    final location = RosterSourceLocation.imageBoundingBox(
      reference: 'image:page-1:block-4',
      bounds: RosterSourceBounds(
        left: 0.1,
        top: 0.2,
        right: 0.4,
        bottom: 0.5,
      ),
    );

    expect(location.kind, RosterSourceLocationKind.imageBoundingBox);
    expect(location.bounds?.left, 0.1);
    expect(
      () => RosterSourceBounds(left: 0.5, top: 0, right: 0.5, bottom: 1),
      throwsArgumentError,
    );
  });

  test('maps cropped OCR bounds through a measured crop rectangle', () {
    final provenance = RosterImageProvenance(
      sourceFileName: 'roster.png',
      originalFingerprint: 'sha256:original',
      croppedFingerprint: 'sha256:crop',
      originalWidth: 1000,
      originalHeight: 800,
      croppedWidth: 800,
      croppedHeight: 600,
      cropRectInOriginalImage: const RosterImagePixelRect(
        left: 100,
        top: 50,
        right: 900,
        bottom: 650,
      ),
    );

    final mapped = provenance.mapCroppedBoundsToOriginalImage(
      RosterSourceBounds(
        left: 0.25,
        top: 0.5,
        right: 0.75,
        bottom: 0.75,
      ),
    );

    expect(mapped.left, closeTo(0.3, 1e-12));
    // y = (cropTop + normalizedY * cropHeight) / originalHeight
    // = (50 + 0.5 * 600) / 800 = 0.4375.
    expect(mapped.top, closeTo(0.4375, 1e-12));
    expect(mapped.right, closeTo(0.7, 1e-12));
    // y = (50 + 0.75 * 600) / 800 = 0.625.
    expect(mapped.bottom, closeTo(0.625, 1e-12));
  });

  test('refuses to map cropped OCR bounds when crop geometry is unknown', () {
    final provenance = RosterImageProvenance(
      sourceFileName: 'roster.png',
      originalFingerprint: 'sha256:original',
      croppedFingerprint: 'sha256:crop',
      originalWidth: 1000,
      originalHeight: 800,
      croppedWidth: 800,
      croppedHeight: 600,
      cropRectInOriginalImage: null,
    );

    expect(
      () => provenance.mapCroppedBoundsToOriginalImage(
        RosterSourceBounds(left: 0, top: 0, right: 1, bottom: 1),
      ),
      throwsStateError,
    );
  });

  test('rejects negative sequence positions and empty references', () {
    expect(
      () => RosterSourceLocation.ocrTextSequence(
        reference: 'OCR-TEXT:R1C1',
        rowIndex: -1,
        columnIndex: 0,
      ),
      throwsArgumentError,
    );
    expect(
      () => RosterSourceLocation.unknown(reference: ' '),
      throwsArgumentError,
    );
  });
}

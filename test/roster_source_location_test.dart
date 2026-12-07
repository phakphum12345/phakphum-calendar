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
      bounds: const RosterSourceBounds(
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

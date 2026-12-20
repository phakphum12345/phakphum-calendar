import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_ocr_cell_bounds_validator.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  group('RosterOcrCellBoundsValidator', () {
    final cell = RosterSourceBounds(
      left: 0.1,
      top: 0.2,
      right: 0.5,
      bottom: 0.6,
    );

    test('accepts an observation fully enclosed by the reviewed cell', () {
      expect(
        RosterOcrCellBoundsValidator.contains(
          cellBounds: cell,
          observationBounds: RosterSourceBounds(
            left: 0.2,
            top: 0.3,
            right: 0.4,
            bottom: 0.5,
          ),
        ),
        isTrue,
      );
    });

    test('accepts observations touching the cell boundary', () {
      expect(
        RosterOcrCellBoundsValidator.contains(
          cellBounds: cell,
          observationBounds: RosterSourceBounds(
            left: 0.1,
            top: 0.2,
            right: 0.5,
            bottom: 0.6,
          ),
        ),
        isTrue,
      );
    });

    test('rejects partial overlap even when the observation center is inside', () {
      expect(
        RosterOcrCellBoundsValidator.contains(
          cellBounds: cell,
          observationBounds: RosterSourceBounds(
            left: 0.08,
            top: 0.3,
            right: 0.3,
            bottom: 0.5,
          ),
        ),
        isFalse,
      );
    });

    test('rejects an observation outside the reviewed cell', () {
      expect(
        RosterOcrCellBoundsValidator.contains(
          cellBounds: cell,
          observationBounds: RosterSourceBounds(
            left: 0.6,
            top: 0.3,
            right: 0.7,
            bottom: 0.4,
          ),
        ),
        isFalse,
      );
    });
  });
}

import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:phakphum_calendar/features/shift_parser/application/roster_crop_measurement.dart';

void main() {
  group('RosterCropMeasurement', () {
    test('matches the cropper integer conversion for fractional bounds', () {
      final result = RosterCropMeasurement.fromImageBasedRect(
        const Rect.fromLTRB(10.9, 20.9, 80.8, 90.8),
        imageWidth: 100,
        imageHeight: 100,
      );

      // crop_your_image converts left/top and width/height independently.
      expect(result.left, 10);
      expect(result.top, 20);
      expect(result.right, 79);
      expect(result.bottom, 89);
    });

    test('keeps an exact full-frame crop inside the normalized image', () {
      final result = RosterCropMeasurement.fromImageBasedRect(
        const Rect.fromLTRB(0, 0, 100, 80),
        imageWidth: 100,
        imageHeight: 80,
      );

      expect(result.left, 0);
      expect(result.top, 0);
      expect(result.right, 100);
      expect(result.bottom, 80);
    });

    test('rejects invalid dimensions, non-finite and out-of-image rectangles', () {
      expect(
        () => RosterCropMeasurement.fromImageBasedRect(
          const Rect.fromLTRB(0, 0, 10, 10),
          imageWidth: 0,
          imageHeight: 10,
        ),
        throwsArgumentError,
      );
      final invalid = [
        const Rect.fromLTRB(-1, 0, 10, 10),
        const Rect.fromLTRB(0, 0, 101, 10),
        const Rect.fromLTRB(0, 0, 10, 81),
        const Rect.fromLTRB(10, 10, 10, 20),
        Rect.fromLTRB(double.nan, 0, 10, 10),
      ];
      for (final rect in invalid) {
        expect(
          () => RosterCropMeasurement.fromImageBasedRect(
            rect,
            imageWidth: 100,
            imageHeight: 80,
          ),
          throwsArgumentError,
        );
      }
    });

    test('rejects crop bounds that quantize to less than one pixel', () {
      expect(
        () => RosterCropMeasurement.fromImageBasedRect(
          const Rect.fromLTRB(1.2, 1.2, 1.8, 1.8),
          imageWidth: 10,
          imageHeight: 10,
        ),
        throwsArgumentError,
      );
    });
  });

  test('EXIF-normalizing parser returns the physical image dimensions', () {
    final source = image.Image(width: 7, height: 5);
    final bytes = Uint8List.fromList(image.encodePng(source));

    final parsed = parseExifNormalizedRosterImage(bytes);

    expect(parsed.width, 7);
    expect(parsed.height, 5);
    expect(parsed.image.width, 7);
    expect(parsed.image.height, 5);
  });
}

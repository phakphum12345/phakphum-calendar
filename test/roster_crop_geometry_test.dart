import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_crop_geometry.dart';

void main() {
  group('RosterCropGeometry', () {
    test('maps an unrotated crop from a downscaled decoded image', () {
      final geometry = RosterCropGeometry(
        originalWidth: 100,
        originalHeight: 80,
        decodedWidth: 50,
        decodedHeight: 40,
        quarterTurnsClockwise: 0,
        cropRect: const RosterCropRect(
          left: 5,
          top: 4,
          right: 25,
          bottom: 24,
        ),
      );

      final result = geometry.toOriginalImagePixelRect();

      expect(result.left, 10);
      expect(result.top, 8);
      expect(result.right, 50);
      expect(result.bottom, 48);
    });

    test('inverts a 90 degree clockwise display rotation', () {
      final geometry = RosterCropGeometry(
        originalWidth: 100,
        originalHeight: 80,
        decodedWidth: 40,
        decodedHeight: 50,
        quarterTurnsClockwise: 1,
        cropRect: const RosterCropRect(
          left: 4,
          top: 6,
          right: 20,
          bottom: 30,
        ),
      );

      final result = geometry.toOriginalImagePixelRect();

      expect(result.left, 12);
      expect(result.top, 40);
      expect(result.right, 60);
      expect(result.bottom, 72);
    });

    test('inverts a 180 degree display rotation', () {
      final geometry = RosterCropGeometry(
        originalWidth: 100,
        originalHeight: 80,
        decodedWidth: 50,
        decodedHeight: 40,
        quarterTurnsClockwise: 2,
        cropRect: const RosterCropRect(
          left: 5,
          top: 4,
          right: 25,
          bottom: 24,
        ),
      );

      final result = geometry.toOriginalImagePixelRect();

      expect(result.left, 50);
      expect(result.top, 32);
      expect(result.right, 90);
      expect(result.bottom, 72);
    });

    test('inverts a 270 degree clockwise display rotation', () {
      final geometry = RosterCropGeometry(
        originalWidth: 100,
        originalHeight: 80,
        decodedWidth: 40,
        decodedHeight: 50,
        quarterTurnsClockwise: 3,
        cropRect: const RosterCropRect(
          left: 4,
          top: 6,
          right: 20,
          bottom: 30,
        ),
      );

      final result = geometry.toOriginalImagePixelRect();

      expect(result.left, 40);
      expect(result.top, 8);
      expect(result.right, 88);
      expect(result.bottom, 60);
    });

    test('scales non-square source axes independently and rounds outward', () {
      final geometry = RosterCropGeometry(
        originalWidth: 1000,
        originalHeight: 800,
        decodedWidth: 500,
        decodedHeight: 400,
        quarterTurnsClockwise: 0,
        cropRect: const RosterCropRect(
          left: 10.25,
          top: 20.5,
          right: 100.1,
          bottom: 200.2,
        ),
      );

      final result = geometry.toOriginalImagePixelRect();

      expect(result.left, 20);
      expect(result.top, 41);
      expect(result.right, 201);
      expect(result.bottom, 401);
    });

    test('keeps a full-frame crop bounded for every rotation', () {
      for (var turns = 0; turns < 4; turns++) {
        final rotatedWidth = turns.isOdd ? 80 : 100;
        final rotatedHeight = turns.isOdd ? 100 : 80;
        final geometry = RosterCropGeometry(
          originalWidth: 100,
          originalHeight: 80,
          decodedWidth: rotatedWidth,
          decodedHeight: rotatedHeight,
          quarterTurnsClockwise: turns,
          cropRect: RosterCropRect(
            left: 0,
            top: 0,
            right: rotatedWidth.toDouble(),
            bottom: rotatedHeight.toDouble(),
          ),
        );

        final result = geometry.toOriginalImagePixelRect();

        expect(result.left, 0);
        expect(result.top, 0);
        expect(result.right, 100);
        expect(result.bottom, 80);
      }
    });

    test('rejects non-positive image dimensions', () {
      expect(
        () => RosterCropGeometry(
          originalWidth: 0,
          originalHeight: 80,
          decodedWidth: 50,
          decodedHeight: 40,
          quarterTurnsClockwise: 0,
          cropRect: const RosterCropRect(
            left: 0,
            top: 0,
            right: 10,
            bottom: 10,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('rejects rotations outside the supported quarter turns', () {
      for (final turns in [-1, 4]) {
        expect(
          () => RosterCropGeometry(
            originalWidth: 100,
            originalHeight: 80,
            decodedWidth: 50,
            decodedHeight: 40,
            quarterTurnsClockwise: turns,
            cropRect: const RosterCropRect(
              left: 0,
              top: 0,
              right: 10,
              bottom: 10,
            ),
          ),
          throwsArgumentError,
        );
      }
    });

    test('rejects empty, reversed, non-finite and out-of-image crop rectangles', () {
      final invalidRects = [
        const RosterCropRect(left: 2, top: 2, right: 2, bottom: 8),
        const RosterCropRect(left: 8, top: 2, right: 2, bottom: 8),
        const RosterCropRect(left: -1, top: 0, right: 8, bottom: 8),
        const RosterCropRect(left: 0, top: 0, right: 51, bottom: 8),
        const RosterCropRect(left: 0, top: 0, right: 8, bottom: 41),
        RosterCropRect(
          left: double.nan,
          top: 0,
          right: 8,
          bottom: 8,
        ),
      ];

      for (final rect in invalidRects) {
        expect(
          () => RosterCropGeometry(
            originalWidth: 100,
            originalHeight: 80,
            decodedWidth: 50,
            decodedHeight: 40,
            quarterTurnsClockwise: 0,
            cropRect: rect,
          ),
          throwsArgumentError,
        );
      }
    });
  });
}

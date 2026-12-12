import 'roster_source_location.dart';

/// A crop rectangle measured in the decoded image currently shown by the crop
/// UI. Coordinates are pixels, top-left origin, and may be fractional.
class RosterCropRect {
  const RosterCropRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;
}

/// Converts crop-view pixels back to the EXIF-normalized original image.
///
/// [originalWidth] and [originalHeight] describe the source after EXIF
/// orientation (including mirrored EXIF orientations) has been baked into the
/// pixels. [decodedWidth] and [decodedHeight] describe the image displayed by
/// the crop UI after its quarter-turn rotation. The crop UI is responsible for
/// inverting pan/zoom/view transforms before supplying [cropRect].
///
/// This class deliberately does not infer a crop rectangle from output bitmap
/// dimensions.
class RosterCropGeometry {
  RosterCropGeometry({
    required this.originalWidth,
    required this.originalHeight,
    required this.decodedWidth,
    required this.decodedHeight,
    required this.quarterTurnsClockwise,
    required this.cropRect,
  }) {
    if (originalWidth <= 0 ||
        originalHeight <= 0 ||
        decodedWidth <= 0 ||
        decodedHeight <= 0) {
      throw ArgumentError('Crop geometry dimensions must be positive.');
    }
    if (quarterTurnsClockwise < 0 || quarterTurnsClockwise > 3) {
      throw ArgumentError('Quarter turns must be between zero and three.');
    }
    final rect = cropRect;
    if (!rect.left.isFinite ||
        !rect.top.isFinite ||
        !rect.right.isFinite ||
        !rect.bottom.isFinite ||
        rect.left < 0 ||
        rect.top < 0 ||
        rect.right > decodedWidth ||
        rect.bottom > decodedHeight ||
        rect.right <= rect.left ||
        rect.bottom <= rect.top) {
      throw ArgumentError('Crop rectangle must be inside the decoded image.');
    }
  }

  final int originalWidth;
  final int originalHeight;
  final int decodedWidth;
  final int decodedHeight;
  final int quarterTurnsClockwise;
  final RosterCropRect cropRect;

  /// Returns an outward-rounded crop rectangle in EXIF-normalized source pixels.
  ///
  /// Decoding may downscale the source, so X and Y are scaled independently.
  /// Quarter-turns are then inverted to return to the pre-rotation source axes.
  RosterImagePixelRect toOriginalImagePixelRect() {
    final turns = quarterTurnsClockwise;
    final rotatedWidth = turns.isOdd ? originalHeight : originalWidth;
    final rotatedHeight = turns.isOdd ? originalWidth : originalHeight;
    final scaleX = rotatedWidth / decodedWidth;
    final scaleY = rotatedHeight / decodedHeight;

    final left = cropRect.left * scaleX;
    final top = cropRect.top * scaleY;
    final right = cropRect.right * scaleX;
    final bottom = cropRect.bottom * scaleY;

    late final double sourceLeft;
    late final double sourceTop;
    late final double sourceRight;
    late final double sourceBottom;

    switch (turns) {
      case 0:
        sourceLeft = left;
        sourceTop = top;
        sourceRight = right;
        sourceBottom = bottom;
      case 1:
        sourceLeft = top;
        sourceTop = originalHeight - right;
        sourceRight = bottom;
        sourceBottom = originalHeight - left;
      case 2:
        sourceLeft = originalWidth - right;
        sourceTop = originalHeight - bottom;
        sourceRight = originalWidth - left;
        sourceBottom = originalHeight - top;
      case 3:
        sourceLeft = originalWidth - bottom;
        sourceTop = left;
        sourceRight = originalWidth - top;
        sourceBottom = right;
    }

    return RosterImagePixelRect(
      left: sourceLeft.floor().clamp(0, originalWidth).toInt(),
      top: sourceTop.floor().clamp(0, originalHeight).toInt(),
      right: sourceRight.ceil().clamp(0, originalWidth).toInt(),
      bottom: sourceBottom.ceil().clamp(0, originalHeight).toInt(),
    );
  }
}

import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:crop_your_image/crop_your_image.dart';
import 'package:image/image.dart' as image;

import '../domain/roster_source_location.dart';

/// Parses the source into the exact orientation-normalized pixel space used by
/// crop measurement. Unlike the package default parser, this bakes all eight
/// EXIF orientations, including mirrored orientations, before exposing pixels.
ImageDetail<image.Image> parseExifNormalizedRosterImage(
  Uint8List data, {
  ImageFormat? inputFormat,
}) {
  final decoded = image.decodeImage(data);
  if (decoded == null) {
    throw const FormatException('Unable to decode roster image bytes.');
  }
  final normalized = image.bakeOrientation(decoded);
  return ImageDetail<image.Image>(
    image: normalized,
    width: normalized.width.toDouble(),
    height: normalized.height.toDouble(),
  );
}

/// Converts crop_your_image's measured ImageBasedRect into the exact integer
/// pixel rectangle used by its default image cropper.
///
/// The cropper truncates top-left coordinates and width/height independently
/// with toInt(). Matching that quantization is essential: OCR pixels must map
/// back to the same source rectangle that was actually cropped.
class RosterCropMeasurement {
  const RosterCropMeasurement._();

  static RosterImagePixelRect fromImageBasedRect(
    Rect rect, {
    required int imageWidth,
    required int imageHeight,
  }) {
    if (imageWidth <= 0 || imageHeight <= 0) {
      throw ArgumentError('Image dimensions must be positive.');
    }
    if (!rect.left.isFinite ||
        !rect.top.isFinite ||
        !rect.right.isFinite ||
        !rect.bottom.isFinite ||
        rect.left < 0 ||
        rect.top < 0 ||
        rect.right > imageWidth ||
        rect.bottom > imageHeight ||
        rect.right <= rect.left ||
        rect.bottom <= rect.top) {
      throw ArgumentError('Measured crop rectangle must be inside the image.');
    }

    final left = rect.left.toInt();
    final top = rect.top.toInt();
    final width = rect.width.toInt();
    final height = rect.height.toInt();
    final right = left + width;
    final bottom = top + height;
    if (width <= 0 ||
        height <= 0 ||
        right > imageWidth ||
        bottom > imageHeight) {
      throw ArgumentError('Measured crop rectangle is smaller than one pixel or out of bounds.');
    }

    return RosterImagePixelRect(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
    );
  }
}

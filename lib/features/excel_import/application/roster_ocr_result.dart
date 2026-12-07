import 'dart:convert';

import '../../shift_parser/domain/roster_source_location.dart';

/// A provider observation may be a word or line, not necessarily a roster cell.
class RosterOcrObservation {
  RosterOcrObservation({
    required this.text,
    required this.bounds,
    this.confidence,
  }) {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(text, 'text');
    }
    if (confidence != null &&
        (!confidence!.isFinite || confidence! < 0 || confidence! > 100)) {
      throw ArgumentError.value(confidence, 'confidence');
    }
  }

  final String text;
  final RosterSourceBounds bounds;
  final double? confidence;
}

class RosterOcrResult {
  RosterOcrResult({
    required this.text,
    required List<RosterOcrObservation> observations,
  }) : observations = List.unmodifiable(observations);

  factory RosterOcrResult.fromJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('OCR result must be an object.');
    }
    return RosterOcrResult.fromMap(decoded);
  }

  factory RosterOcrResult.fromMap(Map<String, dynamic> source) {
    final text = source['text'];
    final raw = source['observations'];
    if (text is! String || raw is! List) {
      throw const FormatException('OCR result is missing fields.');
    }
    final observations = <RosterOcrObservation>[];
    for (final value in raw) {
      if (value is! Map) {
        throw const FormatException('OCR observation must be an object.');
      }
      final item = Map<String, dynamic>.from(value);
      final boundsValue = item['bounds'];
      if (item['text'] is! String || boundsValue is! Map) {
        throw const FormatException('OCR observation is missing text or bounds.');
      }
      final bounds = Map<String, dynamic>.from(boundsValue);
      double number(String key) {
        final value = bounds[key];
        if (value is! num) {
          throw FormatException('OCR bounds.$key must be numeric.');
        }
        return value.toDouble();
      }

      final confidence = item['confidence'];
      if (confidence != null && confidence is! num) {
        throw const FormatException('Invalid OCR confidence.');
      }
      observations.add(
        RosterOcrObservation(
          text: item['text'] as String,
          bounds: RosterSourceBounds(
            left: number('left'),
            top: number('top'),
            right: number('right'),
            bottom: number('bottom'),
          ),
          confidence: (confidence as num?)?.toDouble(),
        ),
      );
    }
    return RosterOcrResult(text: text, observations: observations);
  }

  final String text;
  final List<RosterOcrObservation> observations;

  bool get hasGeometricEvidence => observations.isNotEmpty;

  /// Preserves provider geometry as independent word/line evidence.
  /// These observations are not roster-cell rectangles.
  List<RosterSourceObservation> get sourceObservations => List.unmodifiable([
    for (final entry in observations.asMap().entries)
      RosterSourceObservation(
        id: 'ocr-observation-${(entry.key + 1).toString().padLeft(4, '0')}',
        text: entry.value.text,
        bounds: entry.value.bounds,
        confidence: entry.value.confidence,
      ),
  ]);
}

/// Measured image dimensions and fingerprints for the OCR input lineage.
class RosterImageProvenance {
  RosterImageProvenance({
    required this.sourceFileName,
    required this.originalFingerprint,
    required this.croppedFingerprint,
    required this.originalWidth,
    required this.originalHeight,
    required this.croppedWidth,
    required this.croppedHeight,
    required this.cropRectInOriginalImage,
  }) {
    if (sourceFileName.trim().isEmpty ||
        originalFingerprint.trim().isEmpty ||
        croppedFingerprint.trim().isEmpty) {
      throw ArgumentError('Image provenance identifiers must not be empty.');
    }
    if (originalWidth <= 0 ||
        originalHeight <= 0 ||
        croppedWidth <= 0 ||
        croppedHeight <= 0) {
      throw ArgumentError('Image dimensions must be positive.');
    }
    final rect = cropRectInOriginalImage;
    if (rect != null &&
        (rect.left < 0 ||
            rect.top < 0 ||
            rect.right > originalWidth ||
            rect.bottom > originalHeight ||
            rect.right <= rect.left ||
            rect.bottom <= rect.top)) {
      throw ArgumentError('Crop rectangle must be inside the original image.');
    }
  }

  final String sourceFileName;
  final String originalFingerprint;
  final String croppedFingerprint;
  final int originalWidth;
  final int originalHeight;
  final int croppedWidth;
  final int croppedHeight;
  final RosterImagePixelRect? cropRectInOriginalImage;

  bool get hasOriginalImageTransform => cropRectInOriginalImage != null;

  Map<String, Object?> toMap() => {
    'sourceFileName': sourceFileName,
    'originalFingerprint': originalFingerprint,
    'croppedFingerprint': croppedFingerprint,
    'originalDimensions': {
      'width': originalWidth,
      'height': originalHeight,
    },
    'croppedDimensions': {
      'width': croppedWidth,
      'height': croppedHeight,
    },
    'cropRectInOriginalImage': cropRectInOriginalImage?.toMap(),
    'cropTransformStatus': hasOriginalImageTransform ? 'known' : 'unknown',
    'ocrGeometryCoordinateSpace': 'cropped_image_normalized',
  };
}

class RosterImagePixelRect {
  const RosterImagePixelRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });
  final int left;
  final int top;
  final int right;
  final int bottom;

  Map<String, int> toMap() => {
    'left': left,
    'top': top,
    'right': right,
    'bottom': bottom,
  };
}

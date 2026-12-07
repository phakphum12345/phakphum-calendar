import '../../shift_parser/domain/roster_source_location.dart';

/// A single OCR observation with provider-supplied normalized image geometry.
///
/// Bounds use a top-left origin and are normalized to the cropped image.
/// The observation may represent a word or a complete text line depending on
/// the OCR provider; callers must not treat it as a cell unless they can
/// establish that relationship from the source layout.
class RosterOcrObservation {
  RosterOcrObservation({
    required this.text,
    required this.bounds,
    this.confidence,
  }) {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(text, 'text', 'Must not be empty.');
    }
    if (confidence != null &&
        (!confidence!.isFinite || confidence! < 0 || confidence! > 100)) {
      throw ArgumentError.value(confidence, 'confidence', 'Must be between 0 and 100.');
    }
  }

  final String text;
  final RosterSourceBounds bounds;
  /// Provider confidence on a 0..100 scale, when supplied.
  final double? confidence;
}

/// Structured OCR output. Plain text remains available for existing review
/// flows while observations preserve geometry supplied by the OCR provider.
class RosterOcrResult {
  RosterOcrResult({
    required this.text,
    required List<RosterOcrObservation> observations,
  }) : observations = List.unmodifiable(observations);

  final String text;
  final List<RosterOcrObservation> observations;

  bool get hasGeometricEvidence => observations.isNotEmpty;
}

import 'dart:convert';

import '../../shift_parser/domain/roster_source_location.dart';

export '../../shift_parser/domain/roster_source_location.dart' show RosterImagePixelRect, RosterImageProvenance;

/// A provider observation may be a word or line, not necessarily a roster cell.
class RosterOcrObservation {
  RosterOcrObservation({
    required this.text,
    required this.bounds,
    this.confidence,
    this.id,
  }) {
    if (id != null && id!.trim().isEmpty) {
      throw ArgumentError.value(id, 'id');
    }
    if (text.trim().isEmpty) {
      throw ArgumentError.value(text, 'text');
    }
    if (confidence != null &&
        (!confidence!.isFinite || confidence! < 0 || confidence! > 100)) {
      throw ArgumentError.value(confidence, 'confidence');
    }
  }

  /// Stable provider/source observation identity when one is available.
  final String? id;
  final String text;
  final RosterSourceBounds bounds;
  final double? confidence;
}


/// A heuristic visual text line assembled from provider observations.
/// It is layout evidence only: it is never promoted to a roster cell.
class RosterOcrLine {
  RosterOcrLine({
    required List<RosterOcrObservation> observations,
  }) : observations = List.unmodifiable(observations) {
    if (observations.isEmpty) {
      throw ArgumentError('An OCR line must contain at least one observation.');
    }
    final ordered = [...observations]
      ..sort((left, right) => left.bounds.left.compareTo(right.bounds.left));
    text = ordered.map((item) => item.text.trim()).join(' ');
    bounds = RosterSourceBounds(
      left: ordered.map((item) => item.bounds.left).reduce((a, b) => a < b ? a : b),
      top: observations.map((item) => item.bounds.top).reduce((a, b) => a < b ? a : b),
      right: ordered.map((item) => item.bounds.right).reduce((a, b) => a > b ? a : b),
      bottom: observations.map((item) => item.bounds.bottom).reduce((a, b) => a > b ? a : b),
    );
    final confidences = observations
        .map((item) => item.confidence)
        .whereType<double>()
        .toList(growable: false);
    confidence = confidences.isEmpty
        ? null
        : confidences.reduce((a, b) => a + b) / confidences.length;
  }

  final List<RosterOcrObservation> observations;
  late final String text;
  late final RosterSourceBounds bounds;
  late final double? confidence;

  /// Explicitly marks this as a visual grouping heuristic, not provider output.
  String get evidenceKind => 'heuristic_visual_text_line';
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
          id: item['id'] is String ? item['id'] as String : null,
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

  /// Whether provider geometry still describes the exact recognized text.
  /// Whitespace at the edges is ignored, matching the import review field.
  bool matchesRecognizedText(String candidate) =>
      text.trim() == candidate.trim();

  /// Groups word-level boxes by vertical overlap, then orders lines top-to-bottom.
  /// This is deliberately not a cell detector and does not alter source observations.
  List<RosterOcrLine> get visualLines {
    final sorted = [...observations]
      ..sort((left, right) {
        final vertical = left.bounds.top.compareTo(right.bounds.top);
        return vertical != 0 ? vertical : left.bounds.left.compareTo(right.bounds.left);
      });
    final groups = <List<RosterOcrObservation>>[];
    for (final observation in sorted) {
      var bestGroup = -1;
      var bestOverlap = 0.0;
      for (var index = 0; index < groups.length; index++) {
        final current = RosterOcrLine(observations: groups[index]);
        final overlapTop = observation.bounds.top > current.bounds.top
            ? observation.bounds.top
            : current.bounds.top;
        final overlapBottom = observation.bounds.bottom < current.bounds.bottom
            ? observation.bounds.bottom
            : current.bounds.bottom;
        final overlap = overlapBottom - overlapTop;
        final smallerHeight = [
          observation.bounds.bottom - observation.bounds.top,
          current.bounds.bottom - current.bounds.top,
        ].reduce((a, b) => a < b ? a : b);
        final ratio = overlap > 0 && smallerHeight > 0
            ? overlap / smallerHeight
            : 0.0;
        if (ratio >= 0.5 && ratio > bestOverlap) {
          bestOverlap = ratio;
          bestGroup = index;
        }
      }
      if (bestGroup < 0) {
        groups.add([observation]);
      } else {
        groups[bestGroup].add(observation);
      }
    }
    final lines = groups
        .map((group) => RosterOcrLine(observations: group))
        .toList(growable: false)
      ..sort((left, right) {
        final vertical = left.bounds.top.compareTo(right.bounds.top);
        return vertical != 0 ? vertical : left.bounds.left.compareTo(right.bounds.left);
      });
    return List.unmodifiable(lines);
  }

  /// Preserves provider geometry as independent word/line evidence.
  /// These observations are not roster-cell rectangles.
  List<RosterSourceObservation> get sourceObservations => List.unmodifiable([
    for (final entry in observations.asMap().entries)
      RosterSourceObservation(
        id: entry.value.id ??
            'ocr-observation-${(entry.key + 1).toString().padLeft(4, '0')}',
        text: entry.value.text,
        bounds: entry.value.bounds,
        confidence: entry.value.confidence,
      ),
  ]);
}

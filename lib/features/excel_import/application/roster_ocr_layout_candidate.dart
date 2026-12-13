import 'dart:math' as math;

import 'roster_ocr_result.dart';
import '../../shift_parser/domain/roster_source_location.dart';

/// Geometry-only layout hypothesis built from provider OCR observations.
///
/// Rows are visual-line groupings; columns are left-edge alignment bands.
/// Neither is a semantic roster cell, date axis, employee axis, or shift code.
/// The source observation objects are retained unchanged for human review.
class RosterOcrLayoutCandidate {
  RosterOcrLayoutCandidate._({
    required this.rows,
    required this.columns,
    required this.slots,
    required this.alignmentTolerance,
    required this.warnings,
  });

  factory RosterOcrLayoutCandidate.buildFromSourceObservations(
    List<RosterSourceObservation> sourceObservations,
  ) {
    final coordinateSpaces = sourceObservations
        .map((item) => item.coordinateSpace)
        .toSet();
    if (coordinateSpaces.length > 1) {
      throw ArgumentError(
        'OCR layout observations must use one coordinate space.',
      );
    }
    final result = RosterOcrResult(
      text: sourceObservations
          .map((item) => item.textRedacted ? '[redacted]' : item.text)
          .join(' '),
      observations: [
        for (final item in sourceObservations)
          RosterOcrObservation(
            id: item.id,
            text: item.textRedacted ? '[redacted]' : item.text,
            bounds: item.bounds,
            confidence: item.confidence,
          ),
      ],
    );
    return RosterOcrLayoutCandidate.build(
      visualLines: result.visualLines,
    );
  }

  factory RosterOcrLayoutCandidate.build({
    required List<RosterOcrLine> visualLines,
  }) {
    final observations = [
      for (final line in visualLines) ...line.observations,
    ];
    if (observations.isEmpty) {
      return RosterOcrLayoutCandidate._(
        rows: List.unmodifiable(visualLines),
        columns: const [],
        slots: const [],
        alignmentTolerance: 0,
        warnings: const ['ไม่มีกรอบ OCR สำหรับวิเคราะห์แนวคอลัมน์'],
      );
    }

    final widths = observations
        .map((item) => item.bounds.right - item.bounds.left)
        .toList()
      ..sort();
    final medianWidth = widths[widths.length ~/ 2];
    // Scale the tolerance from observed glyph widths rather than a fixed
    // roster template or a hard-coded number of columns.
    final tolerance = math.max(0.008, medianWidth * 0.6).toDouble();

    final bands = <_MutableAlignmentBand>[];
    final ordered = [...observations]
      ..sort((left, right) => left.bounds.left.compareTo(right.bounds.left));
    for (final observation in ordered) {
      var selected = -1;
      var bestDistance = double.infinity;
      for (var index = 0; index < bands.length; index++) {
        final distance = (bands[index].left - observation.bounds.left).abs();
        if (distance <= tolerance && distance < bestDistance) {
          selected = index;
          bestDistance = distance;
        }
      }
      if (selected < 0) {
        bands.add(_MutableAlignmentBand(observation.bounds.left)
          ..observations.add(observation));
      } else {
        bands[selected].observations.add(observation);
        bands[selected].recalculateLeft();
      }
    }

    bands.sort((left, right) => left.left.compareTo(right.left));
    final columns = bands
        .map(
          (band) => RosterOcrAlignmentBand(
            left: band.left,
            observations: band.observations,
          ),
        )
        .toList(growable: false);

    final rowByObservation = <RosterOcrObservation, int>{};
    for (var rowIndex = 0; rowIndex < visualLines.length; rowIndex++) {
      for (final observation in visualLines[rowIndex].observations) {
        rowByObservation[observation] = rowIndex;
      }
    }
    final columnByObservation = <RosterOcrObservation, int>{};
    for (var columnIndex = 0; columnIndex < columns.length; columnIndex++) {
      for (final observation in columns[columnIndex].observations) {
        columnByObservation[observation] = columnIndex;
      }
    }
    final slotObservations =
        <(int, int), List<RosterOcrObservation>>{};
    for (final observation in observations) {
      final rowIndex = rowByObservation[observation];
      final columnIndex = columnByObservation[observation];
      if (rowIndex == null || columnIndex == null) continue;
      slotObservations
          .putIfAbsent((rowIndex, columnIndex), () => [])
          .add(observation);
    }
    final slots = slotObservations.entries
        .map(
          (entry) => RosterOcrLayoutSlotCandidate(
            rowIndex: entry.key.$1,
            alignmentBandIndex: entry.key.$2,
            observations: entry.value,
          ),
        )
        .toList(growable: false)
      ..sort((left, right) {
        final row = left.rowIndex.compareTo(right.rowIndex);
        return row != 0
            ? row
            : left.alignmentBandIndex.compareTo(right.alignmentBandIndex);
      });

    final warnings = <String>[
      'แนวคอลัมน์เป็นการจัดกลุ่มจากขอบซ้ายของกรอบ OCR ไม่ใช่ขอบเขตเซลล์จริง',
      'ยังไม่ระบุว่าแนวใดเป็นชื่อบุคลากร วันที่ หรือรหัสเวร',
      'กรุณาตรวจภาพต้นฉบับและยืนยันทุกช่องก่อนนำไปสร้าง Schedule',
    ];
    if (visualLines.length < 2) {
      warnings.add('พบแถวน้อยกว่า 2 แถว จึงมีหลักฐานไม่พอประเมินโครงสร้างตาราง');
    }
    if (columns.length < 2) {
      warnings.add('พบแนวคอลัมน์น้อยกว่า 2 แนว จึงยังประเมินตารางสองมิติไม่ได้');
    }
    return RosterOcrLayoutCandidate._(
      rows: List.unmodifiable(visualLines),
      columns: List.unmodifiable(columns),
      slots: List.unmodifiable(slots),
      alignmentTolerance: tolerance,
      warnings: List.unmodifiable(warnings),
    );
  }

  final List<RosterOcrLine> rows;
  final List<RosterOcrAlignmentBand> columns;
  /// Populated row × alignment-band intersections; these are not actual cells.
  final List<RosterOcrLayoutSlotCandidate> slots;
  final double alignmentTolerance;
  final List<String> warnings;

  String get evidenceKind => 'heuristic_ocr_alignment_candidate';
  bool get hasTwoDimensionalEvidence => rows.length >= 2 && columns.length >= 2;
}

class RosterOcrAlignmentBand {
  RosterOcrAlignmentBand({
    required this.left,
    required List<RosterOcrObservation> observations,
  }) : observations = List.unmodifiable(observations);

  /// Representative normalized left edge, not a source cell boundary.
  final double left;
  final List<RosterOcrObservation> observations;
}

class _MutableAlignmentBand {
  _MutableAlignmentBand(this.left);

  double left;
  final List<RosterOcrObservation> observations = [];

  void recalculateLeft() {
    final values = observations.map((item) => item.bounds.left).toList()..sort();
    left = values[values.length ~/ 2];
  }
}


/// A populated intersection of heuristic visual rows and left-edge bands.
/// It retains provider observations and deliberately has no synthesized bounds.
class RosterOcrLayoutSlotCandidate {
  RosterOcrLayoutSlotCandidate({
    required this.rowIndex,
    required this.alignmentBandIndex,
    required List<RosterOcrObservation> observations,
  }) : observations = List.unmodifiable(
         [...observations]
           ..sort((left, right) => left.bounds.left.compareTo(right.bounds.left)),
       );

  final int rowIndex;
  final int alignmentBandIndex;
  final List<RosterOcrObservation> observations;

  String get displayText =>
      observations.map((item) => item.text.trim()).join(' ');

  List<String> get sourceObservationIds => [
    for (final observation in observations)
      observation.id ?? 'unidentified-ocr-observation',
  ];
}

import 'roster_source_location.dart';

/// Validates that reviewer-drawn semantic cell bounds actually enclose every
/// OCR observation assigned to that role. Both rectangles must use the same
/// normalized coordinate space; callers enforce the coordinate-space identity.
class RosterOcrCellBoundsValidator {
  const RosterOcrCellBoundsValidator._();

  /// Returns true only when the complete observation rectangle is contained
  /// by the reviewer-confirmed cell rectangle. Partial overlap is insufficient.
  static bool contains({
    required RosterSourceBounds cellBounds,
    required RosterSourceBounds observationBounds,
  }) {
    return observationBounds.left >= cellBounds.left &&
        observationBounds.top >= cellBounds.top &&
        observationBounds.right <= cellBounds.right &&
        observationBounds.bottom <= cellBounds.bottom;
  }
}

enum WorksheetVisibility { visible, hidden, veryHidden, unknown }

class WorksheetInfo {
  const WorksheetInfo({
    required this.name,
    required this.rowCount,
    required this.columnCount,
    this.visibility = WorksheetVisibility.visible,
    this.hiddenRowIndexes = const [],
    this.hiddenColumnIndexes = const [],
    this.drawingAnchors = const [],
    this.mergedRanges = const [],
  });

  final String name;
  final int rowCount;
  final int columnCount;

  /// Visibility declared by xl/workbook.xml. Unknown is never treated as proof
  /// that the source worksheet is visible.
  final WorksheetVisibility visibility;

  /// Zero-based source row indexes whose OOXML row metadata marks them hidden.
  final List<int> hiddenRowIndexes;

  /// Zero-based source column indexes whose OOXML column metadata marks them hidden.
  final List<int> hiddenColumnIndexes;

  /// Drawing objects anchored to worksheet coordinates. Object content is not
  /// interpreted or OCR'd by the workbook metadata reader.
  final List<WorksheetDrawingAnchorInfo> drawingAnchors;

  /// Exact source merge ranges reported by the workbook parser. Coordinates
  /// are zero-based and inclusive; the A1 range is retained verbatim.
  final List<WorksheetMergedRangeInfo> mergedRanges;

  bool get isHidden =>
      visibility == WorksheetVisibility.hidden ||
      visibility == WorksheetVisibility.veryHidden;
}


/// Source-cell geometry for an OOXML drawing object. Row/column indexes are
/// zero-based as encoded by the drawing anchor; null means the source did not
/// provide a trustworthy cell marker (for example, an absolute anchor).
class WorksheetDrawingAnchorInfo {
  WorksheetDrawingAnchorInfo({
    required this.drawingPartName,
    required this.anchorType,
    required List<String> objectKinds,
    List<String> mediaPartNames = const [],
    this.fromRowIndex,
    this.fromColumnIndex,
    this.toRowIndex,
    this.toColumnIndex,
  }) : objectKinds = List.unmodifiable(objectKinds),
       mediaPartNames = List.unmodifiable(mediaPartNames);

  final String drawingPartName;
  final String anchorType;
  final List<String> objectKinds;

  /// Internal package media parts referenced by this drawing anchor's image
  /// relationships. Names are retained as provenance; media bytes are not read.
  final List<String> mediaPartNames;

  final int? fromRowIndex;
  final int? fromColumnIndex;
  final int? toRowIndex;
  final int? toColumnIndex;

  bool get hasCellOrigin => fromRowIndex != null && fromColumnIndex != null;
}

/// Exact merged-cell rectangle from the original worksheet.
class WorksheetMergedRangeInfo {
  const WorksheetMergedRangeInfo({
    required this.rangeA1,
    required this.startRowIndex,
    required this.startColumnIndex,
    required this.endRowIndex,
    required this.endColumnIndex,
  });

  final String rangeA1;
  final int startRowIndex;
  final int startColumnIndex;
  final int endRowIndex;
  final int endColumnIndex;
}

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
    List<WorksheetDrawingMediaReference> mediaReferences = const [],
    this.fromRowIndex,
    this.fromColumnIndex,
    this.toRowIndex,
    this.toColumnIndex,
  }) : objectKinds = List.unmodifiable(objectKinds),
       mediaPartNames = List.unmodifiable(mediaPartNames),
       mediaReferences = List.unmodifiable(mediaReferences);

  final String drawingPartName;
  final String anchorType;
  final List<String> objectKinds;

  /// Internal package media parts referenced by this drawing anchor's image
  /// relationships. Names and relationship IDs are retained as provenance.
  final List<String> mediaPartNames;

  /// Exact internal drawing relationship IDs and target media parts.
  final List<WorksheetDrawingMediaReference> mediaReferences;

  final int? fromRowIndex;
  final int? fromColumnIndex;
  final int? toRowIndex;
  final int? toColumnIndex;

  bool get hasCellOrigin => fromRowIndex != null && fromColumnIndex != null;
}


/// One verified OOXML relationship from a drawing object to an internal media
/// package part. The relationship ID is retained so image bytes remain
/// traceable to the exact drawing relationship and worksheet anchor.
class WorksheetDrawingMediaReference {
  const WorksheetDrawingMediaReference({
    required this.relationshipId,
    required this.mediaPartName,
  });

  final String relationshipId;
  final String mediaPartName;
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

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
    this.fromRowIndex,
    this.fromColumnIndex,
    this.toRowIndex,
    this.toColumnIndex,
  }) : objectKinds = List.unmodifiable(objectKinds);

  final String drawingPartName;
  final String anchorType;
  final List<String> objectKinds;
  final int? fromRowIndex;
  final int? fromColumnIndex;
  final int? toRowIndex;
  final int? toColumnIndex;

  bool get hasCellOrigin => fromRowIndex != null && fromColumnIndex != null;
}

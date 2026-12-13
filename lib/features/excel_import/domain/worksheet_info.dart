enum WorksheetVisibility { visible, hidden, veryHidden, unknown }

class WorksheetInfo {
  const WorksheetInfo({
    required this.name,
    required this.rowCount,
    required this.columnCount,
    this.visibility = WorksheetVisibility.visible,
    this.hiddenRowIndexes = const [],
    this.hiddenColumnIndexes = const [],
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

  bool get isHidden =>
      visibility == WorksheetVisibility.hidden ||
      visibility == WorksheetVisibility.veryHidden;
}

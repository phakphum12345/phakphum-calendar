import 'normalized_cell.dart';
import 'roster_source_location.dart';

class ShiftParserInput {
  const ShiftParserInput({
    required this.spreadsheetId,
    required this.spreadsheetTitle,
    required this.sheetId,
    required this.sheetTitle,
    required this.timeZone,
    required this.cells,
    this.sourceLocationKind = RosterSourceLocationKind.originalGridCell,
    this.sourcePageIndex,
    this.sourcePageFingerprint,
    this.sourceRegionId,
    this.sourceRegionStartRow,
    this.sourceRegionEndRow,
    this.sourceRegionStartColumn,
    this.sourceRegionEndColumn,
  });

  final String spreadsheetId;
  final String spreadsheetTitle;
  final int sheetId;
  final String sheetTitle;
  final String? timeZone;
  final List<NormalizedCell> cells;
  /// Classification of the coordinates attached to normalized cells.
  final RosterSourceLocationKind sourceLocationKind;
  /// Zero-based PDF page index for page-scoped OCR/PDF parsing.
  final int? sourcePageIndex;
  /// Raster fingerprint for this page; never substitute the whole-PDF hash.
  final String? sourcePageFingerprint;
  /// Explicitly accepted region identity; null means the source remains unsplit.
  final String? sourceRegionId;
  final int? sourceRegionStartRow;
  final int? sourceRegionEndRow;
  final int? sourceRegionStartColumn;
  final int? sourceRegionEndColumn;
}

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
  });

  final String spreadsheetId;
  final String spreadsheetTitle;
  final int sheetId;
  final String sheetTitle;
  final String? timeZone;
  final List<NormalizedCell> cells;
  /// Classification of the coordinates attached to normalized cells.
  final RosterSourceLocationKind sourceLocationKind;
}

import 'normalized_cell.dart';
import 'roster_source_location.dart';

/// A source-coordinate region proposed for independent roster interpretation.
///
/// A candidate is evidence for review, not an accepted context or table split.
class RosterRegionCandidate {
  const RosterRegionCandidate({
    required this.id,
    required this.sheetId,
    required this.sheetTitle,
    required this.startRow,
    required this.endRow,
    required this.startColumn,
    required this.endColumn,
    required this.sourceCells,
    required this.evidence,
    this.blankRowGaps = const [],
    this.blankColumnGaps = const [],
    this.spreadsheetId = '',
    this.spreadsheetTitle = '',
    this.timeZone,
    this.sourceLocationKind = RosterSourceLocationKind.unknown,
  });

  final String id;
  final int sheetId;
  final String sheetTitle;
  final int startRow;
  final int endRow;
  final int startColumn;
  final int endColumn;
  final List<NormalizedCell> sourceCells;
  final List<String> evidence;

  /// Original zero-based coordinates of blank rows retained as boundary evidence.
  final List<int> blankRowGaps;

  /// Original zero-based coordinates of blank columns retained as boundary evidence.
  final List<int> blankColumnGaps;
  final String spreadsheetId;
  final String spreadsheetTitle;
  final String? timeZone;
  final RosterSourceLocationKind sourceLocationKind;

  bool get requiresReview => true;
  bool get isAcceptedContext => false;
}

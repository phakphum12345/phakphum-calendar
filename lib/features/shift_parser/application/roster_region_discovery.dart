import '../domain/normalized_cell.dart';
import '../domain/roster_region_candidate.dart';
import '../domain/shift_parser_input.dart';

/// Conservative discovery of source-coordinate regions for independent review.
/// Gaps of at least two empty rows/columns are boundary candidates; a single
/// blank column remains inside its region and is recorded as source evidence.
class RosterRegionDiscovery {
  const RosterRegionDiscovery();

  List<RosterRegionCandidate> discover(ShiftParserInput input) {
    final populated = input.cells.where(_hasSourceEvidence).toList()
      ..sort((a, b) {
        final row = a.rowIndex.compareTo(b.rowIndex);
        return row != 0 ? row : a.columnIndex.compareTo(b.columnIndex);
      });
    if (populated.isEmpty) return const [];
    final rows = populated.map((cell) => cell.rowIndex).toSet().toList()..sort();
    final rowBands = _bands(rows);
    final candidates = <RosterRegionCandidate>[];
    for (var rowIndex = 0; rowIndex < rowBands.length; rowIndex++) {
      final rowBand = rowBands[rowIndex];
      final bandCells = populated.where((cell) =>
          cell.rowIndex >= rowBand.first && cell.rowIndex <= rowBand.last).toList();
      final columns = bandCells.map((cell) => cell.columnIndex).toSet().toList()..sort();
      final columnBands = _bands(columns);
      final rowGaps = _gaps(rows, rowBand.first, rowBand.last).isNotEmpty
          ? _gaps(rows, rowBand.first, rowBand.last)
          : _gapsBetweenBands(rowBands, rowIndex);
      for (var columnIndex = 0; columnIndex < columnBands.length; columnIndex++) {
        final columnBand = columnBands[columnIndex];
        final cells = bandCells.where((cell) =>
            cell.columnIndex >= columnBand.first &&
            cell.columnIndex <= columnBand.last).toList();
        if (cells.isEmpty) continue;
        final columnGaps = _gaps(columns, columnBand.first, columnBand.last).isNotEmpty
            ? _gaps(columns, columnBand.first, columnBand.last)
            : _gapsBetweenBands(columnBands, columnIndex);
        final evidence = <String>[
          'populated_source_cells',
          if (rowGaps.isNotEmpty) 'blank_row_boundary_evidence',
          if (columnGaps.isNotEmpty) 'blank_column_boundary_evidence',
          if (_containsDateLikeHeader(cells)) 'date_header_like_evidence',
          if (_containsRepeatedLabels(cells)) 'repeated_label_evidence',
        ];
        final startRow = cells.map((c) => c.rowIndex).reduce(_min);
        final endRow = cells.map((c) => c.rowIndex).reduce(_max);
        final startColumn = cells.map((c) => c.columnIndex).reduce(_min);
        final endColumn = cells.map((c) => c.columnIndex).reduce(_max);
        candidates.add(RosterRegionCandidate(
          id: 'sheet-${input.sheetId}:r$startRow-$endRow:c$startColumn-$endColumn',
          sheetId: input.sheetId,
          sheetTitle: input.sheetTitle,
          startRow: startRow,
          endRow: endRow,
          startColumn: startColumn,
          endColumn: endColumn,
          sourceCells: List.unmodifiable(cells),
          evidence: List.unmodifiable(evidence),
          blankRowGaps: List.unmodifiable(rowGaps),
          blankColumnGaps: List.unmodifiable(columnGaps),
          spreadsheetId: input.spreadsheetId,
          spreadsheetTitle: input.spreadsheetTitle,
          timeZone: input.timeZone,
          sourceLocationKind: input.sourceLocationKind,
        ));
      }
    }
    return List.unmodifiable(candidates);
  }

  bool _hasSourceEvidence(NormalizedCell cell) =>
      (cell.text?.trim().isNotEmpty ?? false) ||
      (cell.rawValue != null && cell.rawValue.toString().trim().isNotEmpty) ||
      (cell.formula?.trim().isNotEmpty ?? false) ||
      cell.isMerged;

  List<List<int>> _bands(List<int> coordinates) {
    if (coordinates.isEmpty) return const [];
    final result = <List<int>>[];
    var current = <int>[coordinates.first];
    for (final coordinate in coordinates.skip(1)) {
      if (coordinate - current.last >= 3) {
        result.add(current);
        current = <int>[coordinate];
      } else {
        current.add(coordinate);
      }
    }
    result.add(current);
    return result;
  }

  List<int> _gaps(List<int> coordinates, int start, int end) {
    final present = coordinates.toSet();
    return [for (var n = start + 1; n < end; n++) if (!present.contains(n)) n];
  }

  List<int> _gapsBetweenBands(List<List<int>> bands, int index) {
    if (index + 1 >= bands.length) return const [];
    return [for (var n = bands[index].last + 1; n < bands[index + 1].first; n++) n];
  }

  bool _containsDateLikeHeader(List<NormalizedCell> cells) {
    final byRow = <int, List<NormalizedCell>>{};
    for (final cell in cells) {
      byRow.putIfAbsent(cell.rowIndex, () => []).add(cell);
    }
    return byRow.values.any((row) => row.where((cell) {
      final value = cell.text?.trim() ?? cell.rawValue?.toString().trim() ?? '';
      return RegExp(r'^(?:[1-9]|[12][0-9]|3[01])$').hasMatch(value);
    }).length >= 3);
  }

  bool _containsRepeatedLabels(List<NormalizedCell> cells) {
    final counts = <String, int>{};
    for (final cell in cells) {
      final value = cell.text?.trim().toLowerCase() ?? '';
      if (value.isEmpty || RegExp(r'^\d+$').hasMatch(value)) continue;
      counts.update(value, (count) => count + 1, ifAbsent: () => 1);
    }
    return counts.values.any((count) => count >= 2);
  }

  int _min(int a, int b) => a < b ? a : b;
  int _max(int a, int b) => a > b ? a : b;
}

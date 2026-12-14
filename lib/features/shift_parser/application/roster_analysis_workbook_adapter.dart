import '../../excel_import/domain/worksheet_info.dart';
import '../../google_sheets/domain/sheet_color.dart';
import '../data/roster_analysis_api_client.dart';
import '../domain/a1_notation.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/normalized_cell.dart';
import '../domain/roster_region_candidate.dart';
import '../domain/roster_source_location.dart';
import '../domain/shift_parser_input.dart';
import 'monthly_roster_section_parser.dart';

/// Adapts server-extracted workbook evidence into the existing deterministic
/// parser input. It never assigns employees or writes canonical schedules.
class RosterAnalysisWorkbookAdapter {
  const RosterAnalysisWorkbookAdapter({
    this.sectionParser = const MonthlyRosterSectionParser(),
  });

  final MonthlyRosterSectionParser sectionParser;

  MonthlyRosterParseReport parse(RosterSourceAnalysis analysis) {
    if (!analysis.isWorkbook) {
      throw ArgumentError('Expected workbook source evidence.');
    }
    final rawSheets = analysis.evidence['sheets'];
    if (rawSheets is! List) {
      throw const FormatException('Workbook evidence has no worksheet list.');
    }
    final fingerprint = analysis.source['sha256']?.toString();
    if (fingerprint == null || fingerprint.isEmpty) {
      throw const FormatException('Workbook evidence has no source fingerprint.');
    }
    final filename = analysis.source['filename']?.toString() ?? 'workbook';
    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final regionCandidates = <RosterRegionCandidate>[];

    for (var sheetIndex = 0; sheetIndex < rawSheets.length; sheetIndex++) {
      final rawSheet = rawSheets[sheetIndex];
      if (rawSheet is! Map) {
        warnings.add('Worksheet index $sheetIndex has invalid metadata.');
        continue;
      }
      final sheet = rawSheet.map((key, value) => MapEntry(key.toString(), value));
      final title = sheet['sheet_name']?.toString() ?? 'Sheet ${sheetIndex + 1}';
      final rawCells = sheet['cells'];
      if (rawCells is! List) {
        warnings.add('$title: source cell list is missing.');
        continue;
      }

      final cells = <NormalizedCell>[];
      for (final rawCell in rawCells) {
        if (rawCell is! Map) continue;
        final cell = rawCell.map((key, value) => MapEntry(key.toString(), value));
        final rowIndex = cell['row_index'];
        final columnIndex = cell['column_index'];
        if (rowIndex is! int || columnIndex is! int || rowIndex < 0 || columnIndex < 0) {
          warnings.add('$title: invalid source cell coordinate.');
          continue;
        }
        final rawValue = cell['raw_value'];
        cells.add(
          NormalizedCell(
            sheetId: sheetIndex,
            sheetTitle: title,
            a1: cell['coordinate']?.toString() ??
                A1Notation.fromZeroBased(rowIndex: rowIndex, columnIndex: columnIndex),
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: rawValue?.toString(),
            rawValue: rawValue,
            formula: cell['data_type'] == 'f' ? rawValue?.toString() : null,
            sourceCellType: cell['data_type']?.toString(),
            backgroundColor: _sheetColor(cell['background_color_value']),
            isMerged: cell['is_merged'] == true,
            mergedAnchorA1: cell['merged_anchor_coordinate']?.toString(),
          ),
        );
      }

      final state = sheet['sheet_state']?.toString() ?? 'unknown';
      final visibility = switch (state) {
        'visible' => WorksheetVisibility.visible,
        'hidden' => WorksheetVisibility.hidden,
        'veryHidden' => WorksheetVisibility.veryHidden,
        _ => WorksheetVisibility.unknown,
      };
      final hiddenRows = sheet['hidden_row_indices'] is List
          ? (sheet['hidden_row_indices'] as List).whereType<int>().toList()
          : <int>[];
      final hiddenColumns = _expandHiddenColumnRanges(sheet['hidden_column_ranges']);
      if (visibility == WorksheetVisibility.unknown) {
        warnings.add('$title: worksheet visibility is unknown.');
      } else if (visibility != WorksheetVisibility.visible) {
        warnings.add('$title: worksheet is hidden in the source workbook.');
      }
      if (hiddenRows.isNotEmpty) {
        warnings.add('$title: hidden source rows: ${hiddenRows.map((index) => index + 1).join(', ')}');
      }
      if (hiddenColumns.isNotEmpty) {
        warnings.add('$title: hidden source columns: ${hiddenColumns.map(_columnLetters).join(', ')}');
      }

      final input = ShiftParserInput(
        spreadsheetId: '',
        spreadsheetTitle: filename,
        sheetId: sheetIndex,
        sheetTitle: title,
        timeZone: null,
        cells: List.unmodifiable(cells),
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      );
      final parsed = sectionParser.parse(input);
      sections.addAll(parsed.sections);
      regionCandidates.addAll(parsed.regionCandidates);
      warnings.addAll(parsed.warnings.map((warning) => '$title: $warning'));
      summaries.add(
        MonthlyRosterSheetScanSummary(
          sheetId: sheetIndex,
          title: title,
          hidden: visibility != WorksheetVisibility.visible,
          blockCount: parsed.sections.length,
          assignmentCount: parsed.assignments.length,
          warningCount: parsed.warnings.length,
          visibility: visibility,
          hiddenRowIndexes: hiddenRows,
          hiddenColumnIndexes: hiddenColumns,
        ),
      );
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: rawSheets.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: 'sha256:$fingerprint',
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }

  SheetColor? _sheetColor(Object? value) {
    if (value is! int) return null;
    return SheetColor(
      red: ((value >> 16) & 0xFF) / 255,
      green: ((value >> 8) & 0xFF) / 255,
      blue: (value & 0xFF) / 255,
      alpha: ((value >> 24) & 0xFF) / 255,
    );
  }

  List<int> _expandHiddenColumnRanges(Object? value) {
    if (value is! List) return const [];
    final indexes = <int>{};
    for (final rawRange in value) {
      final parts = rawRange.toString().split(':');
      if (parts.isEmpty || parts.length > 2) continue;
      final start = _columnNumber(parts.first);
      final end = _columnNumber(parts.length == 2 ? parts.last : parts.first);
      if (start == null || end == null || end < start || end - start > 16383) continue;
      for (var column = start; column <= end; column++) {
        indexes.add(column);
      }
    }
    return indexes.toList()..sort();
  }

  int? _columnNumber(String value) {
    final letters = value.trim().toUpperCase();
    if (letters.isEmpty || letters.length > 3) return null;
    var number = 0;
    for (final unit in letters.codeUnits) {
      if (unit < 65 || unit > 90) return null;
      number = number * 26 + unit - 64;
    }
    return number - 1;
  }

  String _columnLetters(int index) {
    var value = index + 1;
    final result = StringBuffer();
    while (value > 0) {
      final remainder = (value - 1) % 26;
      result.writeCharCode(65 + remainder);
      value = (value - 1) ~/ 26;
    }
    return result.toString().split('').reversed.join();
  }
}

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../excel_import/domain/worksheet_info.dart';
import '../../google_sheets/domain/grid_range.dart';
import '../../google_sheets/domain/spreadsheet_snapshot.dart';
import '../domain/a1_notation.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/normalized_cell.dart';
import '../domain/roster_region_candidate.dart';
import '../domain/shift_parser_input.dart';
import '../domain/roster_source_location.dart';
import 'monthly_roster_section_parser.dart';

/// Converts a read-only Google Sheets snapshot into source-bound Grid reports.
///
/// The adapter deliberately does not write to Google Sheets or Schedule.
/// Every worksheet is parsed independently while the original spreadsheet,
/// tab and A1 coordinates remain attached to the source cells.
class GoogleSheetsGridRosterAdapter {
  const GoogleSheetsGridRosterAdapter({
    this.sectionParser = const MonthlyRosterSectionParser(),
  });

  final MonthlyRosterSectionParser sectionParser;

  MonthlyRosterParseReport scan(SpreadsheetSnapshot snapshot) {
    final fingerprint = _fingerprint(snapshot);
    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final regionCandidates = <RosterRegionCandidate>[];

    for (final sheet in snapshot.sheets) {
      final mergedRangeEvidence = _mergedRangeEvidence(sheet.mergedRanges);
      try {
        final mergedRanges = sheet.mergedRanges;
        final input = ShiftParserInput(
          spreadsheetId: snapshot.spreadsheetId,
          spreadsheetTitle: snapshot.title,
          sheetId: sheet.sheetId,
          sheetTitle: sheet.title,
          timeZone: snapshot.timeZone,
          sourceLocationKind: RosterSourceLocationKind.originalGridCell,
          cells: [
            for (final cell in sheet.cells)
              NormalizedCell(
                sheetId: cell.sheetId,
                sheetTitle: sheet.title,
                a1: cell.a1,
                rowIndex: cell.rowIndex,
                columnIndex: cell.columnIndex,
                text: cell.normalizedText,
                rawValue: cell.rawValue,
                formula: cell.formula,
                backgroundColor: cell.backgroundColor,
                isMerged: cell.isMerged ||
                    mergedRanges.any(
                      (range) => range.contains(
                        rowIndex: cell.rowIndex,
                        columnIndex: cell.columnIndex,
                      ),
                    ),
                mergedAnchorA1: cell.mergedAnchorA1 ??
                    _mergedAnchor(
                      sheet: sheet,
                      rowIndex: cell.rowIndex,
                      columnIndex: cell.columnIndex,
                    ),
              ),
          ],
        );
        final report = sectionParser.parse(input);
        sections.addAll(report.sections);
        regionCandidates.addAll(report.regionCandidates);
        warnings.addAll(
          report.warnings.map((warning) => '${sheet.title}: $warning'),
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: sheet.sheetId,
            title: sheet.title,
            hidden: sheet.hidden,
            blockCount: report.sections.length,
            assignmentCount: report.assignments.length,
            warningCount: report.warnings.length,
            mergedRanges: mergedRangeEvidence,
          ),
        );
      } on Object catch (error) {
        warnings.add('อ่าน Worksheet "${sheet.title}" ไม่สำเร็จ: $error');
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: sheet.sheetId,
            title: sheet.title,
            hidden: sheet.hidden,
            blockCount: 0,
            assignmentCount: 0,
            warningCount: 1,
            mergedRanges: mergedRangeEvidence,
          ),
        );
      }
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: snapshot.sheets.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: fingerprint,
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }


  List<WorksheetMergedRangeInfo> _mergedRangeEvidence(
    Iterable<SheetGridRange> ranges,
  ) {
    return List.unmodifiable([
      for (final range in ranges)
        WorksheetMergedRangeInfo(
          rangeA1: '${A1Notation.fromZeroBased(
            rowIndex: range.startRowIndex,
            columnIndex: range.startColumnIndex,
          )}:${A1Notation.fromZeroBased(
            rowIndex: range.endRowIndex - 1,
            columnIndex: range.endColumnIndex - 1,
          )}',
          startRowIndex: range.startRowIndex,
          startColumnIndex: range.startColumnIndex,
          endRowIndex: range.endRowIndex - 1,
          endColumnIndex: range.endColumnIndex - 1,
        ),
    ]);
  }

  String _fingerprint(SpreadsheetSnapshot snapshot) {
    final canonical = <String, Object?>{
      'spreadsheetId': snapshot.spreadsheetId,
      'title': snapshot.title,
      'locale': snapshot.locale,
      'timeZone': snapshot.timeZone,
      'sheets': [
        for (final sheet in snapshot.sheets)
          {
            'sheetId': sheet.sheetId,
            'title': sheet.title,
            'rowCount': sheet.rowCount,
            'columnCount': sheet.columnCount,
            'hidden': sheet.hidden,
            'mergedRanges': [
              for (final range in sheet.mergedRanges)
                [
                  range.startRowIndex,
                  range.endRowIndex,
                  range.startColumnIndex,
                  range.endColumnIndex,
                ],
            ],
            'cells': [
              for (final cell in sheet.cells)
                [
                  cell.a1,
                  cell.rowIndex,
                  cell.columnIndex,
                  cell.formattedValue,
                  cell.rawValue,
                  cell.formula,
                  cell.numberFormatType,
                  cell.numberFormatPattern,
                  cell.isMerged,
                  cell.mergedAnchorA1,
                  cell.backgroundColor?.red,
                  cell.backgroundColor?.green,
                  cell.backgroundColor?.blue,
                  cell.backgroundColor?.alpha,
                ],
            ],
          },
      ],
    };
    return 'sha256:${sha256.convert(utf8.encode(jsonEncode(canonical)))}';
  }

  String? _mergedAnchor({
    required SpreadsheetSheetSnapshot sheet,
    required int rowIndex,
    required int columnIndex,
  }) {
    for (final range in sheet.mergedRanges) {
      if (range.contains(rowIndex: rowIndex, columnIndex: columnIndex)) {
        final anchor = sheet.cellAt(
          rowIndex: range.startRowIndex,
          columnIndex: range.startColumnIndex,
        );
        return anchor?.a1;
      }
    }
    return null;
  }
}

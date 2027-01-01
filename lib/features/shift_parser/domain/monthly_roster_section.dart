import '../../../models/shift.dart';
import 'normalized_cell.dart';
import 'roster_source_location.dart';
import 'roster_grid_axis_mapping.dart';
import 'shift_code_registry.dart';
import '../../excel_import/domain/worksheet_info.dart';
import '../../excel_import/domain/xlsx_embedded_media_asset.dart';
import 'roster_region_candidate.dart';

/// A resolved calendar date attached to its original spreadsheet column.
class MonthlyRosterDateColumn {
  const MonthlyRosterDateColumn({
    required this.columnIndex,
    required this.displayedDay,
    required this.date,
    this.rowIndex,
  });

  final int columnIndex;
  final int displayedDay;
  final DateTime date;
  final int? rowIndex;
}

/// A blocking date-grid issue that must be reviewed before calendar sync.
class MonthlyRosterDateAnomaly {
  const MonthlyRosterDateAnomaly({
    required this.code,
    required this.message,
    this.columnIndex,
    this.displayedDay,
    this.rowIndex,
  });

  final String code;
  final String message;
  final int? columnIndex;
  final int? displayedDay;
  final int? rowIndex;
}

/// A shift row discovered independently of the worker names in its cells.
class MonthlyRosterRow {
  const MonthlyRosterRow({
    required this.rowIndex,
    required this.label,
    this.columnIndex,
    this.codeLookup,
  });

  final int rowIndex;
  final int? columnIndex;
  final String label;
  final ShiftCodeLookup? codeLookup;
}

class MonthlyRosterSection {
  const MonthlyRosterSection({
    required this.title,
    required this.headerRowIndex,
    required this.assignments,
    this.rowLabels = const [],
    this.dateColumns = const [],
    this.rosterRows = const [],
    this.startDate,
    this.endDate,
    this.dateAnomalies = const [],
    this.sourceSpreadsheetId,
    this.sourceSheetId,
    this.sourceSheetTitle,
    this.sourcePageIndex,
    this.sourcePageFingerprint,
    this.sourceRegionId,
    this.sourceRegionStartRow,
    this.sourceRegionEndRow,
    this.sourceRegionStartColumn,
    this.sourceRegionEndColumn,
    this.sourceCells = const [],
    this.orientation = RosterGridOrientation.datesAcrossColumns,
    this.sourceLocationKind = RosterSourceLocationKind.unknown,
  });

  final String title;
  final int headerRowIndex;
  final List<MonthlyRosterAssignment> assignments;
  final List<String> rowLabels;
  final List<MonthlyRosterDateColumn> dateColumns;
  final List<MonthlyRosterRow> rosterRows;
  final DateTime? startDate;
  final DateTime? endDate;
  final List<MonthlyRosterDateAnomaly> dateAnomalies;
  final String? sourceSpreadsheetId;
  final int? sourceSheetId;
  final String? sourceSheetTitle;

  /// Zero-based page index for a PDF-derived source unit.
  final int? sourcePageIndex;

  /// Fingerprint of the rasterized page image, not the whole PDF.
  final String? sourcePageFingerprint;

  /// Region identity is set only after a reviewer accepts a discovered boundary.
  final String? sourceRegionId;
  final int? sourceRegionStartRow;
  final int? sourceRegionEndRow;
  final int? sourceRegionStartColumn;
  final int? sourceRegionEndColumn;

  /// Original normalized worksheet cells retained for source-bound correction.
  final List<NormalizedCell> sourceCells;
  final RosterGridOrientation orientation;

  /// Declares whether sourceCells are original coordinates or normalized sequence positions.
  final RosterSourceLocationKind sourceLocationKind;

  bool get hasBlockingDateAnomalies => dateAnomalies.isNotEmpty;
}

class MonthlyRosterAssignment {
  const MonthlyRosterAssignment({
    required this.sectionTitle,
    required this.rowLabel,
    required this.rowIndex,
    required this.workerName,
    required this.date,
    required this.sourceCell,
    this.backgroundColor,
    this.spreadsheetId,
    this.sheetId,
    this.sheetTitle,
    this.columnIndex,
    this.sourceLocation,
  });

  final String sectionTitle;
  final String rowLabel;
  final int rowIndex;
  final int? columnIndex;

  /// Explicitly classified source locator; null means the source location is unknown.
  final RosterSourceLocation? sourceLocation;
  final String workerName;
  final DateTime date;
  final String sourceCell;
  final String? backgroundColor;
  final String? spreadsheetId;
  final int? sheetId;
  final String? sheetTitle;

  String get sourceIdentityKey => spreadsheetId != null && sheetId != null
      ? '$spreadsheetId|$sheetId|${sourceCell.toUpperCase()}'
      : sourceCell.toUpperCase();

  /// Opens the exact Google Sheets tab and cell when stable source metadata
  /// is available. Local imports intentionally have no fabricated URL.
  String? get sourceUrl {
    final fileId = spreadsheetId;
    final tabId = sheetId;
    final cell = sourceCell.trim();
    if (fileId == null || fileId.isEmpty || tabId == null || cell.isEmpty) {
      return null;
    }
    return 'https://docs.google.com/spreadsheets/d/$fileId/edit'
        '#gid=$tabId&range=$cell';
  }
}

class MonthlyRosterSheetScanSummary {
  const MonthlyRosterSheetScanSummary({
    required this.sheetId,
    required this.title,
    required this.hidden,
    required this.blockCount,
    required this.assignmentCount,
    required this.warningCount,
    this.visibility = WorksheetVisibility.visible,
    this.hiddenRowIndexes = const [],
    this.hiddenColumnIndexes = const [],
    this.mergedRanges = const [],
  });

  final int sheetId;
  final String title;
  final bool hidden;
  final int blockCount;
  final int assignmentCount;
  final int warningCount;
  final WorksheetVisibility visibility;
  final List<int> hiddenRowIndexes;
  final List<int> hiddenColumnIndexes;

  /// Exact source merged ranges retained for review, even if sheet parsing fails.
  final List<WorksheetMergedRangeInfo> mergedRanges;
}

class MonthlyRosterParseReport {
  const MonthlyRosterParseReport({
    required this.sections,
    required this.warnings,
    this.sourceSheetCount = 0,
    this.sheetSummaries = const [],
    this.sourceFingerprint,
    this.sourceObservations = const [],
    this.imageProvenance,
    this.regionCandidates = const [],
    this.embeddedMediaAssets = const [],
    this.embeddedMediaEvidence = const [],
  });

  final List<MonthlyRosterSection> sections;
  final List<String> warnings;
  final int sourceSheetCount;
  final List<MonthlyRosterSheetScanSummary> sheetSummaries;
  final String? sourceFingerprint;

  /// OCR word/line geometry retained independently from parsed assignments.
  final List<RosterSourceObservation> sourceObservations;

  /// Original/cropped image lineage, independent of cropped-space OCR bounds.
  final RosterImageProvenance? imageProvenance;

  /// Conservative source-coordinate regions; candidates are never auto-accepted.
  final List<RosterRegionCandidate> regionCandidates;

  /// Transient validated image bytes available only during the review session.
  final List<XlsxEmbeddedMediaAsset> embeddedMediaAssets;

  /// Byte-free source/hash lineage retained for journal persistence.
  final List<XlsxEmbeddedMediaEvidence> embeddedMediaEvidence;

  List<MonthlyRosterDateAnomaly> get blockingDateAnomalies => [
    for (final section in sections) ...section.dateAnomalies,
  ];

  bool get hasBlockingDateAnomalies => blockingDateAnomalies.isNotEmpty;

  /// Builds a source-neutral monthly view when an imported source does not
  /// expose a recognizable table grid, such as a confirmed camera entry.
  factory MonthlyRosterParseReport.fromShifts(Iterable<Shift> shifts) {
    final source = shifts.where((shift) => !shift.generated).toList()
      ..sort((left, right) => left.start.compareTo(right.start));
    if (source.isEmpty) {
      return const MonthlyRosterParseReport(sections: [], warnings: []);
    }

    final grouped = <String, List<Shift>>{};
    for (final shift in source) {
      grouped.putIfAbsent(shift.sheetTitle.trim(), () => []).add(shift);
    }
    final sections = <MonthlyRosterSection>[];
    for (final entry in grouped.entries) {
      final rowIndexes = <String, int>{};
      final assignments = <MonthlyRosterAssignment>[];
      for (final shift in entry.value) {
        final rowLabel = shift.rowLabel.trim().isEmpty
            ? shift.code
            : shift.rowLabel.trim();
        final rowIndex = rowIndexes.putIfAbsent(
          rowLabel,
          () => rowIndexes.length,
        );
        assignments.add(
          MonthlyRosterAssignment(
            sectionTitle: entry.key.isEmpty ? 'ข้อมูลที่นำเข้า' : entry.key,
            rowLabel: rowLabel,
            rowIndex: rowIndex,
            workerName: shift.assignedName.trim(),
            date: DateTime(
              shift.start.year,
              shift.start.month,
              shift.start.day,
            ),
            sourceCell: shift.cell,
            backgroundColor: shift.sourceColorHex,
            spreadsheetId: shift.sourceSpreadsheetId,
            sheetId: shift.sourceSheetId,
            sheetTitle: shift.sheetTitle,
          ),
        );
      }
      sections.add(
        MonthlyRosterSection(
          title: entry.key.isEmpty ? 'ข้อมูลที่นำเข้า' : entry.key,
          headerRowIndex: 0,
          assignments: List.unmodifiable(assignments),
          dateColumns: const [],
          rosterRows: const [],
          startDate: assignments.first.date,
          endDate: assignments.last.date,
          sourceSpreadsheetId: assignments.first.spreadsheetId,
          sourceSheetId: assignments.first.sheetId,
          sourceSheetTitle: assignments.first.sheetTitle,
        ),
      );
    }
    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: const [],
    );
  }

  MonthlyRosterParseReport appendShift(Shift shift) {
    final imported = MonthlyRosterParseReport.fromShifts([shift]);
    return MonthlyRosterParseReport(
      sections: List.unmodifiable([...sections, ...imported.sections]),
      warnings: warnings,
      sourceFingerprint: sourceFingerprint,
      sourceObservations: sourceObservations,
      imageProvenance: imageProvenance,
      regionCandidates: regionCandidates,
      embeddedMediaAssets: embeddedMediaAssets,
      embeddedMediaEvidence: embeddedMediaEvidence,
    );
  }

  List<MonthlyRosterAssignment> get assignments => [
    for (final section in sections) ...section.assignments,
  ];

  List<({DateTime start, DateTime end})> get dateRanges {
    final unique = <String, ({DateTime start, DateTime end})>{};
    for (final section in sections) {
      final start = section.startDate;
      final end = section.endDate;
      if (start == null || end == null) continue;
      unique['${start.toIso8601String()}|${end.toIso8601String()}'] = (
        start: start,
        end: end,
      );
    }
    return unique.values.toList()
      ..sort((left, right) => left.start.compareTo(right.start));
  }

  MonthlyRosterParseReport filtered({
    String query = '',
    String? sectionTitle,
    bool Function(DateTime date)? includesDate,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    final filteredSections = <MonthlyRosterSection>[];
    final seenAssignments = <String>{};

    for (final section in sections) {
      if (sectionTitle != null && section.title != sectionTitle) continue;
      final sectionMatches = section.title.toLowerCase().contains(
        normalizedQuery,
      );
      final filteredAssignments = section.assignments
          .where(
            (assignment) =>
                !(assignment.rowLabel.contains('วันที่') &&
                    const {
                      'จ',
                      'อ',
                      'พ',
                      'พฤ',
                      'ศ',
                      'ส',
                      'อา',
                    }.contains(assignment.workerName.trim())),
          )
          .where((assignment) {
            if (includesDate != null && !includesDate(assignment.date)) {
              return false;
            }
            return normalizedQuery.isEmpty ||
                sectionMatches ||
                assignment.rowLabel.toLowerCase().contains(normalizedQuery) ||
                assignment.workerName.toLowerCase().contains(normalizedQuery) ||
                assignment.sourceCell.toLowerCase().contains(normalizedQuery) ||
                (assignment.sheetTitle ?? '').toLowerCase().contains(
                  normalizedQuery,
                ) ||
                (assignment.spreadsheetId ?? '').toLowerCase().contains(
                  normalizedQuery,
                ) ||
                (assignment.sheetId?.toString() ?? '').contains(
                  normalizedQuery,
                ) ||
                'row ${assignment.rowIndex + 1}'.contains(normalizedQuery);
          })
          .where((assignment) {
            final key =
                '${assignment.rowLabel.trim().toLowerCase()}|'
                '${assignment.workerName.trim().toLowerCase()}|'
                '${assignment.date.year}-${assignment.date.month}-${assignment.date.day}';
            return seenAssignments.add(key);
          })
          .toList(growable: false);
      var anomalousSectionInScope = false;
      if (section.hasBlockingDateAnomalies &&
          (normalizedQuery.isEmpty || sectionMatches)) {
        final start = section.startDate;
        final end = section.endDate;
        if (includesDate == null) {
          anomalousSectionInScope = true;
        } else if (start != null && end != null) {
          for (
            var date = DateTime(start.year, start.month, start.day);
            !date.isAfter(end);
            date = DateTime(date.year, date.month, date.day + 1)
          ) {
            if (includesDate(date)) {
              anomalousSectionInScope = true;
              break;
            }
          }
        }
      }
      if (filteredAssignments.isEmpty && !anomalousSectionInScope) continue;
      filteredSections.add(
        MonthlyRosterSection(
          title: section.title,
          headerRowIndex: section.headerRowIndex,
          orientation: section.orientation,
          sourceLocationKind: section.sourceLocationKind,
          assignments: List.unmodifiable(filteredAssignments),
          rowLabels: section.rowLabels,
          dateColumns: includesDate == null
              ? section.dateColumns
              : section.dateColumns
                    .where((column) => includesDate(column.date))
                    .toList(growable: false),
          rosterRows: section.rosterRows,
          startDate: section.startDate,
          endDate: section.endDate,
          dateAnomalies: section.dateAnomalies,
          sourceSpreadsheetId: section.sourceSpreadsheetId,
          sourceSheetId: section.sourceSheetId,
          sourceSheetTitle: section.sourceSheetTitle,
          sourcePageIndex: section.sourcePageIndex,
          sourcePageFingerprint: section.sourcePageFingerprint,
          sourceRegionId: section.sourceRegionId,
          sourceRegionStartRow: section.sourceRegionStartRow,
          sourceRegionEndRow: section.sourceRegionEndRow,
          sourceRegionStartColumn: section.sourceRegionStartColumn,
          sourceRegionEndColumn: section.sourceRegionEndColumn,
          sourceCells: section.sourceCells,
        ),
      );
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(filteredSections),
      warnings: warnings,
      sourceSheetCount: sourceSheetCount,
      sheetSummaries: sheetSummaries,
      sourceFingerprint: sourceFingerprint,
      sourceObservations: sourceObservations,
      imageProvenance: imageProvenance,
      regionCandidates: regionCandidates,
      embeddedMediaAssets: embeddedMediaAssets,
      embeddedMediaEvidence: embeddedMediaEvidence,
    );
  }
}

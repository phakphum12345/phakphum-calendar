import 'package:crypto/crypto.dart';

import '../../excel_import/domain/excel_row.dart';
import '../../excel_import/domain/import_file.dart';
import '../../excel_import/domain/workbook_info.dart';
import '../../excel_import/domain/worksheet_info.dart';
import '../data/roster_analysis_api_client.dart';
import '../../../models/shift.dart' show SheetSnapshot;
import '../domain/a1_notation.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/normalized_cell.dart';
import '../domain/roster_region_candidate.dart';
import '../domain/shift_parser_input.dart';
import '../domain/roster_source_location.dart';
import '../../google_sheets/domain/sheet_color.dart';
import 'monthly_roster_section_parser.dart';

typedef GridRosterWorksheetRowsReader =
    List<ExcelRow> Function(WorksheetInfo worksheet);

/// Converts local XLSX rows into the source-neutral parser input contract.
class GridRosterExcelInputAdapter {
  const GridRosterExcelInputAdapter();

  String sourceFingerprint(ImportFile file) =>
      'sha256:${sha256.convert(file.bytes)}';

  SheetColor? _sheetColor(int? value) {
    if (value == null) return null;
    return SheetColor(
      red: ((value >> 16) & 0xFF) / 255,
      green: ((value >> 8) & 0xFF) / 255,
      blue: (value & 0xFF) / 255,
      alpha: ((value >> 24) & 0xFF) / 255,
    );
  }

  ShiftParserInput toParserInput({
    required ImportFile file,
    required WorksheetInfo worksheet,
    required int worksheetIndex,
    required List<ExcelRow> rows,
    String? timeZone,
  }) {
    if (worksheetIndex < 0) {
      throw ArgumentError.value(worksheetIndex, 'worksheetIndex');
    }
    final cells = <NormalizedCell>[];
    for (final row in rows) {
      for (final cell in row.cells) {
        cells.add(
          NormalizedCell(
            sheetId: worksheetIndex,
            sheetTitle: worksheet.name,
            a1: A1Notation.fromZeroBased(
              rowIndex: cell.rowIndex,
              columnIndex: cell.columnIndex,
            ),
            rowIndex: cell.rowIndex,
            columnIndex: cell.columnIndex,
            text: cell.displayValue,
            rawValue: cell.value,
            formula: cell.formula,
            sourceCellType: cell.sourceCellType,
            backgroundColor: _sheetColor(cell.backgroundColorValue),
            isMerged: cell.isMerged,
            mergedAnchorA1: cell.mergedAnchorRowIndex == null ||
                    cell.mergedAnchorColumnIndex == null
                ? null
                : A1Notation.fromZeroBased(
                    rowIndex: cell.mergedAnchorRowIndex!,
                    columnIndex: cell.mergedAnchorColumnIndex!,
                  ),
          ),
        );
      }
    }
    return ShiftParserInput(
      // Local XLSX files do not have a Google spreadsheet ID. Keep this empty
      // so downstream sourceUrl helpers never fabricate a Google URL.
      spreadsheetId: '',
      spreadsheetTitle: file.name,
      sheetId: worksheetIndex,
      sheetTitle: worksheet.name,
      timeZone: timeZone,
      cells: List.unmodifiable(cells),
      sourceLocationKind: RosterSourceLocationKind.originalGridCell,
    );
  }
}


/// Converts recognized OCR text into the source-neutral cell contract used by
/// the shared roster section/context parser. Empty lines and delimited empty
/// fields are retained so later cells never slide into different coordinates.
class GridRosterOcrTextInputAdapter {
  const GridRosterOcrTextInputAdapter();

  ShiftParserInput toParserInput({
    required String recognizedText,
    required String sourceFileName,
    int sourceUnitIndex = 0,
    int? sourcePageIndex,
    String? sourcePageFingerprint,
  }) {
    if (sourceFileName.trim().isEmpty) {
      throw ArgumentError.value(sourceFileName, 'sourceFileName');
    }
    if (sourceUnitIndex < 0) {
      throw ArgumentError.value(sourceUnitIndex, 'sourceUnitIndex');
    }
    if (sourcePageIndex != null && sourcePageIndex < 0) {
      throw ArgumentError.value(sourcePageIndex, 'sourcePageIndex');
    }
    if ((sourcePageIndex == null) != (sourcePageFingerprint == null) ||
        (sourcePageIndex != null && sourcePageIndex != sourceUnitIndex)) {
      throw ArgumentError(
        'PDF page index and fingerprint must be paired and match the source unit.',
      );
    }
    if (sourcePageFingerprint != null && sourcePageFingerprint.trim().isEmpty) {
      throw ArgumentError.value(sourcePageFingerprint, 'sourcePageFingerprint');
    }

    final lines = recognizedText.split(RegExp(r'\r\n|\n|\r'));
    final cells = <NormalizedCell>[];
    for (var rowIndex = 0; rowIndex < lines.length; rowIndex++) {
      final line = lines[rowIndex];
      final List<String> values;
      if (line.trim().isEmpty) {
        values = const [''];
      } else if (line.contains('|')) {
        values = line.split('|');
      } else if (line.contains('\t')) {
        values = line.split('\t');
      } else if (RegExp(r'\s{2,}').hasMatch(line.trim())) {
        values = line.trim().split(RegExp(r'\s{2,}'));
      } else {
        values = [line];
      }

      for (var columnIndex = 0;
          columnIndex < values.length;
          columnIndex++) {
        final value = values[columnIndex].trim();
        cells.add(
          NormalizedCell(
            sheetId: sourceUnitIndex,
            sheetTitle: sourceFileName.trim(),
            a1: A1Notation.fromZeroBased(
              rowIndex: rowIndex,
              columnIndex: columnIndex,
            ),
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: value,
            rawValue: value,
            sourceCellType: 'ocr_text',
          ),
        );
      }
    }

    return ShiftParserInput(
      spreadsheetId: '',
      spreadsheetTitle: sourceFileName.trim(),
      sheetId: sourceUnitIndex,
      sheetTitle: sourceFileName.trim(),
      timeZone: null,
      cells: List.unmodifiable(cells),
      sourceLocationKind: RosterSourceLocationKind.ocrTextSequence,
      sourcePageIndex: sourcePageIndex,
      sourcePageFingerprint: sourcePageFingerprint,
    );
  }
}

/// Converts delimited-file snapshots into the same source-neutral parser input.
/// XLSX files should use [GridRosterExcelInputAdapter] so merge provenance is
/// retained by the Excel reader.
class GridRosterSnapshotInputAdapter {
  const GridRosterSnapshotInputAdapter();

  SheetColor? _sheetColor(int? value) {
    if (value == null) return null;
    return SheetColor(
      red: ((value >> 16) & 0xFF) / 255,
      green: ((value >> 8) & 0xFF) / 255,
      blue: (value & 0xFF) / 255,
      alpha: ((value >> 24) & 0xFF) / 255,
    );
  }

  ShiftParserInput toParserInput({
    required SheetSnapshot snapshot,
    required int worksheetIndex,
    required String spreadsheetTitle,
    String? timeZone,
  }) {
    if (worksheetIndex < 0) {
      throw ArgumentError.value(worksheetIndex, 'worksheetIndex');
    }
    final sheetId = snapshot.sheetId ?? worksheetIndex;
    final cells = <NormalizedCell>[];
    for (var rowIndex = 0; rowIndex < snapshot.rows.length; rowIndex++) {
      final row = snapshot.rows[rowIndex];
      for (var columnIndex = 0; columnIndex < row.length; columnIndex++) {
        final value = row[columnIndex];
        cells.add(
          NormalizedCell(
            sheetId: sheetId,
            sheetTitle: snapshot.title,
            a1: A1Notation.fromZeroBased(
              rowIndex: rowIndex,
              columnIndex: columnIndex,
            ),
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: value?.toString(),
            rawValue: value,
            backgroundColor: _sheetColor(
              snapshot.backgroundColorAt(rowIndex, columnIndex),
            ),
          ),
        );
      }
    }
    return ShiftParserInput(
      spreadsheetId: snapshot.spreadsheetId ?? '',
      spreadsheetTitle: spreadsheetTitle,
      sheetId: sheetId,
      sheetTitle: snapshot.title,
      timeZone: timeZone,
      cells: List.unmodifiable(cells),
      sourceLocationKind: RosterSourceLocationKind.generatedSequence,
    );
  }
}

/// Scans every worksheet in a selected local workbook independently.
///
/// A worksheet read failure is reported against that sheet and does not
/// prevent successfully read worksheets from being parsed. Local XLSX input
/// retains background colors and merged-cell anchor coordinates. Vertical
/// section parsing composes contiguous nested merged header levels from top
/// to bottom for interpretation, without rewriting source cells. Hidden
/// workbook metadata and formula text/cached values are retained as source
/// evidence; formulas without cached results never become assignment values.
/// Horizontal date-group semantics remain separately reviewed.
class GridRosterWorkbookScanner {
  const GridRosterWorkbookScanner({
    this.inputAdapter = const GridRosterExcelInputAdapter(),
    this.sectionParser = const MonthlyRosterSectionParser(),
  });

  final GridRosterExcelInputAdapter inputAdapter;
  final MonthlyRosterSectionParser sectionParser;

  /// Parses source-preserving workbook evidence returned by Laravel/Python.
  /// The server extracts cells only; the existing deterministic roster parser
  /// remains the sole semantic interpreter and the existing review/commit
  /// workflow remains the only path to canonical Schedule writes.
  MonthlyRosterParseReport scanSourceAnalysis(RosterSourceAnalysis analysis) {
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
        warnings.add('Worksheet ลำดับ ${sheetIndex + 1} มีข้อมูล metadata ไม่ถูกต้อง');
        continue;
      }
      final sheet = rawSheet.map((key, value) => MapEntry(key.toString(), value));
      final title = sheet['sheet_name']?.toString() ?? 'Sheet ${sheetIndex + 1}';
      final rawCells = sheet['cells'];
      if (rawCells is! List) {
        warnings.add('$title: ไม่พบรายการเซลล์ต้นฉบับ');
        continue;
      }

      final cells = <NormalizedCell>[];
      for (final rawCell in rawCells) {
        if (rawCell is! Map) continue;
        final cell = rawCell.map((key, value) => MapEntry(key.toString(), value));
        final rowIndex = cell['row_index'];
        final columnIndex = cell['column_index'];
        if (rowIndex is! int || columnIndex is! int || rowIndex < 0 || columnIndex < 0) {
          warnings.add('$title: พบพิกัดเซลล์ต้นฉบับที่ไม่ถูกต้อง');
          continue;
        }
        final rawValue = cell['raw_value'];
        final formula = cell['data_type'] == 'f' ? rawValue?.toString() : null;
        cells.add(
          NormalizedCell(
            sheetId: sheetIndex,
            sheetTitle: title,
            a1: cell['coordinate']?.toString() ??
                A1Notation.fromZeroBased(
                  rowIndex: rowIndex,
                  columnIndex: columnIndex,
                ),
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: rawValue?.toString(),
            rawValue: rawValue,
            formula: formula,
            sourceCellType: cell['data_type']?.toString(),
            isMerged: cell['is_merged'] == true,
            mergedAnchorA1: cell['merged_anchor_coordinate']?.toString(),
          ),
        );
      }

      final sheetState = sheet['sheet_state']?.toString() ?? 'unknown';
      final visibility = switch (sheetState) {
        'visible' => WorksheetVisibility.visible,
        'hidden' => WorksheetVisibility.hidden,
        'veryHidden' => WorksheetVisibility.veryHidden,
        _ => WorksheetVisibility.unknown,
      };
      final hiddenRows = (sheet['hidden_row_indices'] is List)
          ? (sheet['hidden_row_indices'] as List).whereType<int>().toList()
          : <int>[];
      final hiddenColumns = _expandHiddenColumnRanges(sheet['hidden_column_ranges']);
      if (visibility == WorksheetVisibility.unknown) {
        warnings.add('$title: ไม่สามารถยืนยันสถานะการซ่อน Worksheet จากต้นฉบับได้');
      } else if (visibility != WorksheetVisibility.visible) {
        warnings.add('$title: Worksheet ถูกซ่อนใน Workbook แต่ยังคงนำมาแสดงเพื่อตรวจสอบ');
      }
      if (hiddenRows.isNotEmpty) {
        warnings.add('$title: มีแถวซ่อนอยู่ ${hiddenRows.map((index) => index + 1).join(', ')}');
      }
      if (hiddenColumns.isNotEmpty) {
        warnings.add('$title: มีคอลัมน์ซ่อนอยู่ ${hiddenColumns.map((index) => A1Notation.fromZeroBased(rowIndex: 0, columnIndex: index).replaceAll(RegExp(r'\\d'), '')).join(', ')}');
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
    if (!RegExp(r'^[A-Z]{1,3}    required List<SheetSnapshot> snapshots,
    required String spreadsheetTitle,
    required String sourceFingerprint,
    String? timeZone,
    GridRosterSnapshotInputAdapter snapshotAdapter =
        const GridRosterSnapshotInputAdapter(),
  }) {
    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final regionCandidates = <RosterRegionCandidate>[];
    for (var index = 0; index < snapshots.length; index++) {
      final snapshot = snapshots[index];
      try {
        final input = snapshotAdapter.toParserInput(
          snapshot: snapshot,
          worksheetIndex: index,
          spreadsheetTitle: spreadsheetTitle,
          timeZone: timeZone,
        );
        final report = sectionParser.parse(input);
        sections.addAll(report.sections);
        regionCandidates.addAll(report.regionCandidates);
        warnings.addAll(
          report.warnings.map((warning) => '${snapshot.title}: $warning'),
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: snapshot.sheetId ?? index,
            title: snapshot.title,
            hidden: snapshot.hidden,
            blockCount: report.sections.length,
            assignmentCount: report.assignments.length,
            warningCount: report.warnings.length,
            visibility: snapshot.hidden
                ? WorksheetVisibility.hidden
                : WorksheetVisibility.visible,
          ),
        );
      } on Object catch (error) {
        warnings.add(
          'อ่าน Worksheet "${snapshot.title}" ไม่สำเร็จ: $error',
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: snapshot.sheetId ?? index,
            title: snapshot.title,
            hidden: snapshot.hidden,
            blockCount: 0,
            assignmentCount: 0,
            warningCount: 1,
          ),
        );
      }
    }
    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: snapshots.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: sourceFingerprint,
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }

  MonthlyRosterParseReport scan({
    required WorkbookInfo workbook,
    required GridRosterWorksheetRowsReader readWorksheet,
  }) {
    final fingerprint = inputAdapter.sourceFingerprint(workbook.file);
    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[...workbook.metadataWarnings];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final regionCandidates = <RosterRegionCandidate>[];

    for (var index = 0; index < workbook.worksheets.length; index++) {
      final worksheet = workbook.worksheets[index];
      final metadataWarnings = <String>[];
      if (worksheet.visibility == WorksheetVisibility.unknown) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" ไม่สามารถยืนยันสถานะการซ่อนจากต้นฉบับได้',
        );
      } else if (worksheet.isHidden) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" ถูกซ่อนใน Workbook; '
          'ระบบยังคงอ่านข้อมูลและแสดงให้ตรวจสอบ',
        );
      }
      if (worksheet.hiddenRowIndexes.isNotEmpty) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" มีแถวซ่อนอยู่: '
          '${worksheet.hiddenRowIndexes.map((index) => index + 1).join(', ')}',
        );
      }
      if (worksheet.hiddenColumnIndexes.isNotEmpty) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" มีคอลัมน์ซ่อนอยู่: '
          '${worksheet.hiddenColumnIndexes.map((index) => index + 1).join(', ')}',
        );
      }
      warnings.addAll(metadataWarnings);
      try {
        final rows = readWorksheet(worksheet);
        final input = inputAdapter.toParserInput(
          file: workbook.file,
          worksheet: worksheet,
          worksheetIndex: index,
          rows: rows,
        );
        final report = sectionParser.parse(input);
        sections.addAll(report.sections);
        regionCandidates.addAll(report.regionCandidates);
        warnings.addAll(
          report.warnings.map((warning) => '${worksheet.name}: $warning'),
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: index,
            title: worksheet.name,
            hidden: worksheet.isHidden,
            blockCount: report.sections.length,
            assignmentCount: report.assignments.length,
            warningCount: report.warnings.length + metadataWarnings.length,
            visibility: worksheet.visibility,
            hiddenRowIndexes: worksheet.hiddenRowIndexes,
            hiddenColumnIndexes: worksheet.hiddenColumnIndexes,
          ),
        );
      } on Object catch (error) {
        final message = 'อ่าน Worksheet "${worksheet.name}" ไม่สำเร็จ: $error';
        warnings.add(message);
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: index,
            title: worksheet.name,
            hidden: worksheet.isHidden,
            blockCount: 0,
            assignmentCount: 0,
            warningCount: 1 + metadataWarnings.length,
            visibility: worksheet.visibility,
            hiddenRowIndexes: worksheet.hiddenRowIndexes,
            hiddenColumnIndexes: worksheet.hiddenColumnIndexes,
          ),
        );
      }
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: workbook.worksheets.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: fingerprint,
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }
}
).hasMatch(letters)) return null;
    var number = 0;
    for (final unit in letters.codeUnits) {
      number = number * 26 + unit - 64;
    }
    return number - 1;
  }

  MonthlyRosterParseReport scanSnapshots({
    required List<SheetSnapshot> snapshots,
    required String spreadsheetTitle,
    required String sourceFingerprint,
    String? timeZone,
    GridRosterSnapshotInputAdapter snapshotAdapter =
        const GridRosterSnapshotInputAdapter(),
  }) {
    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final regionCandidates = <RosterRegionCandidate>[];
    for (var index = 0; index < snapshots.length; index++) {
      final snapshot = snapshots[index];
      try {
        final input = snapshotAdapter.toParserInput(
          snapshot: snapshot,
          worksheetIndex: index,
          spreadsheetTitle: spreadsheetTitle,
          timeZone: timeZone,
        );
        final report = sectionParser.parse(input);
        sections.addAll(report.sections);
        regionCandidates.addAll(report.regionCandidates);
        warnings.addAll(
          report.warnings.map((warning) => '${snapshot.title}: $warning'),
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: snapshot.sheetId ?? index,
            title: snapshot.title,
            hidden: snapshot.hidden,
            blockCount: report.sections.length,
            assignmentCount: report.assignments.length,
            warningCount: report.warnings.length,
            visibility: snapshot.hidden
                ? WorksheetVisibility.hidden
                : WorksheetVisibility.visible,
          ),
        );
      } on Object catch (error) {
        warnings.add(
          'อ่าน Worksheet "${snapshot.title}" ไม่สำเร็จ: $error',
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: snapshot.sheetId ?? index,
            title: snapshot.title,
            hidden: snapshot.hidden,
            blockCount: 0,
            assignmentCount: 0,
            warningCount: 1,
          ),
        );
      }
    }
    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: snapshots.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: sourceFingerprint,
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }

  MonthlyRosterParseReport scan({
    required WorkbookInfo workbook,
    required GridRosterWorksheetRowsReader readWorksheet,
  }) {
    final fingerprint = inputAdapter.sourceFingerprint(workbook.file);
    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[...workbook.metadataWarnings];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final regionCandidates = <RosterRegionCandidate>[];

    for (var index = 0; index < workbook.worksheets.length; index++) {
      final worksheet = workbook.worksheets[index];
      final metadataWarnings = <String>[];
      if (worksheet.visibility == WorksheetVisibility.unknown) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" ไม่สามารถยืนยันสถานะการซ่อนจากต้นฉบับได้',
        );
      } else if (worksheet.isHidden) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" ถูกซ่อนใน Workbook; '
          'ระบบยังคงอ่านข้อมูลและแสดงให้ตรวจสอบ',
        );
      }
      if (worksheet.hiddenRowIndexes.isNotEmpty) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" มีแถวซ่อนอยู่: '
          '${worksheet.hiddenRowIndexes.map((index) => index + 1).join(', ')}',
        );
      }
      if (worksheet.hiddenColumnIndexes.isNotEmpty) {
        metadataWarnings.add(
          'Worksheet "${worksheet.name}" มีคอลัมน์ซ่อนอยู่: '
          '${worksheet.hiddenColumnIndexes.map((index) => index + 1).join(', ')}',
        );
      }
      warnings.addAll(metadataWarnings);
      try {
        final rows = readWorksheet(worksheet);
        final input = inputAdapter.toParserInput(
          file: workbook.file,
          worksheet: worksheet,
          worksheetIndex: index,
          rows: rows,
        );
        final report = sectionParser.parse(input);
        sections.addAll(report.sections);
        regionCandidates.addAll(report.regionCandidates);
        warnings.addAll(
          report.warnings.map((warning) => '${worksheet.name}: $warning'),
        );
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: index,
            title: worksheet.name,
            hidden: worksheet.isHidden,
            blockCount: report.sections.length,
            assignmentCount: report.assignments.length,
            warningCount: report.warnings.length + metadataWarnings.length,
            visibility: worksheet.visibility,
            hiddenRowIndexes: worksheet.hiddenRowIndexes,
            hiddenColumnIndexes: worksheet.hiddenColumnIndexes,
          ),
        );
      } on Object catch (error) {
        final message = 'อ่าน Worksheet "${worksheet.name}" ไม่สำเร็จ: $error';
        warnings.add(message);
        summaries.add(
          MonthlyRosterSheetScanSummary(
            sheetId: index,
            title: worksheet.name,
            hidden: worksheet.isHidden,
            blockCount: 0,
            assignmentCount: 0,
            warningCount: 1 + metadataWarnings.length,
            visibility: worksheet.visibility,
            hiddenRowIndexes: worksheet.hiddenRowIndexes,
            hiddenColumnIndexes: worksheet.hiddenColumnIndexes,
          ),
        );
      }
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: workbook.worksheets.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: fingerprint,
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }
}

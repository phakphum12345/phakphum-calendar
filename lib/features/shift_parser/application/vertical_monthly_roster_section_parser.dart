import '../domain/a1_notation.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/normalized_cell.dart';
import '../domain/roster_grid_axis_mapping.dart';
import '../domain/roster_source_location.dart';
import 'roster_region_discovery.dart';
import '../domain/shift_parser_input.dart';
import '../domain/thai_roster_period_parser.dart';
import '../domain/shift_code_registry.dart';

/// Discovers date-down / assignment-across tables without transposing the
/// worksheet. Detection is performed independently for each date-axis column.
class VerticalMonthlyRosterSectionParser {
  const VerticalMonthlyRosterSectionParser({
    this.periodParser = const ThaiRosterPeriodParser(),
    this.shiftCodeRegistry,
  });

  final ThaiRosterPeriodParser periodParser;
  final ShiftCodeRegistry? shiftCodeRegistry;

  MonthlyRosterParseReport parse(
    ShiftParserInput input, {
    bool populateAssignments = true,
  }) {
    final regionCandidates = const RosterRegionDiscovery().discover(input);
    final byColumn = <int, List<NormalizedCell>>{};
    final byCoordinate = <(int, int), NormalizedCell>{};
    final byA1 = <String, NormalizedCell>{};
    for (final cell in input.cells) {
      byColumn.putIfAbsent(cell.columnIndex, () => []).add(cell);
      byCoordinate[(cell.rowIndex, cell.columnIndex)] = cell;
      if (cell.a1.trim().isNotEmpty) byA1[cell.a1] = cell;
    }
    for (final cells in byColumn.values) {
      cells.sort((a, b) => a.rowIndex.compareTo(b.rowIndex));
    }

    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[];
    // Seven or more date cells are strong structural evidence. Shorter
    // vertical ranges are also valid, but require an explicit date-axis label
    // or a period heading in the worksheet; a month-like sheet tab alone is
    // not enough to reinterpret a short numeric ID column as calendar dates.
    final dateAxisColumns = <int>{};
    for (final entry in byColumn.entries) {
      final dateCells = entry.value.where(_isDateCell).toList(growable: false);
      if (dateCells.length >= 7) {
        dateAxisColumns.add(entry.key);
        continue;
      }
      if (dateCells.length < 2) continue;
      final firstDateRow = dateCells.first.rowIndex;
      final periodEvidence = _periodEvidence(
        input: input,
        cells: input.cells,
        firstDateRow: firstDateRow,
        dateColumn: entry.key,
      );
      final hasLocalPeriod =
          periodEvidence != null && periodEvidence.rowIndex >= 0;
      if (hasLocalPeriod ||
          _hasDateAxisLabel(input.cells, entry.key, firstDateRow)) {
        dateAxisColumns.add(entry.key);
      }
    }

    for (final entry in byColumn.entries) {
      if (!dateAxisColumns.contains(entry.key)) continue;
      final dateCells = entry.value.where(_isDateCell).toList(growable: false);
      if (dateCells.length < 2) continue;

      // Separate stacked tables when a period heading occurs between date runs.
      final runs = <List<NormalizedCell>>[];
      var run = <NormalizedCell>[];
      for (final cell in dateCells) {
        final hasPeriodHeadingBetween = run.isNotEmpty && input.cells.any(
          (candidate) =>
              candidate.rowIndex > run.last.rowIndex &&
              candidate.rowIndex < cell.rowIndex &&
              _isPeriodEvidence(candidate.text ?? ''),
        );
        if (run.isNotEmpty &&
            (cell.rowIndex - run.last.rowIndex > 2 ||
                hasPeriodHeadingBetween)) {
          if (run.length >= 2) runs.add(run);
          run = <NormalizedCell>[];
        }
        run.add(cell);
      }
      if (run.length >= 2) runs.add(run);

      for (final axisCells in runs) {
        final firstRow = axisCells.first.rowIndex;
        final periodEvidence = _periodEvidence(
          input: input,
          cells: input.cells,
          firstDateRow: firstRow,
          dateColumn: entry.key,
        );
        final headerRow = _findHeaderRow(
          cells: input.cells,
          firstDateRow: firstRow,
          dateColumn: entry.key,
          minimumRow: 0,
        );
        final hasAssignmentShape = input.cells
            .where(
              (cell) =>
                  cell.rowIndex == headerRow &&
                  cell.columnIndex != entry.key &&
                  (_headerText(cell, byA1)?.isNotEmpty ?? false) &&
                  !_isDateCell(cell) &&
                  !_isPeriodEvidence(_headerText(cell, byA1) ?? ''),
            )
            .any(
              (headerCell) => axisCells.any((dateCell) {
                final value =
                    byCoordinate[(dateCell.rowIndex, headerCell.columnIndex)]
                        ?.text;
                return value?.trim().isNotEmpty ?? false;
              }),
            );
        if (!hasAssignmentShape) continue;

        final explicitDates = axisCells
            .map(_explicitDate)
            .whereType<DateTime>()
            .toList(growable: false);
        final inferredPeriod = explicitDates.length == axisCells.length
            ? _periodFromExplicitDates(explicitDates)
            : null;
        final period = periodEvidence?.period ?? inferredPeriod;
        if (period == null) {
          warnings.add(
            'พบแกนวันที่แนวตั้งที่คอลัมน์ ${entry.key + 1} '
            'แต่ไม่พบช่วงวันที่ที่ยืนยันได้ใกล้แถว ${firstRow + 1}; '
            'ข้ามส่วนนี้โดยไม่เดาเดือนหรือปี',
          );
          continue;
        }
        final sectionTitle = periodEvidence?.title ??
            '${_formatDate(period.start)} - ${_formatDate(period.end)}';

        final resolvedDates = <int, DateTime>{};
        final anomalies = <MonthlyRosterDateAnomaly>[];
        final monthMismatch = periodParser.monthRangeMismatch(
          sectionTitle,
          period,
        );
        if (monthMismatch != null) {
          final headingCells = input.cells
              .where(
                (cell) =>
                    cell.rowIndex == periodEvidence?.rowIndex &&
                    cell.text?.trim() == sectionTitle.trim(),
              )
              .toList(growable: false);
          final headingCell =
              headingCells.length == 1 ? headingCells.single : null;
          anomalies.add(
            MonthlyRosterDateAnomaly(
              code: 'heading_month_mismatch',
              rowIndex: headingCell?.rowIndex,
              columnIndex: headingCell?.columnIndex,
              message: 'ชื่อเดือนในหัวข้อระบุ '
                  '${monthMismatch.startMonthLabel}-'
                  '${monthMismatch.endMonthLabel} '
                  'แต่ช่วงวันที่ที่ระบุชัดเจนคือ '
                  '${period.start.month}/${period.start.year} '
                  'ถึง ${period.end.month}/${period.end.year}; '
                  'คงช่วงวันที่จากต้นฉบับและต้องให้ผู้ตรวจสอบยืนยัน',
            ),
          );
        }
        var cursor = DateTime(
          period.start.year,
          period.start.month,
          period.start.day,
        );
        int? previousDisplayedDay;
        DateTime? previousResolvedDate;

        for (final cell in axisCells) {
          final explicitDate = _explicitDate(cell);
          final day = _day(cell) ?? explicitDate?.day;
          if (day == null) continue;
          final candidate = explicitDate ??
              _resolveNextDate(
                day: day,
                cursor: cursor,
                start: period.start,
                end: period.end,
              );
          final resolved = candidate != null &&
                  !candidate.isBefore(period.start) &&
                  !candidate.isAfter(period.end)
              ? candidate
              : null;

          if (resolved == null) {
            final isSingleMonth =
                period.start.year == period.end.year &&
                period.start.month == period.end.month;
            final anomalyCode = previousDisplayedDay == day
                ? 'duplicate_date'
                : isSingleMonth &&
                      previousDisplayedDay != null &&
                      day < previousDisplayedDay
                ? 'out_of_order'
                : 'unresolved_date';
            anomalies.add(
              MonthlyRosterDateAnomaly(
                code: anomalyCode,
                columnIndex: cell.columnIndex,
                rowIndex: cell.rowIndex,
                displayedDay: day,
                message: anomalyCode == 'duplicate_date'
                    ? 'พบวันที่ $day ซ้ำที่ ${_cellReference(cell)}'
                    : anomalyCode == 'out_of_order'
                    ? 'วันที่ $day ที่ ${_cellReference(cell)} ไม่เรียงตามปฏิทิน'
                    : 'ไม่สามารถจับคู่วันที่ $day ที่ ${_cellReference(cell)} '
                        'กับช่วงวันที่ที่ระบุได้',
              ),
            );
            previousDisplayedDay = day;
            continue;
          }

          if (previousResolvedDate != null &&
              resolved.isAtSameMomentAs(previousResolvedDate)) {
            anomalies.add(
              MonthlyRosterDateAnomaly(
                code: 'duplicate_date',
                columnIndex: cell.columnIndex,
                rowIndex: cell.rowIndex,
                displayedDay: day,
                message: 'พบวันที่ ${_formatDate(resolved)} ซ้ำที่ ${_cellReference(cell)}',
              ),
            );
          } else if (previousResolvedDate != null &&
              resolved.isBefore(previousResolvedDate)) {
            anomalies.add(
              MonthlyRosterDateAnomaly(
                code: 'out_of_order',
                columnIndex: cell.columnIndex,
                rowIndex: cell.rowIndex,
                displayedDay: day,
                message:
                    'วันที่ ${_formatDate(resolved)} ที่ ${_cellReference(cell)} ไม่เรียงตามปฏิทิน',
              ),
            );
          }
          resolvedDates[cell.rowIndex] = resolved;
          if (!resolved.isBefore(cursor)) {
            cursor = DateTime(resolved.year, resolved.month, resolved.day + 1);
          }
          previousDisplayedDay = day;
          previousResolvedDate = resolved;
        }

        final expectedDayCount = DateTime.utc(
          period.end.year,
          period.end.month,
          period.end.day,
        ).difference(
          DateTime.utc(period.start.year, period.start.month, period.start.day),
        ).inDays + 1;
        if (axisCells.length >= (expectedDayCount * 0.9).ceil() &&
            resolvedDates.isNotEmpty) {
          final orderedDates = resolvedDates.entries.toList()
            ..sort((left, right) => left.value.compareTo(right.value));
          final missing = <String>[];
          final firstResolved = orderedDates.first.value;
          final lastResolved = orderedDates.last.value;
          for (
            var date = DateTime(
              period.start.year,
              period.start.month,
              period.start.day,
            );
            date.isBefore(firstResolved);
            date = DateTime(date.year, date.month, date.day + 1)
          ) {
            missing.add(_isoDate(date));
          }
          for (var index = 1; index < orderedDates.length; index++) {
            final previous = orderedDates[index - 1].value;
            final current = orderedDates[index].value;
            final gap = DateTime.utc(
              current.year,
              current.month,
              current.day,
            ).difference(
              DateTime.utc(previous.year, previous.month, previous.day),
            ).inDays;
            for (var offset = 1; offset < gap; offset++) {
              missing.add(_isoDate(DateTime(
                previous.year,
                previous.month,
                previous.day + offset,
              )));
            }
          }
          for (
            var date = DateTime(
              lastResolved.year,
              lastResolved.month,
              lastResolved.day + 1,
            );
            !date.isAfter(period.end);
            date = DateTime(date.year, date.month, date.day + 1)
          ) {
            missing.add(_isoDate(date));
          }
          if (missing.isNotEmpty) {
            anomalies.add(
              MonthlyRosterDateAnomaly(
                code: 'missing_dates',
                columnIndex: entry.key,
                rowIndex: orderedDates.last.key,
                message: 'แกนวันที่แนวตั้งขาดวันที่ ${missing.join(', ')}',
              ),
            );
          }
        }

        final nextDateAxis = dateAxisColumns
            .where((column) => column > entry.key)
            .fold<int?>(
              null,
              (current, column) =>
                  current == null || column < current ? column : current,
            );
        final previousDateAxis = dateAxisColumns
            .where((column) => column < entry.key)
            .fold<int?>(
              null,
              (current, column) =>
                  current == null || column > current ? column : current,
            );
        final rightLabels = <int, String>{};
        final leftLabels = <int, String>{};
        for (final cell in input.cells.where(
          (cell) => cell.rowIndex == headerRow,
        )) {
          final label = _headerPathText(
            cell: cell,
            headerRow: headerRow,
            cellsByCoordinate: byCoordinate,
            cellsByA1: byA1,
          ) ?? '';
          if (label.isEmpty ||
              _isDateCell(cell) ||
              _isPeriodEvidence(label)) {
            continue;
          }
          final hasData = axisCells.any((dateCell) {
            final value =
                byCoordinate[(dateCell.rowIndex, cell.columnIndex)]?.text;
            return value?.trim().isNotEmpty ?? false;
          });
          if (!hasData) continue;
          if (cell.columnIndex > entry.key &&
              (nextDateAxis == null || cell.columnIndex < nextDateAxis)) {
            rightLabels[cell.columnIndex] = label;
          } else if (cell.columnIndex < entry.key &&
              (previousDateAxis == null ||
                  cell.columnIndex > previousDateAxis)) {
            leftLabels[cell.columnIndex] = label;
          }
        }

        final rightDistance = rightLabels.isEmpty
            ? null
            : rightLabels.keys.reduce((a, b) => a < b ? a : b) - entry.key;
        final leftDistance = leftLabels.isEmpty
            ? null
            : entry.key - leftLabels.keys.reduce((a, b) => a > b ? a : b);
        final labelsByColumn = <int, String>{};
        if (rightDistance != null &&
            leftDistance != null &&
            rightDistance == leftDistance) {
          warnings.add(
            'ไม่สามารถระบุด้านของหัวคอลัมน์งานสำหรับแกนวันที่ '
            '${entry.key + 1} ได้อย่างมั่นใจ; ต้องให้ผู้ตรวจเลือกแนวแกน',
          );
          continue;
        }
        if (rightDistance != null &&
            (leftDistance == null || rightDistance < leftDistance)) {
          labelsByColumn.addAll(rightLabels);
        } else if (leftDistance != null) {
          labelsByColumn.addAll(leftLabels);
        }
        if (labelsByColumn.isEmpty) {
          warnings.add(
            'พบแกนวันที่แนวตั้งที่คอลัมน์ ${entry.key + 1} '
            'แต่ไม่พบหัวคอลัมน์งานที่จับคู่กับข้อมูลได้',
          );
          continue;
        }

        final headerPathStartRow = _headerPathStartRow(
          headerRow: headerRow,
          assignmentColumns: labelsByColumn.keys,
          cellsByCoordinate: byCoordinate,
          cellsByA1: byA1,
        );
        final sourceStartRow = periodEvidence != null &&
                periodEvidence.rowIndex >= 0 &&
                periodEvidence.rowIndex < headerPathStartRow
            ? periodEvidence.rowIndex
            : headerPathStartRow;
        final rosterRows = <MonthlyRosterRow>[
          for (final entry in labelsByColumn.entries)
            MonthlyRosterRow(
              rowIndex: firstRow,
              columnIndex: entry.key,
              label: entry.value,
              codeLookup: shiftCodeRegistry?.lookup(entry.value),
            ),
        ];
        final assignments = <MonthlyRosterAssignment>[];
        final dateColumns = <MonthlyRosterDateColumn>[];
        for (final dateCell in axisCells) {
          final date = resolvedDates[dateCell.rowIndex];
          if (date == null) continue;
          dateColumns.add(
            MonthlyRosterDateColumn(
              columnIndex: entry.key,
              rowIndex: dateCell.rowIndex,
              displayedDay: date.day,
              date: date,
            ),
          );
          if (!populateAssignments) continue;
          for (final labelEntry in labelsByColumn.entries) {
            final workerCell =
                byCoordinate[(dateCell.rowIndex, labelEntry.key)];
            final worker = workerCell?.text?.trim() ?? '';
            if (worker.isEmpty) continue;
            final sourceReference = _sourceCellReference(
              input,
              rowIndex: dateCell.rowIndex,
              columnIndex: labelEntry.key,
            );
            assignments.add(
              MonthlyRosterAssignment(
                sectionTitle: sectionTitle,
                rowLabel: labelEntry.value,
                rowIndex: dateCell.rowIndex,
                columnIndex: labelEntry.key,
                workerName: worker,
                date: date,
                sourceCell: sourceReference,
                sourceLocation: _sourceLocation(
                  input,
                  reference: sourceReference,
                  rowIndex: dateCell.rowIndex,
                  columnIndex: labelEntry.key,
                ),
                backgroundColor: workerCell?.backgroundColor?.hex,
                spreadsheetId: input.spreadsheetId,
                sheetId: input.sheetId,
                sheetTitle: input.sheetTitle,
              ),
            );
          }
        }

        if (dateColumns.isEmpty) {
          warnings.add(
            'พบตารางแนวตั้ง "$sectionTitle" แต่ไม่มีวันที่ที่จับคู่ได้',
          );
          continue;
        }
        sections.add(
          MonthlyRosterSection(
            title: sectionTitle,
            headerRowIndex: firstRow,
            orientation: RosterGridOrientation.datesDownRows,
            sourceLocationKind: input.sourceLocationKind,
            assignments: List.unmodifiable(assignments),
            rowLabels: List.unmodifiable(rosterRows.map((row) => row.label)),
            dateColumns: List.unmodifiable(dateColumns),
            rosterRows: List.unmodifiable(rosterRows),
            startDate: period.start,
            endDate: period.end,
            dateAnomalies: List.unmodifiable(anomalies),
            sourceSpreadsheetId: input.spreadsheetId,
            sourceSheetId: input.sheetId,
            sourceSheetTitle: input.sheetTitle,
            sourcePageIndex: input.sourcePageIndex,
            sourcePageFingerprint: input.sourcePageFingerprint,
            sourceRegionId: input.sourceRegionId,
            sourceRegionStartRow: input.sourceRegionStartRow,
            sourceRegionEndRow: input.sourceRegionEndRow,
            sourceRegionStartColumn: input.sourceRegionStartColumn,
            sourceRegionEndColumn: input.sourceRegionEndColumn,
            sourceCells: List.unmodifiable(
              input.cells.where(
                (cell) =>
                    cell.rowIndex >= sourceStartRow &&
                    cell.rowIndex <= axisCells.last.rowIndex,
              ),
            ),
          ),
        );
      }
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      regionCandidates: regionCandidates,
    );
  }

  /// Resolves a blank merged header cell to its original anchor label.
  /// The source cell itself is never rewritten, so raw workbook provenance
  /// remains available to review and correction workflows.
  String? _headerText(
    NormalizedCell cell,
    Map<String, NormalizedCell> cellsByA1,
  ) {
    final direct = cell.text?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final anchorA1 = cell.mergedAnchorA1;
    if (anchorA1 == null || anchorA1.trim().isEmpty) return null;
    final anchorText = cellsByA1[anchorA1]?.text?.trim();
    return anchorText == null || anchorText.isEmpty ? null : anchorText;
  }

  /// Builds a label from contiguous merged header ancestors and the
  /// selected leaf header. Ancestors are interpreted from top to bottom;
  /// source cells remain unchanged for provenance and correction.
  String? _headerPathText({
    required NormalizedCell cell,
    required int headerRow,
    required Map<(int, int), NormalizedCell> cellsByCoordinate,
    required Map<String, NormalizedCell> cellsByA1,
  }) {
    final ancestors = <String>[];
    for (var row = headerRow - 1; row >= 0; row--) {
      final ancestor = cellsByCoordinate[(row, cell.columnIndex)];
      if (ancestor == null || !ancestor.isMerged) break;
      final label = _headerText(ancestor, cellsByA1);
      if (label == null ||
          label.isEmpty ||
          _isDateCell(ancestor) ||
          _isPeriodEvidence(label)) {
        break;
      }
      ancestors.add(label);
    }

    final parts = <String>[];
    for (final label in ancestors.reversed) {
      if (parts.isEmpty || parts.last != label) parts.add(label);
    }
    final leaf = _headerText(cell, cellsByA1);
    if (leaf != null &&
        leaf.isNotEmpty &&
        !_isDateCell(cell) &&
        !_isPeriodEvidence(leaf) &&
        (parts.isEmpty || parts.last != leaf)) {
      parts.add(leaf);
    }
    return parts.isEmpty ? null : parts.join(' / ');
  }

  /// Finds the earliest row in the contiguous merged-header stack so the
  /// complete hierarchy remains in the retained source evidence.
  int _headerPathStartRow({
    required int headerRow,
    required Iterable<int> assignmentColumns,
    required Map<(int, int), NormalizedCell> cellsByCoordinate,
    required Map<String, NormalizedCell> cellsByA1,
  }) {
    var startRow = headerRow;
    for (var row = headerRow - 1; row >= 0; row--) {
      final hasMergedAncestor = assignmentColumns.any((column) {
        final cell = cellsByCoordinate[(row, column)];
        if (cell == null || !cell.isMerged) return false;
        final label = _headerText(cell, cellsByA1);
        return label != null &&
            label.isNotEmpty &&
            !_isDateCell(cell) &&
            !_isPeriodEvidence(label);
      });
      if (!hasMergedAncestor) break;
      startRow = row;
    }
    return startRow;
  }

  String _cellReference(NormalizedCell cell) =>
      A1Notation.fromZeroBased(
        rowIndex: cell.rowIndex,
        columnIndex: cell.columnIndex,
      );

  bool _isDateCell(NormalizedCell cell) =>
      _day(cell) != null || _explicitDate(cell) != null;

  bool _hasDateAxisLabel(
    List<NormalizedCell> cells,
    int dateColumn,
    int firstDateRow,
  ) {
    return cells.any((cell) {
      if (cell.columnIndex != dateColumn ||
          cell.rowIndex >= firstDateRow) {
        return false;
      }
      final label = (cell.text ?? cell.rawValue?.toString() ?? '')
          .toLowerCase()
          .replaceAll(RegExp(r'[\s._:/-]+'), '');
      return label == 'date' ||
          label == 'day' ||
          label == 'วันที่' ||
          label == 'วันปฏิบัติงาน' ||
          label == 'วันที่ปฏิบัติงาน';
    });
  }

  DateTime? _explicitDate(NormalizedCell cell) {
    final raw = cell.rawValue;
    if (raw is DateTime) {
      return DateTime(_normalizeYear(raw.year), raw.month, raw.day);
    }
    final text = cell.text?.trim() ?? raw?.toString().trim() ?? '';
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null &&
        RegExp(r'^\d{4}-\d{1,2}-\d{1,2}').hasMatch(text)) {
      return DateTime(_normalizeYear(iso.year), iso.month, iso.day);
    }

    final ymd = RegExp(
      r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$',
    ).firstMatch(text);
    if (ymd != null) {
      return _checkedDate(
        year: _normalizeYear(int.parse(ymd.group(1)!)),
        month: int.parse(ymd.group(2)!),
        day: int.parse(ymd.group(3)!),
      );
    }

    final dmy = RegExp(
      r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})$',
    ).firstMatch(text);
    if (dmy != null) {
      return _checkedDate(
        year: _normalizeYear(int.parse(dmy.group(3)!)),
        month: int.parse(dmy.group(2)!),
        day: int.parse(dmy.group(1)!),
      );
    }

    if (RegExp(r'^\d{1,2}\s*[ก-๙.]+\s*\d{2,4}$').hasMatch(text)) {
      try {
        return periodParser.parse('$text - $text').start;
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  int _normalizeYear(int year) {
    if (year < 100) year += 2500;
    if (year >= 2400) year -= 543;
    return year;
  }

  DateTime? _checkedDate({
    required int year,
    required int month,
    required int day,
  }) {
    final value = DateTime(year, month, day);
    if (value.year != year || value.month != month || value.day != day) {
      return null;
    }
    return value;
  }

  ThaiRosterPeriod _periodFromExplicitDates(List<DateTime> dates) {
    final ordered = dates.toList()..sort();
    return ThaiRosterPeriod(start: ordered.first, end: ordered.last);
  }

  int? _day(NormalizedCell cell) {
    final value = cell.rawValue ?? cell.text;
    final parsed = value is num
        ? (value.isFinite && value == value.roundToDouble()
              ? value.toInt()
              : null)
        : int.tryParse(value?.toString().trim() ?? '');
    return parsed != null && parsed >= 1 && parsed <= 31 ? parsed : null;
  }

  int _findHeaderRow({
    required List<NormalizedCell> cells,
    required int firstDateRow,
    required int dateColumn,
    required int minimumRow,
  }) {
    for (
      var row = firstDateRow - 1;
      row >= minimumRow;
      row--
    ) {
      final hasOtherHeader = cells.any(
        (cell) =>
            cell.rowIndex == row &&
            cell.columnIndex != dateColumn &&
            (cell.text?.trim().isNotEmpty ?? false) &&
            !_isDateCell(cell) &&
            !_isPeriodEvidence(cell.text ?? ''),
      );
      if (hasOtherHeader) return row;
    }
    return firstDateRow - 1;
  }

  _PeriodEvidence? _periodEvidence({
    required ShiftParserInput input,
    required List<NormalizedCell> cells,
    required int firstDateRow,
    required int dateColumn,
  }) {
    final candidates = <({String text, int distance, int rowIndex})>[];
    for (final cell in cells) {
      final text = cell.text?.trim() ?? '';
      if (text.isEmpty || _isDateCell(cell)) continue;
      final rowDistance = (cell.rowIndex - firstDateRow).abs();
      final distance =
          rowDistance * 100 + (cell.columnIndex - dateColumn).abs();
      candidates.add((text: text, distance: distance, rowIndex: cell.rowIndex));
    }
    candidates.add((text: input.sheetTitle, distance: 100000, rowIndex: -1));
    candidates.sort((a, b) => a.distance.compareTo(b.distance));

    for (final candidate in candidates) {
      try {
        final period = periodParser.parse(candidate.text);
        return _PeriodEvidence(candidate.text, period, candidate.rowIndex);
      } on FormatException {
        final monthPeriod = _parseMonthOnly(candidate.text);
        if (monthPeriod != null) {
          return _PeriodEvidence(candidate.text, monthPeriod, candidate.rowIndex);
        }
      }
    }
    return null;
  }

  ThaiRosterPeriod? _parseMonthOnly(String text) {
    const months = <String, int>{
      'มกราคม': 1,
      'ม.ค.': 1,
      'มค': 1,
      'กุมภาพันธ์': 2,
      'ก.พ.': 2,
      'กพ': 2,
      'มีนาคม': 3,
      'มี.ค.': 3,
      'มีค': 3,
      'เมษายน': 4,
      'เม.ย.': 4,
      'เมย': 4,
      'พฤษภาคม': 5,
      'พ.ค.': 5,
      'พค': 5,
      'มิถุนายน': 6,
      'มิ.ย.': 6,
      'มิย': 6,
      'กรกฎาคม': 7,
      'ก.ค.': 7,
      'กค': 7,
      'สิงหาคม': 8,
      'ส.ค.': 8,
      'สค': 8,
      'กันยายน': 9,
      'ก.ย.': 9,
      'กย': 9,
      'ตุลาคม': 10,
      'ต.ค.': 10,
      'ตค': 10,
      'พฤศจิกายน': 11,
      'พ.ย.': 11,
      'พย': 11,
      'ธันวาคม': 12,
      'ธ.ค.': 12,
      'ธค': 12,
    };
    final monthPattern = months.keys.map(RegExp.escape).join('|');
    final match = RegExp(
      '($monthPattern)\\s*(?:พ\\.?\\s*ศ\\.?\\s*)?(\\d{2,4})',
    ).firstMatch(text.replaceAll(' ', ''));
    if (match == null) return null;
    final month = months[match.group(1)]!;
    var year = int.parse(match.group(2)!);
    if (year < 100) year += 2500;
    if (year >= 2400) year -= 543;
    return ThaiRosterPeriod(
      start: DateTime(year, month, 1),
      end: DateTime(year, month + 1, 0),
    );
  }

  bool _isPeriodEvidence(String text) {
    if (text.trim().isEmpty) return false;
    try {
      periodParser.parse(text);
      return true;
    } on FormatException {
      return _parseMonthOnly(text) != null;
    }
  }

  DateTime? _resolveNextDate({
    required int day,
    required DateTime cursor,
    required DateTime start,
    required DateTime end,
  }) {
    var month = DateTime(cursor.year, cursor.month);
    final lastMonth = DateTime(end.year, end.month);
    while (!month.isAfter(lastMonth)) {
      final candidate = DateTime(month.year, month.month, day);
      if (candidate.day == day &&
          !candidate.isBefore(cursor) &&
          !candidate.isBefore(start) &&
          !candidate.isAfter(end)) {
        return candidate;
      }
      month = DateTime(month.year, month.month + 1);
    }
    return null;
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _sourceCellReference(
    ShiftParserInput input, {
    required int rowIndex,
    required int columnIndex,
  }) {
    return switch (input.sourceLocationKind) {
      RosterSourceLocationKind.originalGridCell =>
        A1Notation.fromZeroBased(
          rowIndex: rowIndex,
          columnIndex: columnIndex,
        ),
      RosterSourceLocationKind.generatedSequence =>
        'SEQUENCE:R${rowIndex + 1}C${columnIndex + 1}',
      RosterSourceLocationKind.unknown =>
        'UNKNOWN:R${rowIndex + 1}C${columnIndex + 1}',
      RosterSourceLocationKind.ocrTextSequence =>
        'OCR-TEXT:R${rowIndex + 1}C${columnIndex + 1}',
      RosterSourceLocationKind.imageBoundingBox ||
      RosterSourceLocationKind.pdfTextGeometry =>
        throw StateError(
          'Geometric source locations must be supplied by their source adapter.',
        ),
    };
  }

  RosterSourceLocation _sourceLocation(
    ShiftParserInput input, {
    required String reference,
    required int rowIndex,
    required int columnIndex,
  }) {
    return switch (input.sourceLocationKind) {
      RosterSourceLocationKind.originalGridCell =>
        RosterSourceLocation.originalGridCell(
          reference: reference,
          rowIndex: rowIndex,
          columnIndex: columnIndex,
          pageIndex: input.sourcePageIndex,
        ),
      RosterSourceLocationKind.generatedSequence =>
        RosterSourceLocation.generatedSequence(
          reference: reference,
          rowIndex: rowIndex,
          columnIndex: columnIndex,
          pageIndex: input.sourcePageIndex,
        ),
      RosterSourceLocationKind.unknown =>
        RosterSourceLocation.unknown(reference: reference),
      RosterSourceLocationKind.ocrTextSequence =>
        RosterSourceLocation.ocrTextSequence(
          reference: reference,
          rowIndex: rowIndex,
          columnIndex: columnIndex,
          pageIndex: input.sourcePageIndex,
        ),
      RosterSourceLocationKind.imageBoundingBox ||
      RosterSourceLocationKind.pdfTextGeometry =>
        throw StateError(
          'Geometric source locations must be supplied by their source adapter.',
        ),
    };
  }

}

class _PeriodEvidence {
  const _PeriodEvidence(this.title, this.period, this.rowIndex);

  final String title;
  final ThaiRosterPeriod period;
  final int rowIndex;
}

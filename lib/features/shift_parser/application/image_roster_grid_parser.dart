import '../domain/monthly_roster_section.dart';
import '../domain/roster_source_location.dart';
import '../domain/roster_grid_axis_mapping.dart';
import '../domain/thai_roster_period_parser.dart';

/// Converts reviewed OCR text into source-bound assignments.
///
/// The parser supports both employees-as-rows / dates-as-columns and
/// dates-as-rows / employees-as-columns. It requires at least two complete
/// dates on one axis and refuses to guess when both axes look like dates.
class ImageRosterGridParser {
  const ImageRosterGridParser();

  MonthlyRosterParseReport parse({
    required String recognizedText,
    required String sourceFingerprint,
    required String sourceSheetTitle,
    int? sourcePageIndex,
    String? sourcePageFingerprint,
  }) {
    if (sourcePageFingerprint != null && sourcePageFingerprint.trim().isEmpty) {
      throw ArgumentError.value(sourcePageFingerprint, 'sourcePageFingerprint');
    }
    if (sourceFingerprint.trim().isEmpty) {
      throw ArgumentError.value(sourceFingerprint, 'sourceFingerprint');
    }
    final rows = recognizedText
        .split(RegExp(r'\r\n|\n|\r'))
        // Keep empty OCR lines so source row coordinates remain stable.
        .map(_splitColumns)
        .toList(growable: false);
    final declaredPeriod = _tryReadDeclaredPeriod(recognizedText);
    final dayOnlyDateCells = _findDayOnlyDateCells(rows, declaredPeriod);

    final horizontal = <({int rowIndex, List<(int, DateTime)> dates})>[];
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final dates = <(int, DateTime)>[];
      for (var columnIndex = 0;
          columnIndex < rows[rowIndex].length;
          columnIndex++) {
        final date = _parseDate(
          rows[rowIndex][columnIndex],
          period: declaredPeriod,
          allowDayOnly: dayOnlyDateCells.contains((rowIndex, columnIndex)),
        );
        if (date != null) dates.add((columnIndex, date));
      }
      if (dates.length >= 2) horizontal.add((rowIndex: rowIndex, dates: dates));
    }

    final vertical = <({int columnIndex, List<(int, DateTime)> dates})>[];
    final maxColumns = rows.fold<int>(
      0,
      (maximum, row) => row.length > maximum ? row.length : maximum,
    );
    for (var columnIndex = 0; columnIndex < maxColumns; columnIndex++) {
      final dates = <(int, DateTime)>[];
      for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
        if (columnIndex >= rows[rowIndex].length) continue;
        final date = _parseDate(
          rows[rowIndex][columnIndex],
          period: declaredPeriod,
          allowDayOnly: dayOnlyDateCells.contains((rowIndex, columnIndex)),
        );
        if (date != null) dates.add((rowIndex, date));
      }
      if (dates.length >= 2) {
        vertical.add((columnIndex: columnIndex, dates: dates));
      }
    }

    if (horizontal.isNotEmpty && vertical.isNotEmpty) {
      return _emptyReport(
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        sourcePageIndex: sourcePageIndex,
        warning:
            'พบวันที่เต็มทั้งแนวนอนและแนวตั้ง จึงระบุแกนตารางไม่ได้อย่างปลอดภัย กรุณาคร็อปเฉพาะตารางหรือแก้ข้อความ OCR',
      );
    }
    if (horizontal.isEmpty && vertical.isEmpty) {
      return _emptyReport(
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        sourcePageIndex: sourcePageIndex,
        warning:
            'ไม่พบแกนวันที่ที่มีวันที่เต็มอย่างน้อย 2 วัน กรุณาแก้ข้อความ OCR ให้มีวันที่เต็ม เช่น 01/12/2569',
      );
    }

    if (horizontal.isNotEmpty) {
      horizontal.sort((left, right) {
        final count = right.dates.length.compareTo(left.dates.length);
        return count != 0 ? count : left.rowIndex.compareTo(right.rowIndex);
      });
      final candidate = horizontal.first;
      return _parseHorizontal(
        rows: rows,
        headerIndex: candidate.rowIndex,
        dateValues: candidate.dates,
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        sourcePageIndex: sourcePageIndex,
        sourcePageFingerprint: sourcePageFingerprint,
      );
    }

    vertical.sort((left, right) {
      final count = right.dates.length.compareTo(left.dates.length);
      return count != 0
          ? count
          : left.columnIndex.compareTo(right.columnIndex);
    });
    final candidate = vertical.first;
    return _parseVertical(
      rows: rows,
      dateColumnIndex: candidate.columnIndex,
      dateValues: candidate.dates,
      sourceFingerprint: sourceFingerprint,
      sourceSheetTitle: sourceSheetTitle,
      sourcePageIndex: sourcePageIndex,
      sourcePageFingerprint: sourcePageFingerprint,
    );
  }

  MonthlyRosterParseReport _parseHorizontal({
    required List<List<String>> rows,
    required int headerIndex,
    required List<(int, DateTime)> dateValues,
    required String sourceFingerprint,
    required String sourceSheetTitle,
    int? sourcePageIndex,
    String? sourcePageFingerprint,
  }) {
    final dateColumns = [
      for (final item in dateValues)
        MonthlyRosterDateColumn(
          columnIndex: item.$1,
          displayedDay: item.$2.day,
          date: item.$2,
          rowIndex: headerIndex,
        ),
    ];
    final duplicateWarning = _duplicateDateWarning(dateValues);
    if (duplicateWarning != null) {
      return _emptyReport(
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        sourcePageIndex: sourcePageIndex,
        warning: duplicateWarning,
      );
    }

    final assignments = <MonthlyRosterAssignment>[];
    final codes = <String>{};
    for (var rowIndex = headerIndex + 1; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      if (row.isEmpty) continue;
      final employeeName = row.first.trim();
      if (employeeName.isEmpty) continue;
      for (final dateColumn in dateColumns) {
        if (dateColumn.columnIndex >= row.length) continue;
        final code = row[dateColumn.columnIndex].trim();
        if (code.isEmpty) continue;
        codes.add(code);
        assignments.add(
          MonthlyRosterAssignment(
            sectionTitle: sourceSheetTitle,
            rowLabel: code,
            rowIndex: rowIndex,
            workerName: employeeName,
            date: dateColumn.date,
            sourceCell: _cellAddress(rowIndex, dateColumn.columnIndex),
            sourceLocation: RosterSourceLocation.ocrTextSequence(
              reference: _cellAddress(rowIndex, dateColumn.columnIndex),
              rowIndex: rowIndex,
              columnIndex: dateColumn.columnIndex,
              pageIndex: sourcePageIndex,
            ),
            sheetId: sourcePageIndex ?? 0,
            sheetTitle: sourceSheetTitle,
            columnIndex: dateColumn.columnIndex,
          ),
        );
      }
    }

    final rosterRows = [
      for (var rowIndex = headerIndex + 1;
          rowIndex < rows.length;
          rowIndex++)
        if (rows[rowIndex].isNotEmpty &&
            rows[rowIndex].first.trim().isNotEmpty)
          MonthlyRosterRow(
            rowIndex: rowIndex,
            label: rows[rowIndex].first.trim(),
          ),
    ];
    return _buildReport(
      assignments: assignments,
      codes: codes,
      dateColumns: dateColumns,
      rosterRows: rosterRows,
      headerIndex: headerIndex,
      sourceFingerprint: sourceFingerprint,
      sourceSheetTitle: sourceSheetTitle,
      sourcePageIndex: sourcePageIndex,
      sourcePageFingerprint: sourcePageFingerprint,
      orientation: RosterGridOrientation.datesAcrossColumns,
    );
  }

  MonthlyRosterParseReport _parseVertical({
    required List<List<String>> rows,
    required int dateColumnIndex,
    required List<(int, DateTime)> dateValues,
    required String sourceFingerprint,
    required String sourceSheetTitle,
    int? sourcePageIndex,
    String? sourcePageFingerprint,
  }) {
    final duplicateWarning = _duplicateDateWarning(dateValues);
    if (duplicateWarning != null) {
      return _emptyReport(
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        sourcePageIndex: sourcePageIndex,
        warning: duplicateWarning,
      );
    }

    final firstDateRow = dateValues
        .map((item) => item.$1)
        .reduce((left, right) => left < right ? left : right);
    var headerIndex = -1;
    for (var rowIndex = firstDateRow - 1; rowIndex >= 0; rowIndex--) {
      final row = rows[rowIndex];
      final hasEmployeeHeader = row.asMap().entries.any(
        (entry) =>
            entry.key != dateColumnIndex && entry.value.trim().isNotEmpty,
      );
      if (hasEmployeeHeader) {
        headerIndex = rowIndex;
        break;
      }
    }
    if (headerIndex < 0) {
      return _emptyReport(
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        warning:
            '找到แนววันที่ แต่ไม่พบแถวหัวชื่อบุคลากรเหนือวันที่ กรุณาคร็อปให้ติดหัวตาราง',
      );
    }

    final employeeColumns = <int, String>{};
    for (var columnIndex = 0;
        columnIndex < rows[headerIndex].length;
        columnIndex++) {
      if (columnIndex == dateColumnIndex) continue;
      final name = rows[headerIndex][columnIndex].trim();
      if (name.isNotEmpty) employeeColumns[columnIndex] = name;
    }
    if (employeeColumns.isEmpty) {
      return _emptyReport(
        sourceFingerprint: sourceFingerprint,
        sourceSheetTitle: sourceSheetTitle,
        warning: 'ไม่พบชื่อบุคลากรในหัวคอลัมน์ OCR กรุณาตรวจภาพคร็อป',
      );
    }

    final dateColumns = <MonthlyRosterDateColumn>[];
    final assignments = <MonthlyRosterAssignment>[];
    final codes = <String>{};
    for (final item in dateValues) {
      final dateRow = item.$1;
      final date = item.$2;
      dateColumns.add(
        MonthlyRosterDateColumn(
          columnIndex: dateColumnIndex,
          displayedDay: date.day,
          date: date,
          rowIndex: dateRow,
        ),
      );
      final row = rows[dateRow];
      for (final employee in employeeColumns.entries) {
        if (employee.key >= row.length) continue;
        final code = row[employee.key].trim();
        if (code.isEmpty) continue;
        codes.add(code);
        assignments.add(
          MonthlyRosterAssignment(
            sectionTitle: sourceSheetTitle,
            rowLabel: code,
            rowIndex: dateRow,
            workerName: employee.value,
            date: date,
            sourceCell: _cellAddress(dateRow, employee.key),
            sourceLocation: RosterSourceLocation.ocrTextSequence(
              reference: _cellAddress(dateRow, employee.key),
              rowIndex: dateRow,
              columnIndex: employee.key,
              pageIndex: sourcePageIndex,
            ),
            sheetId: sourcePageIndex ?? 0,
            sheetTitle: sourceSheetTitle,
            columnIndex: employee.key,
          ),
        );
      }
    }

    return _buildReport(
      assignments: assignments,
      codes: codes,
      dateColumns: dateColumns,
      rosterRows: [
        for (final employee in employeeColumns.entries)
          MonthlyRosterRow(
            rowIndex: headerIndex,
            columnIndex: employee.key,
            label: employee.value,
          ),
      ],
      headerIndex: headerIndex,
      sourceFingerprint: sourceFingerprint,
      sourceSheetTitle: sourceSheetTitle,
      sourcePageIndex: sourcePageIndex,
      sourcePageFingerprint: sourcePageFingerprint,
      orientation: RosterGridOrientation.datesDownRows,
    );
  }

  MonthlyRosterParseReport _buildReport({
    required List<MonthlyRosterAssignment> assignments,
    required Set<String> codes,
    required List<MonthlyRosterDateColumn> dateColumns,
    required List<MonthlyRosterRow> rosterRows,
    required int headerIndex,
    required String sourceFingerprint,
    required String sourceSheetTitle,
    int? sourcePageIndex,
    String? sourcePageFingerprint,
    required RosterGridOrientation orientation,
  }) {
    final warnings = <String>[
      'ข้อมูลมาจาก OCR: กรุณาตรวจชื่อ วันที่ และรหัสเวรทุกช่องก่อนยืนยัน',
      'รหัสเวรถูกเก็บตามต้นฉบับ ไม่ได้เดาความหมายหรือเวลาแทนผู้ใช้',
    ];
    if (assignments.isEmpty) {
      warnings.add('ไม่พบรายการเวร กรุณาตรวจรูปแบบตารางและตัวคั่นคอลัมน์');
    }
    final dates = dateColumns.map((item) => item.date).toList();
    final hasOutOfOrderDates = dates.asMap().entries.skip(1).any(
      (entry) => entry.value.isBefore(dates[entry.key - 1]),
    );
    if (hasOutOfOrderDates) {
      warnings.add(
        'วันที่ในตาราง OCR ไม่เรียงตามลำดับ กรุณาตรวจสอบตำแหน่งแถว/คอลัมน์ต้นฉบับก่อนยืนยัน',
      );
    }
    final startDate = dates.reduce(
      (left, right) => left.isBefore(right) ? left : right,
    );
    final endDate = dates.reduce(
      (left, right) => left.isAfter(right) ? left : right,
    );
    final section = MonthlyRosterSection(
      title: sourceSheetTitle,
      headerRowIndex: headerIndex,
      assignments: List.unmodifiable(assignments),
      rowLabels: List.unmodifiable(codes),
      dateColumns: List.unmodifiable(dateColumns),
      rosterRows: List.unmodifiable(rosterRows),
      startDate: startDate,
      endDate: endDate,
      sourceSheetId: sourcePageIndex ?? 0,
      sourceSheetTitle: sourceSheetTitle,
      sourcePageIndex: sourcePageIndex,
      sourcePageFingerprint: sourcePageFingerprint,
      orientation: orientation,
    );
    return MonthlyRosterParseReport(
      sections: [section],
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: 1,
      sheetSummaries: [
        MonthlyRosterSheetScanSummary(
          sheetId: sourcePageIndex ?? 0,
          title: sourceSheetTitle,
          hidden: false,
          blockCount: 1,
          assignmentCount: assignments.length,
          warningCount: warnings.length,
        ),
      ],
      sourceFingerprint: sourceFingerprint,
    );
  }

  MonthlyRosterParseReport _emptyReport({
    required String sourceFingerprint,
    required String sourceSheetTitle,
    int? sourcePageIndex,
    required String warning,
  }) {
    return MonthlyRosterParseReport(
      sections: const [],
      warnings: [warning],
      sourceSheetCount: 1,
      sheetSummaries: [
        MonthlyRosterSheetScanSummary(
          sheetId: sourcePageIndex ?? 0,
          title: sourceSheetTitle,
          hidden: false,
          blockCount: 0,
          assignmentCount: 0,
          warningCount: 1,
        ),
      ],
      sourceFingerprint: sourceFingerprint,
    );
  }

  String? _duplicateDateWarning(List<(int, DateTime)> dates) {
    final unique = <String>{};
    final duplicate = dates.any(
      (item) => !unique.add(
        item.$2.toIso8601String().substring(0, 10),
      ),
    );
    return duplicate
        ? 'พบวันที่ซ้ำในตาราง OCR กรุณาแก้วันที่ให้ไม่ซ้ำก่อนนำเข้า'
        : null;
  }

  List<String> _splitColumns(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.contains('|')) {
      return trimmed.split('|').map((value) => value.trim()).toList();
    }
    if (trimmed.contains('\t')) {
      return trimmed.split('\t').map((value) => value.trim()).toList();
    }
    return trimmed
        .split(RegExp(r'\s{2,}'))
        .map((value) => value.trim())
        .toList();
  }

  DateTime? _parseDate(
    String raw, {
    ThaiRosterPeriod? period,
    bool allowDayOnly = false,
  }) {
    final value = _arabicDigits(raw.trim());
    final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$')
        .firstMatch(value);
    if (iso != null) {
      return _validDate(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }
    final local = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$')
        .firstMatch(value);
    if (local != null) {
      return _validDate(
        int.parse(local.group(3)!),
        int.parse(local.group(2)!),
        int.parse(local.group(1)!),
      );
    }

    // A day-only label is resolvable only when the OCR source declares one
    // explicit period and that day occurs exactly once within that period.
    final dayOnly = RegExp(r'^(0?[1-9]|[12]\d|3[01])$').firstMatch(value);
    if (dayOnly == null || period == null || !allowDayOnly) return null;
    final day = int.parse(dayOnly.group(1)!);
    DateTime? match;
    for (
      var date = DateTime(period.start.year, period.start.month, period.start.day);
      !date.isAfter(period.end);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      if (date.day != day) continue;
      if (match != null) return null;
      match = date;
    }
    return match;
  }

  Set<(int, int)> _findDayOnlyDateCells(
    List<List<String>> rows,
    ThaiRosterPeriod? period,
  ) {
    if (period == null) return const {};

    final horizontalCandidates = <(int, int)>[];
    var periodHeadingRow = -1;
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final rowText = rows[rowIndex].join(' ');
      if (_tryReadDeclaredPeriod(rowText) != null) {
        periodHeadingRow = rowIndex;
      }
      final dayCells = <(int, int)>[];
      for (var columnIndex = 0;
          columnIndex < rows[rowIndex].length;
          columnIndex++) {
        if (_resolveDayOnly(rows[rowIndex][columnIndex], period) != null) {
          dayCells.add((rowIndex, columnIndex));
        }
      }
      if (dayCells.length >= 2) {
        horizontalCandidates.addAll(dayCells);
      }
    }

    final result = <(int, int)>{};
    if (horizontalCandidates.isNotEmpty) {
      final candidateRows = horizontalCandidates.map((cell) => cell.$1).toSet();
      final eligibleRows = candidateRows
          .where((row) => periodHeadingRow < 0 || row > periodHeadingRow)
          .toList()
        ..sort((left, right) {
          if (periodHeadingRow < 0) return left.compareTo(right);
          return (left - periodHeadingRow).compareTo(right - periodHeadingRow);
        });
      if (eligibleRows.isNotEmpty) {
        final selectedRow = eligibleRows.first;
        result.addAll(
          horizontalCandidates.where((cell) => cell.$1 == selectedRow),
        );
      }
    }

    // Vertical day axes must have an explicit date-column label. This avoids
    // treating numeric shift codes in assignment cells as calendar days.
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      for (var columnIndex = 0;
          columnIndex < rows[rowIndex].length;
          columnIndex++) {
        final label = rows[rowIndex][columnIndex]
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'\\s+'), '');
        if (label != 'วันที่' && label != 'date' && label != 'day') continue;
        for (var dataRow = rowIndex + 1; dataRow < rows.length; dataRow++) {
          if (columnIndex >= rows[dataRow].length) continue;
          if (_resolveDayOnly(rows[dataRow][columnIndex], period) != null) {
            result.add((dataRow, columnIndex));
          }
        }
      }
    }
    return result;
  }

  DateTime? _resolveDayOnly(String raw, ThaiRosterPeriod period) {
    final value = _arabicDigits(raw.trim());
    final match = RegExp(r'^(0?[1-9]|[12]\\d|3[01])
    try {
      return const ThaiRosterPeriodParser().parse(
        _arabicDigits(recognizedText),
      );
    } on FormatException {
      // Multiple or malformed periods are ambiguous; never guess.
      return null;
    }
  }

  DateTime? _validDate(int year, int month, int day) {
    if (year >= 2400) year -= 543;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  String _arabicDigits(String value) {
    const thai = '๐๑๒๓๔๕๖๗๘๙';
    return value.split('').map((character) {
      final index = thai.indexOf(character);
      return index < 0 ? character : '$index';
    }).join();
  }

  String _cellAddress(int rowIndex, int columnIndex) {
    return 'OCR-TEXT:R${rowIndex + 1}C${columnIndex + 1}';
  }
}
).firstMatch(value);
    if (match == null) return null;
    final day = int.parse(match.group(1)!);
    DateTime? resolved;
    for (
      var date = DateTime(period.start.year, period.start.month, period.start.day);
      !date.isAfter(period.end);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      if (date.day != day) continue;
      if (resolved != null) return null;
      resolved = date;
    }
    return resolved;
  }

  ThaiRosterPeriod? _tryReadDeclaredPeriod(String recognizedText) {
    try {
      return const ThaiRosterPeriodParser().parse(
        _arabicDigits(recognizedText),
      );
    } on FormatException {
      // Multiple or malformed periods are ambiguous; never guess.
      return null;
    }
  }

  DateTime? _validDate(int year, int month, int day) {
    if (year >= 2400) year -= 543;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  String _arabicDigits(String value) {
    const thai = '๐๑๒๓๔๕๖๗๘๙';
    return value.split('').map((character) {
      final index = thai.indexOf(character);
      return index < 0 ? character : '$index';
    }).join();
  }

  String _cellAddress(int rowIndex, int columnIndex) {
    return 'OCR-TEXT:R${rowIndex + 1}C${columnIndex + 1}';
  }
}

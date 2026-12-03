import '../domain/monthly_roster_section.dart';
import '../domain/roster_grid_axis_mapping.dart';

/// Converts reviewed OCR text into employee-by-date assignments for the
/// existing Grid review and conditional Schedule writer.
///
/// Columns must be separated by a pipe, tab, or at least two spaces. Date
/// headers must include a full date; the parser never guesses a month or year.
class ImageRosterGridParser {
  const ImageRosterGridParser();

  MonthlyRosterParseReport parse({
    required String recognizedText,
    required String sourceFingerprint,
    required String sourceSheetTitle,
  }) {
    if (sourceFingerprint.trim().isEmpty) {
      throw ArgumentError.value(sourceFingerprint, 'sourceFingerprint');
    }
    final rows = recognizedText
        .split(RegExp(r'\r\n|\n|\r'))
        .map(_splitColumns)
        .where((row) => row.any((cell) => cell.trim().isNotEmpty))
        .toList(growable: false);
    final headerIndex = rows.indexWhere(
      (row) => row.where((cell) => _parseDate(cell) != null).length >= 2,
    );
    if (headerIndex < 0) {
      return MonthlyRosterParseReport(
        sections: const [],
        warnings: const [
          'ไม่พบหัวคอลัมน์วันที่อย่างน้อย 2 วัน กรุณาแก้ข้อความ OCR ให้มีวันที่เต็ม เช่น 01/12/2569',
        ],
        sourceSheetCount: 1,
        sheetSummaries: [
          MonthlyRosterSheetScanSummary(
            sheetId: 0,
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

    final header = rows[headerIndex];
    final dateColumns = <MonthlyRosterDateColumn>[];
    for (var columnIndex = 0; columnIndex < header.length; columnIndex++) {
      final date = _parseDate(header[columnIndex]);
      if (date == null) continue;
      dateColumns.add(
        MonthlyRosterDateColumn(
          columnIndex: columnIndex,
          displayedDay: date.day,
          date: date,
          rowIndex: headerIndex,
        ),
      );
    }
    final uniqueDates = <String>{};
    final hasDuplicateDates = dateColumns.any(
      (column) => !uniqueDates.add(column.date.toIso8601String().substring(0, 10)),
    );
    if (hasDuplicateDates) {
      return MonthlyRosterParseReport(
        sections: const [],
        warnings: const [
          'พบวันที่ซ้ำในหัวตาราง OCR กรุณาแก้วันที่ให้ไม่ซ้ำก่อนนำเข้า',
        ],
        sourceSheetCount: 1,
        sheetSummaries: [
          MonthlyRosterSheetScanSummary(
            sheetId: 0,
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
            sheetId: 0,
            sheetTitle: sourceSheetTitle,
            columnIndex: dateColumn.columnIndex,
          ),
        );
      }
    }

    final warnings = <String>[
      'ข้อมูลมาจาก OCR: กรุณาตรวจชื่อ วันที่ และรหัสเวรทุกช่องก่อนยืนยัน',
      'รหัสเวรถูกเก็บตามต้นฉบับ ไม่ได้เดาความหมายหรือเวลาแทนผู้ใช้',
    ];
    if (assignments.isEmpty) {
      warnings.add('ไม่พบรายการเวรหลังหัววันที่ กรุณาตรวจรูปแบบตารางและตัวคั่นคอลัมน์');
    }
    final section = MonthlyRosterSection(
      title: sourceSheetTitle,
      headerRowIndex: headerIndex,
      assignments: List.unmodifiable(assignments),
      rowLabels: List.unmodifiable(codes),
      dateColumns: List.unmodifiable(dateColumns),
      rosterRows: [
        for (var rowIndex = headerIndex + 1; rowIndex < rows.length; rowIndex++)
          if (rows[rowIndex].isNotEmpty && rows[rowIndex].first.trim().isNotEmpty)
            MonthlyRosterRow(
              rowIndex: rowIndex,
              label: rows[rowIndex].first.trim(),
            ),
      ],
      startDate: dateColumns.isEmpty
          ? null
          : dateColumns.map((item) => item.date).reduce(
              (left, right) => left.isBefore(right) ? left : right,
            ),
      endDate: dateColumns.isEmpty
          ? null
          : dateColumns.map((item) => item.date).reduce(
              (left, right) => left.isAfter(right) ? left : right,
            ),
      sourceSheetId: 0,
      sourceSheetTitle: sourceSheetTitle,
      orientation: RosterGridOrientation.datesAcrossColumns,
    );
    return MonthlyRosterParseReport(
      sections: [section],
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: 1,
      sheetSummaries: [
        MonthlyRosterSheetScanSummary(
          sheetId: 0,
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

  DateTime? _parseDate(String raw) {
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
    return null;
  }

  DateTime? _validDate(int year, int month, int day) {
    if (year >= 2400) year -= 543;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) return null;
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
    var value = columnIndex + 1;
    var column = '';
    while (value > 0) {
      final remainder = (value - 1) % 26;
      column = String.fromCharCode(65 + remainder) + column;
      value = (value - 1) ~/ 26;
    }
    return '$column${rowIndex + 1}';
  }
}

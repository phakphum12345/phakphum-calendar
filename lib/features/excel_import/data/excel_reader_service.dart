import 'package:excel_ce/excel_ce.dart' as excel;
import 'package:file_picker/file_picker.dart';

import 'xlsx_workbook_metadata_reader.dart';

import '../domain/excel_cell.dart';
import '../domain/excel_row.dart';
import '../domain/import_error.dart';
import '../domain/import_file.dart';
import '../domain/workbook_info.dart';
import '../domain/worksheet_info.dart';

typedef ExcelFilePicker = Future<ImportFile?> Function();

class ExcelReaderService {
  ExcelReaderService({
    this.filePicker,
    XlsxWorkbookMetadataReader? metadataReader,
  }) : _metadataReader = metadataReader ?? const XlsxWorkbookMetadataReader();

  static const supportedExtension = 'xlsx';
  static const maxFileSizeInBytes = 15 * 1024 * 1024;
  static const maxPreviewRows = 50;

  final ExcelFilePicker? filePicker;
  final XlsxWorkbookMetadataReader _metadataReader;
  excel.Excel? _workbook;
  Map<String, XlsxWorksheetMetadata> _worksheetMetadata = const {};
  List<String> _metadataWarnings = const [];
  List<WorkbookDefinedNameInfo> _definedNames = const [];
  bool? _date1904;

  Future<ImportFile?> pickFile() async {
    if (filePicker != null) return filePicker!();

    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [supportedExtension],
      allowMultiple: false,
      withData: true,
    );
    final platformFile = selection?.files.single;
    if (platformFile == null) return null;
    try {
      final bytes =
          platformFile.bytes ?? await platformFile.xFile.readAsBytes();
      return ImportFile(name: platformFile.name, bytes: bytes);
    } catch (_) {
      throw const ExcelReaderException(
        ImportError(
          code: ImportErrorCode.fileSelectionFailed,
          message: 'ไม่สามารถอ่านข้อมูลจากไฟล์ที่เลือกได้',
        ),
      );
    }
  }

  WorkbookInfo openWorkbook(ImportFile file) {
    final validationError = _validate(file);
    if (validationError != null) {
      throw ExcelReaderException(validationError);
    }

    try {
      // Inspect ZIP central-directory metadata before either decoder can
      // materialize a symbolic-link payload or exceed the archive size budget.
      _metadataReader.validateArchiveContainer(file.bytes);
      final metadata = _metadataReader.read(file.bytes);
      _worksheetMetadata = metadata.worksheets;
      _metadataWarnings = [...metadata.warnings];
      _definedNames = [
        for (final item in metadata.definedNames)
          WorkbookDefinedNameInfo(
            name: item.name,
            formula: item.formula,
            localSheetId: item.localSheetId,
            hidden: item.hidden,
          ),
      ];
      if (_definedNames.isNotEmpty) {
        _metadataWarnings.add(
          'Workbook มี Defined Names ${_definedNames.length} รายการ; เก็บเป็น metadata เท่านั้นและไม่ใช้แทนการตรวจต้นฉบับ',
        );
      }
      _date1904 = metadata.date1904;
      if (_date1904 == null) {
        _metadataWarnings.add(
          'ไม่สามารถยืนยันระบบวันที่ 1900/1904 จาก Workbook ได้; '
          'เซลล์วันที่จะไม่ถูกนำไปตีความเป็นวันปฏิบัติงาน',
        );
      }
      _workbook = excel.Excel.decodeBytes(file.bytes);
      final worksheets = getWorksheets();
      if (worksheets.isEmpty) {
        throw const ExcelReaderException(
          ImportError(
            code: ImportErrorCode.invalidWorkbook,
            message: 'ไฟล์ Excel ไม่มี Worksheet ที่สามารถอ่านได้',
          ),
        );
      }
      return WorkbookInfo(
        file: file,
        worksheets: worksheets,
        metadataWarnings: _metadataWarnings,
        definedNames: _definedNames,
        embeddedMediaAssets: metadata.embeddedMediaAssets,
      );
    } on ExcelReaderException {
      rethrow;
    } on FormatException {
      _workbook = null;
      _worksheetMetadata = const {};
      _metadataWarnings = const [];
      _definedNames = const [];
      _date1904 = null;
      throw const ExcelReaderException(
        ImportError(
          code: ImportErrorCode.invalidWorkbook,
          message:
              'ไฟล์ Excel มีโครงสร้าง ZIP ที่ไม่รองรับหรือไม่ปลอดภัย จึงหยุดอ่านก่อนคลายข้อมูล',
        ),
      );
    } catch (_) {
      _workbook = null;
      _worksheetMetadata = const {};
      _metadataWarnings = const [];
      _definedNames = const [];
      _date1904 = null;
      throw const ExcelReaderException(
        ImportError(
          code: ImportErrorCode.invalidWorkbook,
          message: 'ไฟล์ Excel เสียหายหรือไม่ใช่ไฟล์ .xlsx ที่ถูกต้อง',
        ),
      );
    }
  }

  List<WorksheetInfo> getWorksheets() {
    final workbook = _workbook;
    if (workbook == null) return const [];

    return [
      for (final entry in workbook.tables.entries)
        _worksheetInfo(entry.key, entry.value),
    ];
  }

  WorksheetInfo _worksheetInfo(String name, excel.Sheet sheet) {
    final metadata = _worksheetMetadata[name] ??
        const XlsxWorksheetMetadata();
    final mergedRanges = _mergedCellRanges(sheet);
    final mergedCells = _mergedCellAnchors(sheet).keys;
    final mergedRowCount = mergedCells.fold<int>(
      0,
      (maximum, coordinate) =>
          coordinate.$1 + 1 > maximum ? coordinate.$1 + 1 : maximum,
    );
    final mergedColumnCount = mergedCells.fold<int>(
      0,
      (maximum, coordinate) =>
          coordinate.$2 + 1 > maximum ? coordinate.$2 + 1 : maximum,
    );
    final rowCount = sheet.rows.length > mergedRowCount
        ? sheet.rows.length
        : mergedRowCount;
    final columnCount = sheet.rows.fold<int>(
      mergedColumnCount,
      (maximum, row) => row.length > maximum ? row.length : maximum,
    );
    return WorksheetInfo(
      name: name,
      rowCount: rowCount,
      columnCount: columnCount,
      visibility: metadata.visibility,
      hiddenRowIndexes: metadata.hiddenRowIndexes,
      hiddenColumnIndexes: metadata.hiddenColumnIndexes,
      drawingAnchors: metadata.drawingAnchors,
      mergedRanges: mergedRanges,
    );
  }

  List<ExcelRow> readWorksheet(WorksheetInfo worksheet) {
    return _readWorksheetRows(worksheet, limit: maxPreviewRows);
  }

  /// Reads every available row from [worksheet] for import processing.
  List<ExcelRow> readWorksheetForImport(WorksheetInfo worksheet) {
    return _readWorksheetRows(worksheet);
  }

  List<ExcelRow> _readWorksheetRows(WorksheetInfo worksheet, {int? limit}) {
    final sheet = _workbook?.tables[worksheet.name];
    if (sheet == null) {
      throw ExcelReaderException(
        ImportError(
          code: ImportErrorCode.worksheetNotFound,
          message: 'ไม่พบ Worksheet "${worksheet.name}"',
        ),
      );
    }

    try {
      final mergedAnchors = _mergedCellAnchors(sheet);
      final mergedColumnsByRow = <int, int>{};
      for (final coordinate in mergedAnchors.keys) {
        final requiredColumnCount = coordinate.$2 + 1;
        final current = mergedColumnsByRow[coordinate.$1] ?? 0;
        if (requiredColumnCount > current) {
          mergedColumnsByRow[coordinate.$1] = requiredColumnCount;
        }
      }
      final availableRowCount = worksheet.rowCount;
      final rowCount = limit == null || availableRowCount < limit
          ? availableRowCount
          : limit;
      return [
        for (var rowIndex = 0; rowIndex < rowCount; rowIndex++)
          ExcelRow(
            index: rowIndex,
            cells: [
              for (
                var columnIndex = 0,
                rowCells = rowIndex < sheet.rows.length
                    ? sheet.rows[rowIndex]
                    : <dynamic>[];
                columnIndex <
                    (rowCells.length > (mergedColumnsByRow[rowIndex] ?? 0)
                        ? rowCells.length
                        : (mergedColumnsByRow[rowIndex] ?? 0));
                columnIndex++
              )
                ExcelCell(
                  rowIndex: rowIndex,
                  columnIndex: columnIndex,
                  value: _cellValueWithFormulaCache(
                    rowIndex: rowIndex,
                    columnIndex: columnIndex,
                    cellValue: columnIndex < rowCells.length
                        ? rowCells[columnIndex]?.value
                        : null,
                    worksheetMetadata: _worksheetMetadata[worksheet.name],
                  ),
                  formula: _formulaForCell(
                    rowIndex: rowIndex,
                    columnIndex: columnIndex,
                    cellValue: columnIndex < rowCells.length
                        ? rowCells[columnIndex]?.value
                        : null,
                    worksheetMetadata: _worksheetMetadata[worksheet.name],
                  ),
                  sourceCellType: _worksheetMetadata[worksheet.name]
                      ?.cellTypesByA1[_a1Address(rowIndex, columnIndex)],
                  backgroundColorValue: columnIndex < rowCells.length
                      ? _backgroundColor(rowCells[columnIndex])
                      : null,
                  isMerged: mergedAnchors.containsKey((rowIndex, columnIndex)),
                  mergedAnchorRowIndex:
                      mergedAnchors[(rowIndex, columnIndex)]?.$1,
                  mergedAnchorColumnIndex:
                      mergedAnchors[(rowIndex, columnIndex)]?.$2,
                ),
            ],
          ),
      ];
    } catch (_) {
      throw ExcelReaderException(
        ImportError(
          code: ImportErrorCode.worksheetReadFailed,
          message: 'ไม่สามารถอ่าน Worksheet "${worksheet.name}" ได้',
        ),
      );
    }
  }

  List<WorksheetMergedRangeInfo> _mergedCellRanges(excel.Sheet sheet) {
    final ranges = <WorksheetMergedRangeInfo>[];
    for (final sourceRange in sheet.spannedItems) {
      final normalizedRange = sourceRange.toUpperCase();
      final endpoints = normalizedRange.split(':');
      if (endpoints.length != 2) continue;
      final start = _parseCellAddress(endpoints[0]);
      final end = _parseCellAddress(endpoints[1]);
      if (start == null || end == null) continue;
      final (startRow, startColumn) = start;
      final (endRow, endColumn) = end;
      if (endRow < startRow || endColumn < startColumn) continue;
      ranges.add(
        WorksheetMergedRangeInfo(
          rangeA1: normalizedRange,
          startRowIndex: startRow,
          startColumnIndex: startColumn,
          endRowIndex: endRow,
          endColumnIndex: endColumn,
        ),
      );
    }
    ranges.sort((left, right) {
      final row = left.startRowIndex.compareTo(right.startRowIndex);
      if (row != 0) return row;
      final column = left.startColumnIndex.compareTo(right.startColumnIndex);
      if (column != 0) return column;
      final endRow = left.endRowIndex.compareTo(right.endRowIndex);
      if (endRow != 0) return endRow;
      return left.endColumnIndex.compareTo(right.endColumnIndex);
    });
    return List.unmodifiable(ranges);
  }

  Map<(int, int), (int, int)> _mergedCellAnchors(excel.Sheet sheet) {
    final anchors = <(int, int), (int, int)>{};
    for (final range in sheet.spannedItems) {
      final endpoints = range.toUpperCase().split(':');
      if (endpoints.length != 2) continue;
      final start = _parseCellAddress(endpoints[0]);
      final end = _parseCellAddress(endpoints[1]);
      if (start == null || end == null) continue;
      final (startRow, startColumn) = start;
      final (endRow, endColumn) = end;
      if (endRow < startRow || endColumn < startColumn) continue;
      for (var row = startRow; row <= endRow; row++) {
        for (var column = startColumn; column <= endColumn; column++) {
          anchors[(row, column)] = (startRow, startColumn);
        }
      }
    }
    return anchors;
  }

  (int, int)? _parseCellAddress(String address) {
    final match = RegExp(r'^([A-Z]+)([0-9]+)').firstMatch(address);
    if (match == null || match.group(0) != address) return null;
    final row = int.tryParse(match.group(2) ?? '');
    final column = _columnIndex(match.group(1) ?? '');
    if (row == null || row < 1 || column < 0) return null;
    return (row - 1, column);
  }

  int _columnIndex(String letters) {
    var value = 0;
    for (final code in letters.codeUnits) {
      if (code < 65 || code > 90) return -1;
      value = value * 26 + code - 64;
    }
    return value - 1;
  }

  ImportError? _validate(ImportFile file) {
    if (file.extension != supportedExtension) {
      return const ImportError(
        code: ImportErrorCode.unsupportedExtension,
        message: 'รองรับเฉพาะไฟล์ Excel นามสกุล .xlsx',
      );
    }
    if (file.sizeInBytes == 0) {
      return const ImportError(
        code: ImportErrorCode.emptyFile,
        message: 'ไฟล์ Excel ไม่มีข้อมูล',
      );
    }
    if (file.sizeInBytes > maxFileSizeInBytes) {
      return const ImportError(
        code: ImportErrorCode.fileTooLarge,
        message: 'ไฟล์ Excel ต้องมีขนาดไม่เกิน 15 MB',
      );
    }
    return null;
  }

  int? _backgroundColor(dynamic cell) {
    final color = cell?.cellStyle?.backgroundColor;
    if (color == null || color.colorHex == 'none') return null;
    return 0xFF000000 | (color.colorInt & 0xFFFFFF);
  }

  String _a1Address(int rowIndex, int columnIndex) {
    var value = columnIndex + 1;
    var letters = '';
    while (value > 0) {
      final remainder = (value - 1) % 26;
      letters = String.fromCharCode(65 + remainder) + letters;
      value = (value - 1) ~/ 26;
    }
    return '$letters${rowIndex + 1}';
  }

  XlsxFormulaCellMetadata? _formulaMetadataForCell({
    required int rowIndex,
    required int columnIndex,
    required XlsxWorksheetMetadata? worksheetMetadata,
    required excel.CellValue? cellValue,
  }) {
    final metadata = worksheetMetadata?.formulaCellsByA1[_a1Address(rowIndex, columnIndex)];
    if (metadata != null) return metadata;
    if (cellValue case excel.FormulaCellValue()) {
      return XlsxFormulaCellMetadata(
        formula: cellValue.formula,
        cachedValue: null,
        cellType: null,
      );
    }
    return null;
  }

  String? _formulaForCell({
    required int rowIndex,
    required int columnIndex,
    required excel.CellValue? cellValue,
    required XlsxWorksheetMetadata? worksheetMetadata,
  }) => _formulaMetadataForCell(
    rowIndex: rowIndex,
    columnIndex: columnIndex,
    cellValue: cellValue,
    worksheetMetadata: worksheetMetadata,
  )?.formula;

  Object? _cellValueWithFormulaCache({
    required int rowIndex,
    required int columnIndex,
    required excel.CellValue? cellValue,
    required XlsxWorksheetMetadata? worksheetMetadata,
  }) {
    final formula = _formulaMetadataForCell(
      rowIndex: rowIndex,
      columnIndex: columnIndex,
      cellValue: cellValue,
      worksheetMetadata: worksheetMetadata,
    );
    if (formula != null) return formula.cachedValue;
    return _cellValue(cellValue);
  }

  DateTime _adjustDateSystem(DateTime value) => _date1904 == true
      ? value.add(const Duration(days: 1462))
      : value;

  Object? _cellValue(excel.CellValue? value) => switch (value) {
    null => null,
    excel.TextCellValue() => value.value.text,
    excel.IntCellValue() => value.value,
    excel.DoubleCellValue() => value.value,
    excel.BoolCellValue() => value.value,
    excel.DateCellValue() => _date1904 == null
        ? null
        : excel.DateCellValue.fromDateTime(
            _adjustDateSystem(value.asDateTimeUtc()),
          ),
    excel.DateTimeCellValue() => _date1904 == null
        ? null
        : excel.DateTimeCellValue.fromDateTime(
            _adjustDateSystem(value.asDateTimeUtc()),
          ),
    excel.TimeCellValue() => value.asDuration(),
    // Formula text is provenance, not a shift assignment. If OOXML has no
    // cached result, retain null rather than parsing the expression as data.
    excel.FormulaCellValue() => null,
  };
}

class ExcelReaderException implements Exception {
  const ExcelReaderException(this.error);

  final ImportError error;

  @override
  String toString() => error.message;
}
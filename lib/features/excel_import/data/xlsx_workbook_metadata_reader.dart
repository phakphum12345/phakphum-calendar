import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../domain/worksheet_info.dart';

class XlsxWorksheetMetadata {
  const XlsxWorksheetMetadata({
    this.visibility = WorksheetVisibility.unknown,
    this.hiddenRowIndexes = const [],
    this.hiddenColumnIndexes = const [],
    this.formulaCellsByA1 = const {},
    this.cellTypesByA1 = const {},
  });

  final WorksheetVisibility visibility;
  final List<int> hiddenRowIndexes;
  final List<int> hiddenColumnIndexes;
  final Map<String, XlsxFormulaCellMetadata> formulaCellsByA1;
  final Map<String, String> cellTypesByA1;
}

class XlsxFormulaCellMetadata {
  const XlsxFormulaCellMetadata({
    required this.formula,
    required this.cachedValue,
    required this.cellType,
    this.isDateFormatted,
  });

  final String formula;
  final Object? cachedValue;
  final String? cellType;
  /// Null means number-format metadata is unavailable or malformed.
  final bool? isDateFormatted;
}


class XlsxDefinedNameMetadata {
  const XlsxDefinedNameMetadata({
    required this.name,
    required this.formula,
    this.localSheetId,
    this.hidden = false,
  });

  final String name;
  final String formula;
  final int? localSheetId;
  final bool hidden;
}

class XlsxThreadedCommentSummary {
  XlsxThreadedCommentSummary({
    required this.worksheetName,
    required this.partName,
    required Map<String, int> countsByA1,
  }) : countsByA1 = Map.unmodifiable(countsByA1);

  final String worksheetName;
  final String partName;
  /// Number of threaded-comment entries at each original worksheet cell.
  /// Comment text and person identifiers are intentionally not copied here.
  final Map<String, int> countsByA1;
}

class XlsxCellNoteSummary {
  XlsxCellNoteSummary({
    required this.worksheetName,
    required this.partName,
    required Map<String, int> countsByA1,
  }) : countsByA1 = Map.unmodifiable(countsByA1);

  final String worksheetName;
  final String partName;
  /// Legacy cell-note locations/counts only; text and author names are omitted.
  final Map<String, int> countsByA1;
}

class XlsxWorkbookMetadataReadResult {
  XlsxWorkbookMetadataReadResult({
    required Map<String, XlsxWorksheetMetadata> worksheets,
    this.date1904,
    List<XlsxDefinedNameMetadata> definedNames = const [],
    List<XlsxThreadedCommentSummary> threadedComments = const [],
    List<XlsxCellNoteSummary> cellNotes = const [],
    List<String> warnings = const [],
  }) : worksheets = Map.unmodifiable(worksheets),
       definedNames = List.unmodifiable(definedNames),
       threadedComments = List.unmodifiable(threadedComments),
       cellNotes = List.unmodifiable(cellNotes),
       warnings = List.unmodifiable(warnings);

  final Map<String, XlsxWorksheetMetadata> worksheets;
  /// Null means the workbook properties could not be established.
  final bool? date1904;
  final List<XlsxDefinedNameMetadata> definedNames;
  /// Source-cell locations/counts only; no author IDs or comment text.
  final List<XlsxThreadedCommentSummary> threadedComments;
  /// Legacy cell-note source coordinates/counts without note text or authors.
  final List<XlsxCellNoteSummary> cellNotes;
  final List<String> warnings;
}

/// Reads worksheet visibility and hidden row/column state directly from OOXML.
/// The excel package's Sheet API does not expose these workbook-level properties.
/// Unknown metadata is retained as unknown and never treated as visible.
class XlsxWorkbookMetadataReader {
  const XlsxWorkbookMetadataReader();

  static const _maxMetadataEntryBytes = 2 * 1024 * 1024;
  static const _maxTotalMetadataBytes = 16 * 1024 * 1024;
  static const _maxMetadataEntries = 512;
  static const _maxArchiveEntries = 2048;
  static const _relationshipNamespace =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _packageRelationshipNamespace =
      'http://schemas.openxmlformats.org/package/2006/relationships';

  XlsxWorkbookMetadataReadResult read(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final entries = <String, String>{};
      final extractionWarnings = <String>[];
      var inspectedEntries = 0;
      var decodedMetadataEntries = 0;
      var totalMetadataBytes = 0;
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        if (inspectedEntries >= _maxArchiveEntries) {
          extractionWarnings.add(
            'Workbook มี package entries เกินขีดจำกัด $_maxArchiveEntries; '
            'metadata ที่เหลือจะไม่ถูกอ่าน',
          );
          break;
        }
        inspectedEntries++;
        // Keep package-part names even when the content is binary or exceeds
        // the metadata budget, so unsupported embedded evidence is surfaced.
        entries['__part__/${entry.name}'] = '';
        if (!_isMetadataXmlPart(entry.name)) continue;
        if (decodedMetadataEntries >= _maxMetadataEntries) {
          extractionWarnings.add(
            'Workbook มี metadata XML เกินขีดจำกัด $_maxMetadataEntries entries',
          );
          continue;
        }
        if (entry.size > _maxMetadataEntryBytes) {
          extractionWarnings.add(
            'ข้าม metadata part ${entry.name} เพราะมีขนาดเกิน $_maxMetadataEntryBytes bytes',
          );
          continue;
        }
        if (totalMetadataBytes + entry.size > _maxTotalMetadataBytes) {
          extractionWarnings.add(
            'หยุดอ่าน metadata XML เมื่อเกินงบรวม $_maxTotalMetadataBytes bytes',
          );
          continue;
        }
        final content = entry.content;
        if (content is! List<int>) continue;
        try {
          entries[entry.name] = utf8.decode(content, allowMalformed: false);
          decodedMetadataEntries++;
          totalMetadataBytes += content.length;
        } on FormatException {
          extractionWarnings.add(
            'metadata part ${entry.name} ไม่ใช่ UTF-8 ที่อ่านได้; คงค่าเป็น unknown',
          );
        }
      }
      final result = readEntries(entries);
      return XlsxWorkbookMetadataReadResult(
        worksheets: result.worksheets,
        date1904: result.date1904,
        definedNames: result.definedNames,
        threadedComments: result.threadedComments,
        cellNotes: result.cellNotes,
        warnings: [...extractionWarnings, ...result.warnings],
      );
    } on Object {
      return _unknownMetadataResult();
    }
  }


  bool _isMetadataXmlPart(String name) =>
      name == 'xl/workbook.xml' ||
      name == 'xl/_rels/workbook.xml.rels' ||
      name == 'xl/sharedStrings.xml' ||
      name == 'xl/styles.xml' ||
      (name.startsWith('xl/worksheets/') && name.endsWith('.xml')) ||
      (name.startsWith('xl/worksheets/_rels/') && name.endsWith('.rels')) ||
      (name.startsWith('xl/drawings/') && name.endsWith('.xml')) ||
      (name.startsWith('xl/threadedComments/') && name.endsWith('.xml')) ||
      (name.startsWith('xl/comments') && name.endsWith('.xml')) ||
      name == 'xl/persons/person.xml';

  /// Parses the small OOXML metadata entries after package extraction. Keeping
  /// this boundary separate makes relationship and coordinate logic testable
  /// without synthesizing or mutating complete XLSX workbooks.
  XlsxWorkbookMetadataReadResult readEntries(Map<String, String> entries) {
    try {
      final workbookXml = entries['xl/workbook.xml'];
      if (workbookXml == null) {
        return XlsxWorkbookMetadataReadResult(
          worksheets: const {},
          warnings: const [
            'ไม่พบหรือไม่สามารถอ่าน xl/workbook.xml เพื่อยืนยัน Worksheet metadata ได้',
          ],
        );
      }

      final workbook = XmlDocument.parse(workbookXml);
      final sheetElements = _elements(workbook, 'sheet').toList();
      if (sheetElements.isEmpty) {
        return XlsxWorkbookMetadataReadResult(
          worksheets: const {},
          warnings: const [
            'ไม่พบรายการ Worksheet ใน xl/workbook.xml; สถานะ metadata จะเป็น unknown',
          ],
        );
      }

      final warnings = <String>[];
      final workbookProperties = _elements(workbook, 'workbookPr').toList();
      bool? date1904 = false;
      if (workbookProperties.length > 1) {
        warnings.add('พบ workbookPr ซ้ำหลายรายการ; ไม่สามารถยืนยัน date1904 ได้');
        date1904 = null;
      } else if (workbookProperties.isNotEmpty) {
        final rawDate1904 = workbookProperties.single.getAttribute('date1904');
        if (rawDate1904 != null) {
          date1904 = _parseBoolean(rawDate1904);
          if (date1904 == null) {
            warnings.add('workbookPr/@date1904 มีค่าที่ไม่ถูกต้อง; date system คงเป็น unknown');
          }
        }
      }
      final definedNames = _readDefinedNames(workbook, warnings);
      final threadedComments = <XlsxThreadedCommentSummary>[];
      final cellNotes = <XlsxCellNoteSummary>[];
      final dateStyleIndexes = _readDateStyleIndexes(entries);
      _addUnsupportedPartWarnings(entries, warnings);
      final sharedStrings = _readSharedStrings(entries, warnings);
      final relationships = _readWorksheetRelationships(entries, warnings);
      final worksheets = <String, XlsxWorksheetMetadata>{};

      for (final sheet in sheetElements) {
        final name = sheet.getAttribute('name')?.trim() ?? '';
        if (name.isEmpty) {
          warnings.add('พบ Worksheet ที่ไม่มีชื่อใน workbook metadata');
          continue;
        }

        final visibility = switch (sheet.getAttribute('state')) {
          null || 'visible' => WorksheetVisibility.visible,
          'hidden' => WorksheetVisibility.hidden,
          'veryHidden' => WorksheetVisibility.veryHidden,
          _ => WorksheetVisibility.unknown,
        };
        if (visibility == WorksheetVisibility.unknown) {
          warnings.add('Worksheet "$name" มีค่า visibility ที่ไม่รู้จัก');
        }

        final relationshipId = _relationshipId(sheet);
        final target = relationshipId == null
            ? null
            : relationships[relationshipId];
        if (target == null) {
          worksheets[name] = XlsxWorksheetMetadata(visibility: visibility);
          warnings.add(
            'Worksheet "$name" อ่านสถานะ hidden row/column ไม่ได้; '
            'ยังคงเก็บ Worksheet ไว้โดยไม่เดาตำแหน่ง',
          );
          continue;
        }

        final worksheetPath = _resolveWorksheetTarget(target);
        final sheetThreadedComments = _readThreadedCommentSummaries(
          entries,
          worksheetPath,
          name,
          warnings,
        );
        threadedComments.addAll(sheetThreadedComments);
        final sheetCellNotes = _readLegacyCellNoteSummaries(
          entries,
          worksheetPath,
          name,
          warnings,
        );
        cellNotes.addAll(sheetCellNotes);
        for (final summary in sheetCellNotes) {
          final locations = summary.countsByA1.entries
              .map((entry) => '${entry.key} (${entry.value} รายการ)')
              .join(', ');
          if (locations.isNotEmpty) {
            warnings.add(
              'Worksheet "${summary.worksheetName}" มี legacy cell notes '
              'ที่ตำแหน่ง $locations; ยังไม่ใช้ข้อความหรือผู้เขียนเป็นข้อมูลเวร',
            );
          }
        }
        for (final summary in sheetThreadedComments) {
          final locations = summary.countsByA1.entries
              .map((entry) => '${entry.key} (${entry.value} รายการ)')
              .join(', ');
          if (locations.isNotEmpty) {
            warnings.add(
              'Worksheet "${summary.worksheetName}" มี threaded comments '
              'ที่ตำแหน่ง $locations; ยังไม่ใช้ข้อความหรือผู้เขียนเป็นข้อมูลเวร',
            );
          }
        }
        final worksheetXml = entries[worksheetPath];
        if (worksheetXml == null) {
          worksheets[name] = XlsxWorksheetMetadata(visibility: visibility);
          warnings.add(
            'Worksheet "$name" อ่าน XML metadata ไม่ได้จาก $worksheetPath',
          );
          continue;
        }

        try {
          final document = XmlDocument.parse(worksheetXml);
          final hiddenRows = <int>[];
          final hiddenColumns = <int>[];
          final cellTypes = _readCellTypes(document);
          final formulaCells = _readFormulaCells(
            document,
            sharedStrings,
            dateStyleIndexes,
            date1904,
            warnings,
            name,
          );
          for (final row in _elements(document, 'row')) {
            if (!_isTrue(row.getAttribute('hidden'))) continue;
            final rowNumber = int.tryParse(row.getAttribute('r') ?? '');
            if (rowNumber == null || rowNumber < 1) {
              warnings.add(
                'Worksheet "$name" มี hidden row ที่ไม่ระบุพิกัดต้นฉบับ',
              );
              continue;
            }
            hiddenRows.add(rowNumber - 1);
          }
          for (final column in _elements(document, 'col')) {
            if (!_isTrue(column.getAttribute('hidden'))) continue;
            final first = int.tryParse(column.getAttribute('min') ?? '');
            final last = int.tryParse(column.getAttribute('max') ?? '');
            if (first == null ||
                last == null ||
                first < 1 ||
                last < first ||
                last > 16384) {
              warnings.add(
                'Worksheet "$name" มี hidden column range ที่ไม่ถูกต้อง',
              );
              continue;
            }
            for (var index = first - 1; index < last; index++) {
              hiddenColumns.add(index);
            }
          }
          worksheets[name] = XlsxWorksheetMetadata(
            visibility: visibility,
            hiddenRowIndexes: List.unmodifiable(
              hiddenRows.toSet().toList()..sort(),
            ),
            hiddenColumnIndexes: List.unmodifiable(
              hiddenColumns.toSet().toList()..sort(),
            ),
            formulaCellsByA1: Map.unmodifiable(formulaCells),
            cellTypesByA1: Map.unmodifiable(cellTypes),
          );
        } on Object {
          worksheets[name] = XlsxWorksheetMetadata(visibility: visibility);
          warnings.add(
            'Worksheet "$name" มี XML metadata ที่อ่านไม่ได้; '
            'สถานะ hidden row/column เป็น unknown',
          );
        }
      }

      return XlsxWorkbookMetadataReadResult(
        worksheets: worksheets,
        date1904: date1904,
        definedNames: definedNames,
        threadedComments: threadedComments,
        cellNotes: cellNotes,
        warnings: warnings,
      );
    } on Object {
      return _unknownMetadataResult();
    }
  }

  XlsxWorkbookMetadataReadResult _unknownMetadataResult() =>
      XlsxWorkbookMetadataReadResult(
        worksheets: const {},
        warnings: const [
          'ไม่สามารถตรวจสอบ OOXML worksheet metadata ได้; '
          'สถานะที่อ่านไม่ได้จะคงเป็น unknown',
        ],
      );




  List<XlsxCellNoteSummary> _readLegacyCellNoteSummaries(
    Map<String, String> entries,
    String worksheetPath,
    String worksheetName,
    List<String> warnings,
  ) {
    final pathParts = worksheetPath.split('/');
    final worksheetFileName = pathParts.removeLast();
    final relationshipsPath =
        '${pathParts.join('/')}/_rels/$worksheetFileName.rels';
    final relationshipsXml = entries[relationshipsPath];
    if (relationshipsXml == null) return const [];

    try {
      final relationshipsDocument = XmlDocument.parse(relationshipsXml);
      final summaries = <XlsxCellNoteSummary>[];
      for (final relationship in _elements(
        relationshipsDocument,
        'Relationship',
      )) {
        if (relationship.getAttribute('Type')?.endsWith('/comments') != true) {
          continue;
        }
        final target = relationship.getAttribute('Target');
        if (target == null || target.isEmpty) {
          warnings.add(
            'Worksheet "$worksheetName" มี comments relationship ที่ไม่มี Target',
          );
          continue;
        }
        final partName = _resolvePackageRelationshipTarget(
          pathParts.join('/'),
          target,
        );
        final xml = entries[partName];
        if (xml == null) {
          warnings.add(
            'Worksheet "$worksheetName" อ้าง cell notes part $partName ที่อ่านไม่ได้',
          );
          continue;
        }
        try {
          final document = XmlDocument.parse(xml);
          final countsByA1 = <String, int>{};
          for (final comment in _elements(document, 'comment')) {
            final reference = comment.getAttribute('ref')?.trim().toUpperCase();
            final letterCount = reference?.codeUnits
                    .takeWhile((unit) => unit >= 65 && unit <= 90)
                    .length ??
                0;
            final rowText = reference == null
                ? ''
                : reference.substring(letterCount);
            final rowNumber = int.tryParse(rowText);
            if (reference == null ||
                letterCount < 1 ||
                letterCount > 3 ||
                rowNumber == null ||
                rowNumber < 1 ||
                rowText != rowNumber.toString()) {
              warnings.add(
                'Cell note ใน $partName ไม่มี source-cell reference ที่ถูกต้อง',
              );
              continue;
            }
            countsByA1.update(
              reference,
              (count) => count + 1,
              ifAbsent: () => 1,
            );
          }
          summaries.add(
            XlsxCellNoteSummary(
              worksheetName: worksheetName,
              partName: partName,
              countsByA1: countsByA1,
            ),
          );
        } on Object {
          warnings.add(
            'อ่าน cell notes part $partName ไม่ได้; ตำแหน่งและเนื้อหาคงเป็น unknown',
          );
        }
      }
      return List.unmodifiable(summaries);
    } on Object {
      warnings.add(
        'Worksheet "$worksheetName" มี relationships metadata ที่อ่านไม่ได้; '
        'ไม่สามารถยืนยัน cell-note source-cell mapping',
      );
      return const [];
    }
  }

  List<XlsxThreadedCommentSummary> _readThreadedCommentSummaries(
    Map<String, String> entries,
    String worksheetPath,
    String worksheetName,
    List<String> warnings,
  ) {
    final pathParts = worksheetPath.split('/');
    final worksheetFileName = pathParts.removeLast();
    final relationshipsPath =
        '${pathParts.join('/')}/_rels/$worksheetFileName.rels';
    final relationshipsXml = entries[relationshipsPath];
    if (relationshipsXml == null) {
      return const [];
    }

    try {
      final relationshipsDocument = XmlDocument.parse(relationshipsXml);
      final summaries = <XlsxThreadedCommentSummary>[];
      for (final relationship in _elements(
        relationshipsDocument,
        'Relationship',
      )) {
        if (relationship.getAttribute('Type')?.endsWith(
              '/threadedComment',
            ) !=
            true) {
          continue;
        }
        final target = relationship.getAttribute('Target');
        if (target == null || target.isEmpty) {
          warnings.add(
            'Worksheet "$worksheetName" มี threaded-comment relationship '
            'ที่ไม่มี Target',
          );
          continue;
        }
        final partName = _resolvePackageRelationshipTarget(
          pathParts.join('/'),
          target,
        );
        final xml = entries[partName];
        if (xml == null) {
          warnings.add(
            'Worksheet "$worksheetName" อ้าง threaded comments part '
            '$partName ที่อ่านไม่ได้',
          );
          continue;
        }

        try {
          final document = XmlDocument.parse(xml);
          final countsByA1 = <String, int>{};
          for (final comment in _elements(document, 'threadedComment')) {
            final reference = comment.getAttribute('ref')?.trim().toUpperCase();
            final letterCount = reference?.codeUnits
                    .takeWhile((unit) => unit >= 65 && unit <= 90)
                    .length ??
                0;
            final rowText = reference == null
                ? ''
                : reference.substring(letterCount);
            final rowNumber = int.tryParse(rowText);
            if (reference == null ||
                letterCount < 1 ||
                letterCount > 3 ||
                rowNumber == null ||
                rowNumber < 1 ||
                rowText != rowNumber.toString()) {
              warnings.add(
                'Threaded comment ใน $partName ไม่มี source-cell reference ที่ถูกต้อง',
              );
              continue;
            }
            countsByA1.update(
              reference,
              (count) => count + 1,
              ifAbsent: () => 1,
            );
          }
          summaries.add(
            XlsxThreadedCommentSummary(
              worksheetName: worksheetName,
              partName: partName,
              countsByA1: countsByA1,
            ),
          );
        } on Object {
          warnings.add(
            'อ่าน threaded comments part $partName ไม่ได้; '
            'คงตำแหน่งและเนื้อหาเป็น unknown',
          );
        }
      }
      return List.unmodifiable(summaries);
    } on Object {
      warnings.add(
        'Worksheet "$worksheetName" มี relationships metadata ที่อ่านไม่ได้; '
        'ไม่สามารถยืนยัน threaded comments source-cell mapping',
      );
      return const [];
    }
  }

  String _resolvePackageRelationshipTarget(String basePath, String target) {
    final parts = target.startsWith('/')
        ? <String>[]
        : basePath.split('/');
    final source = target.startsWith('/') ? target.substring(1) : target;
    for (final part in source.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return parts.join('/');
  }

  List<XlsxDefinedNameMetadata> _readDefinedNames(
    XmlDocument workbook,
    List<String> warnings,
  ) {
    final result = <XlsxDefinedNameMetadata>[];
    for (final element in _elements(workbook, 'definedName')) {
      final name = element.getAttribute('name')?.trim() ?? '';
      if (name.isEmpty) {
        warnings.add('พบ definedName ที่ไม่มีชื่อ; เก็บรายการนี้เป็น unknown');
        continue;
      }
      result.add(
        XlsxDefinedNameMetadata(
          name: name,
          formula: element.innerText,
          localSheetId: int.tryParse(element.getAttribute('localSheetId') ?? ''),
          hidden: _isTrue(element.getAttribute('hidden')),
        ),
      );
    }
    return List.unmodifiable(result);
  }

  void _addUnsupportedPartWarnings(
    Map<String, String> entries,
    List<String> warnings,
  ) {
    final names = entries.keys
        .map((name) => name.startsWith('__part__/') ? name.substring(9) : name)
        .toList();
    if (names.any((name) => name.startsWith('xl/comments'))) {
      warnings.add('Workbook มี comments/notes; ตำแหน่งและเนื้อหายังไม่ถูกนำเข้าเป็น roster evidence');
    }
    // Empty drawing containers are common in generated workbooks and do not
    // represent source content. Warn only when a drawing contains an anchor or
    // drawable object, or when its XML is unavailable/malformed (unknown).
    final drawingParts = names
        .where(
          (name) => name.startsWith('xl/drawings/') && name.endsWith('.xml'),
        )
        .toList();
    var hasDrawingEvidence = false;
    for (final partName in drawingParts) {
      final xml = entries[partName];
      if (xml == null) {
        hasDrawingEvidence = true;
        continue;
      }
      try {
        final document = XmlDocument.parse(xml);
        const evidenceElements = {
          'twoCellAnchor',
          'oneCellAnchor',
          'absoluteAnchor',
          'pic',
          'graphicFrame',
          'sp',
          'cxnSp',
          'grpSp',
          'contentPart',
        };
        if (document.descendants.whereType<XmlElement>().any(
          (element) => evidenceElements.contains(element.name.local),
        )) {
          hasDrawingEvidence = true;
        }
      } on Object {
        hasDrawingEvidence = true;
      }
    }
    if (hasDrawingEvidence) {
      warnings.add(
        'Workbook มี drawing anchors/objects หรือ drawing metadata ที่อ่านไม่ได้; '
        'ยังไม่ถูกแปลงเป็น source-cell evidence',
      );
    }
    if (names.any((name) => name.startsWith('xl/media/'))) {
      warnings.add('Workbook มี embedded media; ภาพภายใน Worksheet ยังไม่ถูก OCR อัตโนมัติ');
    }
    if (names.any((name) => name.startsWith('xl/tables/'))) {
      warnings.add('Workbook มี Excel tables; table definitions ยังไม่ถูกใช้เป็น roster semantics');
    }
    if (names.any((name) => name.startsWith('xl/externalLinks/'))) {
      warnings.add('Workbook มี external links; ไม่ดึงข้อมูลจากแหล่งภายนอก');
    }
  }

  Map<String, String> _readSharedStrings(
    Map<String, String> entries,
    List<String> warnings,
  ) {
    final xml = entries['xl/sharedStrings.xml'];
    if (xml == null) return const {};
    try {
      final document = XmlDocument.parse(xml);
      final values = <String, String>{};
      final items = _elements(document, 'si').toList();
      for (var index = 0; index < items.length; index++) {
        values['$index'] = _elements(items[index], 't')
            .map((element) => element.innerText)
            .join();
      }
      return values;
    } on Object {
      warnings.add('sharedStrings.xml อ่านไม่ได้; formula cached shared-string values จะคงเป็น unknown');
      return const {};
    }
  }



  Set<int>? _readDateStyleIndexes(Map<String, String> entries) {
    final xml = entries['xl/styles.xml'];
    if (xml == null) return null;
    const builtInDateFormatIds = {
      14, 15, 16, 17, 22, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36,
      50, 51, 52, 53, 54, 55, 56, 57, 58,
    };
    try {
      final document = XmlDocument.parse(xml);
      final customFormats = <int, String>{};
      for (final format in _elements(document, 'numFmt')) {
        final id = int.tryParse(format.getAttribute('numFmtId') ?? '');
        if (id != null) {
          customFormats[id] = format.getAttribute('formatCode') ?? '';
        }
      }
      final cellXfs = _elements(document, 'cellXfs').toList();
      if (cellXfs.isEmpty) return null;
      final dateStyles = <int>{};
      final formats = _elements(cellXfs.first, 'xf').toList();
      for (var index = 0; index < formats.length; index++) {
        final id = int.tryParse(formats[index].getAttribute('numFmtId') ?? '0') ?? 0;
        final customCode = customFormats[id];
        if (builtInDateFormatIds.contains(id) ||
            (customCode != null && _looksLikeDateFormat(customCode))) {
          dateStyles.add(index);
        }
      }
      return Set.unmodifiable(dateStyles);
    } on Object {
      return null;
    }
  }

  bool _looksLikeDateFormat(String formatCode) {
    final normalized = formatCode
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\\.'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '');
    final hasYearOrDay = RegExp(r'[yd]', caseSensitive: false).hasMatch(normalized);
    final hasMonth = RegExp(r'm{1,4}', caseSensitive: false).hasMatch(normalized);
    final hasDateSeparator = RegExp(r'[/.-]').hasMatch(normalized);
    final hasTimeToken = RegExp(r'[hs]', caseSensitive: false).hasMatch(normalized);
    return hasYearOrDay || (hasMonth && hasDateSeparator && !hasTimeToken);
  }

  Map<String, String> _readCellTypes(XmlDocument document) {
    final result = <String, String>{};
    for (final cell in _elements(document, 'c')) {
      final address = cell.getAttribute('r')?.toUpperCase();
      if (address == null || address.isEmpty) continue;
      result[address] = cell.getAttribute('t') ?? 'n';
    }
    return result;
  }

  Map<String, XlsxFormulaCellMetadata> _readFormulaCells(
    XmlDocument document,
    Map<String, String> sharedStrings,
    Set<int>? dateStyleIndexes,
    bool? date1904,
    List<String> warnings,
    String worksheetName,
  ) {
    final result = <String, XlsxFormulaCellMetadata>{};
    for (final cell in _elements(document, 'c')) {
      final address = cell.getAttribute('r')?.toUpperCase();
      final formula = _directChildText(cell, 'f');
      if (address == null || address.isEmpty || formula == null) continue;
      final rawCache = _directChildText(cell, 'v');
      final cellType = cell.getAttribute('t');
      final styleIndex = int.tryParse(cell.getAttribute('s') ?? '0') ?? 0;
      final bool? isDateFormatted = dateStyleIndexes?.contains(styleIndex);
      Object? cachedValue;
      if (rawCache != null && rawCache.isNotEmpty) {
        switch (cellType) {
          case 'str':
          case 'inlineStr':
            cachedValue = rawCache;
          case 's':
            cachedValue = sharedStrings[rawCache];
            if (cachedValue == null) {
              warnings.add('Worksheet "$worksheetName" formula $address อ้าง shared string ที่อ่านไม่ได้');
            }
          case 'b':
            if (rawCache == '1' || rawCache.toLowerCase() == 'true') {
              cachedValue = true;
            } else if (rawCache == '0' || rawCache.toLowerCase() == 'false') {
              cachedValue = false;
            } else {
              warnings.add('Worksheet "$worksheetName" formula $address มี boolean cache ที่ไม่ถูกต้อง');
            }
          case 'e':
            cachedValue = rawCache;
          default:
            cachedValue = int.tryParse(rawCache) ?? double.tryParse(rawCache);
            if (cachedValue is num && isDateFormatted == null) {
              warnings.add('Worksheet "$worksheetName" formula $address มี numeric cache แต่ไม่ทราบ number format; ไม่ใช้เป็นค่า roster');
              cachedValue = null;
            } else if (cachedValue is num && isDateFormatted == true) {
              if (date1904 == null) {
                warnings.add('Worksheet "$worksheetName" formula $address เป็นวันที่แต่ไม่ทราบ date system');
                cachedValue = null;
              } else {
                final epoch = date1904
                    ? DateTime.utc(1904, 1, 1)
                    : DateTime.utc(1899, 12, 30);
                final serialDays = cachedValue.toDouble();
                cachedValue = epoch.add(
                  Duration(microseconds: (serialDays * Duration.microsecondsPerDay).round()),
                );
              }
            }
            if (cachedValue == null) {
              warnings.add('Worksheet "$worksheetName" formula $address มี cached value ที่ไม่รู้จัก');
            }
        }
      } else {
        warnings.add('Worksheet "$worksheetName" formula $address ไม่มี cached result; จะไม่ใช้สูตรแทนค่าผลลัพธ์');
      }
      result[address] = XlsxFormulaCellMetadata(
        formula: formula,
        cachedValue: cachedValue,
        cellType: cellType,
        isDateFormatted: isDateFormatted,
      );
    }
    return result;
  }

  String? _directChildText(XmlElement parent, String localName) {
    for (final child in parent.children) {
      if (child is XmlElement && child.name.local == localName) {
        return child.innerText;
      }
    }
    return null;
  }

  Map<String, String> _readWorksheetRelationships(
    Map<String, String> entries,
    List<String> warnings,
  ) {
    final xml = entries['xl/_rels/workbook.xml.rels'];
    if (xml == null) {
      warnings.add(
        'ไม่พบ workbook relationships; ไม่สามารถยืนยัน hidden row/column ได้',
      );
      return const {};
    }

    final document = XmlDocument.parse(xml);
    final result = <String, String>{};
    for (final relationship in _elements(document, 'Relationship')) {
      if (relationship.name.namespaceUri != _packageRelationshipNamespace) {
        continue;
      }
      final id = relationship.getAttribute('Id');
      final target = relationship.getAttribute('Target');
      if (id == null || target == null || id.isEmpty || target.isEmpty) {
        continue;
      }
      result[id] = target;
    }
    return result;
  }

  String? _relationshipId(XmlElement sheet) {
    for (final attribute in sheet.attributes) {
      if (attribute.name.local == 'id' &&
          attribute.name.namespaceUri == _relationshipNamespace) {
        return attribute.value;
      }
    }
    return null;
  }

  String _resolveWorksheetTarget(String target) {
    final source = target.startsWith('/')
        ? target.substring(1)
        : target.startsWith('xl/')
        ? target
        : 'xl/$target';
    final parts = <String>[];
    for (final part in source.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return parts.join('/');
  }

  Iterable<XmlElement> _elements(XmlNode root, String localName) sync* {
    for (final node in root.descendants) {
      if (node is XmlElement && node.name.local == localName) {
        yield node;
      }
    }
  }

  bool _isTrue(String? value) => _parseBoolean(value) == true;

  bool? _parseBoolean(String? value) => switch (value?.toLowerCase()) {
    '1' || 'true' || 'on' => true,
    '0' || 'false' || 'off' => false,
    null => false,
    _ => null,
  };
}

).hasMatch(name)) ||
      name == 'xl/persons/person.xml';

  /// Parses the small OOXML metadata entries after package extraction. Keeping
  /// this boundary separate makes relationship and coordinate logic testable
  /// without synthesizing or mutating complete XLSX workbooks.
  XlsxWorkbookMetadataReadResult readEntries(Map<String, String> entries) {
    try {
      final workbookXml = entries['xl/workbook.xml'];
      if (workbookXml == null) {
        return XlsxWorkbookMetadataReadResult(
          worksheets: const {},
          warnings: const [
            'ไม่พบหรือไม่สามารถอ่าน xl/workbook.xml เพื่อยืนยัน Worksheet metadata ได้',
          ],
        );
      }

      final workbook = XmlDocument.parse(workbookXml);
      final sheetElements = _elements(workbook, 'sheet').toList();
      if (sheetElements.isEmpty) {
        return XlsxWorkbookMetadataReadResult(
          worksheets: const {},
          warnings: const [
            'ไม่พบรายการ Worksheet ใน xl/workbook.xml; สถานะ metadata จะเป็น unknown',
          ],
        );
      }

      final warnings = <String>[];
      final workbookProperties = _elements(workbook, 'workbookPr').toList();
      bool? date1904 = false;
      if (workbookProperties.length > 1) {
        warnings.add('พบ workbookPr ซ้ำหลายรายการ; ไม่สามารถยืนยัน date1904 ได้');
        date1904 = null;
      } else if (workbookProperties.isNotEmpty) {
        final rawDate1904 = workbookProperties.single.getAttribute('date1904');
        if (rawDate1904 != null) {
          date1904 = _parseBoolean(rawDate1904);
          if (date1904 == null) {
            warnings.add('workbookPr/@date1904 มีค่าที่ไม่ถูกต้อง; date system คงเป็น unknown');
          }
        }
      }
      final definedNames = _readDefinedNames(workbook, warnings);
      final threadedComments = <XlsxThreadedCommentSummary>[];
      final dateStyleIndexes = _readDateStyleIndexes(entries);
      _addUnsupportedPartWarnings(entries, warnings);
      final sharedStrings = _readSharedStrings(entries, warnings);
      final relationships = _readWorksheetRelationships(entries, warnings);
      final worksheets = <String, XlsxWorksheetMetadata>{};

      for (final sheet in sheetElements) {
        final name = sheet.getAttribute('name')?.trim() ?? '';
        if (name.isEmpty) {
          warnings.add('พบ Worksheet ที่ไม่มีชื่อใน workbook metadata');
          continue;
        }

        final visibility = switch (sheet.getAttribute('state')) {
          null || 'visible' => WorksheetVisibility.visible,
          'hidden' => WorksheetVisibility.hidden,
          'veryHidden' => WorksheetVisibility.veryHidden,
          _ => WorksheetVisibility.unknown,
        };
        if (visibility == WorksheetVisibility.unknown) {
          warnings.add('Worksheet "$name" มีค่า visibility ที่ไม่รู้จัก');
        }

        final relationshipId = _relationshipId(sheet);
        final target = relationshipId == null
            ? null
            : relationships[relationshipId];
        if (target == null) {
          worksheets[name] = XlsxWorksheetMetadata(visibility: visibility);
          warnings.add(
            'Worksheet "$name" อ่านสถานะ hidden row/column ไม่ได้; '
            'ยังคงเก็บ Worksheet ไว้โดยไม่เดาตำแหน่ง',
          );
          continue;
        }

        final worksheetPath = _resolveWorksheetTarget(target);
        final sheetThreadedComments = _readThreadedCommentSummaries(
          entries,
          worksheetPath,
          name,
          warnings,
        );
        threadedComments.addAll(sheetThreadedComments);
        for (final summary in sheetThreadedComments) {
          final locations = summary.countsByA1.entries
              .map((entry) => '${entry.key} (${entry.value} รายการ)')
              .join(', ');
          if (locations.isNotEmpty) {
            warnings.add(
              'Worksheet "${summary.worksheetName}" มี threaded comments '
              'ที่ตำแหน่ง $locations; ยังไม่ใช้ข้อความหรือผู้เขียนเป็นข้อมูลเวร',
            );
          }
        }
        final worksheetXml = entries[worksheetPath];
        if (worksheetXml == null) {
          worksheets[name] = XlsxWorksheetMetadata(visibility: visibility);
          warnings.add(
            'Worksheet "$name" อ่าน XML metadata ไม่ได้จาก $worksheetPath',
          );
          continue;
        }

        try {
          final document = XmlDocument.parse(worksheetXml);
          final hiddenRows = <int>[];
          final hiddenColumns = <int>[];
          final cellTypes = _readCellTypes(document);
          final formulaCells = _readFormulaCells(
            document,
            sharedStrings,
            dateStyleIndexes,
            date1904,
            warnings,
            name,
          );
          for (final row in _elements(document, 'row')) {
            if (!_isTrue(row.getAttribute('hidden'))) continue;
            final rowNumber = int.tryParse(row.getAttribute('r') ?? '');
            if (rowNumber == null || rowNumber < 1) {
              warnings.add(
                'Worksheet "$name" มี hidden row ที่ไม่ระบุพิกัดต้นฉบับ',
              );
              continue;
            }
            hiddenRows.add(rowNumber - 1);
          }
          for (final column in _elements(document, 'col')) {
            if (!_isTrue(column.getAttribute('hidden'))) continue;
            final first = int.tryParse(column.getAttribute('min') ?? '');
            final last = int.tryParse(column.getAttribute('max') ?? '');
            if (first == null ||
                last == null ||
                first < 1 ||
                last < first ||
                last > 16384) {
              warnings.add(
                'Worksheet "$name" มี hidden column range ที่ไม่ถูกต้อง',
              );
              continue;
            }
            for (var index = first - 1; index < last; index++) {
              hiddenColumns.add(index);
            }
          }
          worksheets[name] = XlsxWorksheetMetadata(
            visibility: visibility,
            hiddenRowIndexes: List.unmodifiable(
              hiddenRows.toSet().toList()..sort(),
            ),
            hiddenColumnIndexes: List.unmodifiable(
              hiddenColumns.toSet().toList()..sort(),
            ),
            formulaCellsByA1: Map.unmodifiable(formulaCells),
            cellTypesByA1: Map.unmodifiable(cellTypes),
          );
        } on Object {
          worksheets[name] = XlsxWorksheetMetadata(visibility: visibility);
          warnings.add(
            'Worksheet "$name" มี XML metadata ที่อ่านไม่ได้; '
            'สถานะ hidden row/column เป็น unknown',
          );
        }
      }

      return XlsxWorkbookMetadataReadResult(
        worksheets: worksheets,
        date1904: date1904,
        definedNames: definedNames,
        threadedComments: threadedComments,
        warnings: warnings,
      );
    } on Object {
      return _unknownMetadataResult();
    }
  }

  XlsxWorkbookMetadataReadResult _unknownMetadataResult() =>
      XlsxWorkbookMetadataReadResult(
        worksheets: const {},
        warnings: const [
          'ไม่สามารถตรวจสอบ OOXML worksheet metadata ได้; '
          'สถานะที่อ่านไม่ได้จะคงเป็น unknown',
        ],
      );



  List<XlsxThreadedCommentSummary> _readThreadedCommentSummaries(
    Map<String, String> entries,
    String worksheetPath,
    String worksheetName,
    List<String> warnings,
  ) {
    final pathParts = worksheetPath.split('/');
    final worksheetFileName = pathParts.removeLast();
    final relationshipsPath =
        '${pathParts.join('/')}/_rels/$worksheetFileName.rels';
    final relationshipsXml = entries[relationshipsPath];
    if (relationshipsXml == null) {
      return const [];
    }

    try {
      final relationshipsDocument = XmlDocument.parse(relationshipsXml);
      final summaries = <XlsxThreadedCommentSummary>[];
      for (final relationship in _elements(
        relationshipsDocument,
        'Relationship',
      )) {
        if (relationship.getAttribute('Type')?.endsWith(
              '/threadedComment',
            ) !=
            true) {
          continue;
        }
        final target = relationship.getAttribute('Target');
        if (target == null || target.isEmpty) {
          warnings.add(
            'Worksheet "$worksheetName" มี threaded-comment relationship '
            'ที่ไม่มี Target',
          );
          continue;
        }
        final partName = _resolvePackageRelationshipTarget(
          pathParts.join('/'),
          target,
        );
        final xml = entries[partName];
        if (xml == null) {
          warnings.add(
            'Worksheet "$worksheetName" อ้าง threaded comments part '
            '$partName ที่อ่านไม่ได้',
          );
          continue;
        }

        try {
          final document = XmlDocument.parse(xml);
          final countsByA1 = <String, int>{};
          for (final comment in _elements(document, 'threadedComment')) {
            final reference = comment.getAttribute('ref')?.trim().toUpperCase();
            final letterCount = reference?.codeUnits
                    .takeWhile((unit) => unit >= 65 && unit <= 90)
                    .length ??
                0;
            final rowText = reference == null
                ? ''
                : reference.substring(letterCount);
            final rowNumber = int.tryParse(rowText);
            if (reference == null ||
                letterCount < 1 ||
                letterCount > 3 ||
                rowNumber == null ||
                rowNumber < 1 ||
                rowText != rowNumber.toString()) {
              warnings.add(
                'Threaded comment ใน $partName ไม่มี source-cell reference ที่ถูกต้อง',
              );
              continue;
            }
            countsByA1.update(
              reference,
              (count) => count + 1,
              ifAbsent: () => 1,
            );
          }
          summaries.add(
            XlsxThreadedCommentSummary(
              worksheetName: worksheetName,
              partName: partName,
              countsByA1: countsByA1,
            ),
          );
        } on Object {
          warnings.add(
            'อ่าน threaded comments part $partName ไม่ได้; '
            'คงตำแหน่งและเนื้อหาเป็น unknown',
          );
        }
      }
      return List.unmodifiable(summaries);
    } on Object {
      warnings.add(
        'Worksheet "$worksheetName" มี relationships metadata ที่อ่านไม่ได้; '
        'ไม่สามารถยืนยัน threaded comments source-cell mapping',
      );
      return const [];
    }
  }

  String _resolvePackageRelationshipTarget(String basePath, String target) {
    final parts = target.startsWith('/')
        ? <String>[]
        : basePath.split('/');
    final source = target.startsWith('/') ? target.substring(1) : target;
    for (final part in source.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return parts.join('/');
  }

  List<XlsxDefinedNameMetadata> _readDefinedNames(
    XmlDocument workbook,
    List<String> warnings,
  ) {
    final result = <XlsxDefinedNameMetadata>[];
    for (final element in _elements(workbook, 'definedName')) {
      final name = element.getAttribute('name')?.trim() ?? '';
      if (name.isEmpty) {
        warnings.add('พบ definedName ที่ไม่มีชื่อ; เก็บรายการนี้เป็น unknown');
        continue;
      }
      result.add(
        XlsxDefinedNameMetadata(
          name: name,
          formula: element.innerText,
          localSheetId: int.tryParse(element.getAttribute('localSheetId') ?? ''),
          hidden: _isTrue(element.getAttribute('hidden')),
        ),
      );
    }
    return List.unmodifiable(result);
  }

  void _addUnsupportedPartWarnings(
    Map<String, String> entries,
    List<String> warnings,
  ) {
    final names = entries.keys
        .map((name) => name.startsWith('__part__/') ? name.substring(9) : name)
        .toList();
    if (names.any((name) => name.startsWith('xl/comments'))) {
      warnings.add('Workbook มี comments/notes; ตำแหน่งและเนื้อหายังไม่ถูกนำเข้าเป็น roster evidence');
    }
    // Empty drawing containers are common in generated workbooks and do not
    // represent source content. Warn only when a drawing contains an anchor or
    // drawable object, or when its XML is unavailable/malformed (unknown).
    final drawingParts = names
        .where(
          (name) => name.startsWith('xl/drawings/') && name.endsWith('.xml'),
        )
        .toList();
    var hasDrawingEvidence = false;
    for (final partName in drawingParts) {
      final xml = entries[partName];
      if (xml == null) {
        hasDrawingEvidence = true;
        continue;
      }
      try {
        final document = XmlDocument.parse(xml);
        const evidenceElements = {
          'twoCellAnchor',
          'oneCellAnchor',
          'absoluteAnchor',
          'pic',
          'graphicFrame',
          'sp',
          'cxnSp',
          'grpSp',
          'contentPart',
        };
        if (document.descendants.whereType<XmlElement>().any(
          (element) => evidenceElements.contains(element.name.local),
        )) {
          hasDrawingEvidence = true;
        }
      } on Object {
        hasDrawingEvidence = true;
      }
    }
    if (hasDrawingEvidence) {
      warnings.add(
        'Workbook มี drawing anchors/objects หรือ drawing metadata ที่อ่านไม่ได้; '
        'ยังไม่ถูกแปลงเป็น source-cell evidence',
      );
    }
    if (names.any((name) => name.startsWith('xl/media/'))) {
      warnings.add('Workbook มี embedded media; ภาพภายใน Worksheet ยังไม่ถูก OCR อัตโนมัติ');
    }
    if (names.any((name) => name.startsWith('xl/tables/'))) {
      warnings.add('Workbook มี Excel tables; table definitions ยังไม่ถูกใช้เป็น roster semantics');
    }
    if (names.any((name) => name.startsWith('xl/externalLinks/'))) {
      warnings.add('Workbook มี external links; ไม่ดึงข้อมูลจากแหล่งภายนอก');
    }
  }

  Map<String, String> _readSharedStrings(
    Map<String, String> entries,
    List<String> warnings,
  ) {
    final xml = entries['xl/sharedStrings.xml'];
    if (xml == null) return const {};
    try {
      final document = XmlDocument.parse(xml);
      final values = <String, String>{};
      final items = _elements(document, 'si').toList();
      for (var index = 0; index < items.length; index++) {
        values['$index'] = _elements(items[index], 't')
            .map((element) => element.innerText)
            .join();
      }
      return values;
    } on Object {
      warnings.add('sharedStrings.xml อ่านไม่ได้; formula cached shared-string values จะคงเป็น unknown');
      return const {};
    }
  }



  Set<int>? _readDateStyleIndexes(Map<String, String> entries) {
    final xml = entries['xl/styles.xml'];
    if (xml == null) return null;
    const builtInDateFormatIds = {
      14, 15, 16, 17, 22, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36,
      50, 51, 52, 53, 54, 55, 56, 57, 58,
    };
    try {
      final document = XmlDocument.parse(xml);
      final customFormats = <int, String>{};
      for (final format in _elements(document, 'numFmt')) {
        final id = int.tryParse(format.getAttribute('numFmtId') ?? '');
        if (id != null) {
          customFormats[id] = format.getAttribute('formatCode') ?? '';
        }
      }
      final cellXfs = _elements(document, 'cellXfs').toList();
      if (cellXfs.isEmpty) return null;
      final dateStyles = <int>{};
      final formats = _elements(cellXfs.first, 'xf').toList();
      for (var index = 0; index < formats.length; index++) {
        final id = int.tryParse(formats[index].getAttribute('numFmtId') ?? '0') ?? 0;
        final customCode = customFormats[id];
        if (builtInDateFormatIds.contains(id) ||
            (customCode != null && _looksLikeDateFormat(customCode))) {
          dateStyles.add(index);
        }
      }
      return Set.unmodifiable(dateStyles);
    } on Object {
      return null;
    }
  }

  bool _looksLikeDateFormat(String formatCode) {
    final normalized = formatCode
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\\.'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '');
    final hasYearOrDay = RegExp(r'[yd]', caseSensitive: false).hasMatch(normalized);
    final hasMonth = RegExp(r'm{1,4}', caseSensitive: false).hasMatch(normalized);
    final hasDateSeparator = RegExp(r'[/.-]').hasMatch(normalized);
    final hasTimeToken = RegExp(r'[hs]', caseSensitive: false).hasMatch(normalized);
    return hasYearOrDay || (hasMonth && hasDateSeparator && !hasTimeToken);
  }

  Map<String, String> _readCellTypes(XmlDocument document) {
    final result = <String, String>{};
    for (final cell in _elements(document, 'c')) {
      final address = cell.getAttribute('r')?.toUpperCase();
      if (address == null || address.isEmpty) continue;
      result[address] = cell.getAttribute('t') ?? 'n';
    }
    return result;
  }

  Map<String, XlsxFormulaCellMetadata> _readFormulaCells(
    XmlDocument document,
    Map<String, String> sharedStrings,
    Set<int>? dateStyleIndexes,
    bool? date1904,
    List<String> warnings,
    String worksheetName,
  ) {
    final result = <String, XlsxFormulaCellMetadata>{};
    for (final cell in _elements(document, 'c')) {
      final address = cell.getAttribute('r')?.toUpperCase();
      final formula = _directChildText(cell, 'f');
      if (address == null || address.isEmpty || formula == null) continue;
      final rawCache = _directChildText(cell, 'v');
      final cellType = cell.getAttribute('t');
      final styleIndex = int.tryParse(cell.getAttribute('s') ?? '0') ?? 0;
      final bool? isDateFormatted = dateStyleIndexes?.contains(styleIndex);
      Object? cachedValue;
      if (rawCache != null && rawCache.isNotEmpty) {
        switch (cellType) {
          case 'str':
          case 'inlineStr':
            cachedValue = rawCache;
          case 's':
            cachedValue = sharedStrings[rawCache];
            if (cachedValue == null) {
              warnings.add('Worksheet "$worksheetName" formula $address อ้าง shared string ที่อ่านไม่ได้');
            }
          case 'b':
            if (rawCache == '1' || rawCache.toLowerCase() == 'true') {
              cachedValue = true;
            } else if (rawCache == '0' || rawCache.toLowerCase() == 'false') {
              cachedValue = false;
            } else {
              warnings.add('Worksheet "$worksheetName" formula $address มี boolean cache ที่ไม่ถูกต้อง');
            }
          case 'e':
            cachedValue = rawCache;
          default:
            cachedValue = int.tryParse(rawCache) ?? double.tryParse(rawCache);
            if (cachedValue is num && isDateFormatted == null) {
              warnings.add('Worksheet "$worksheetName" formula $address มี numeric cache แต่ไม่ทราบ number format; ไม่ใช้เป็นค่า roster');
              cachedValue = null;
            } else if (cachedValue is num && isDateFormatted == true) {
              if (date1904 == null) {
                warnings.add('Worksheet "$worksheetName" formula $address เป็นวันที่แต่ไม่ทราบ date system');
                cachedValue = null;
              } else {
                final epoch = date1904
                    ? DateTime.utc(1904, 1, 1)
                    : DateTime.utc(1899, 12, 30);
                final serialDays = cachedValue.toDouble();
                cachedValue = epoch.add(
                  Duration(microseconds: (serialDays * Duration.microsecondsPerDay).round()),
                );
              }
            }
            if (cachedValue == null) {
              warnings.add('Worksheet "$worksheetName" formula $address มี cached value ที่ไม่รู้จัก');
            }
        }
      } else {
        warnings.add('Worksheet "$worksheetName" formula $address ไม่มี cached result; จะไม่ใช้สูตรแทนค่าผลลัพธ์');
      }
      result[address] = XlsxFormulaCellMetadata(
        formula: formula,
        cachedValue: cachedValue,
        cellType: cellType,
        isDateFormatted: isDateFormatted,
      );
    }
    return result;
  }

  String? _directChildText(XmlElement parent, String localName) {
    for (final child in parent.children) {
      if (child is XmlElement && child.name.local == localName) {
        return child.innerText;
      }
    }
    return null;
  }

  Map<String, String> _readWorksheetRelationships(
    Map<String, String> entries,
    List<String> warnings,
  ) {
    final xml = entries['xl/_rels/workbook.xml.rels'];
    if (xml == null) {
      warnings.add(
        'ไม่พบ workbook relationships; ไม่สามารถยืนยัน hidden row/column ได้',
      );
      return const {};
    }

    final document = XmlDocument.parse(xml);
    final result = <String, String>{};
    for (final relationship in _elements(document, 'Relationship')) {
      if (relationship.name.namespaceUri != _packageRelationshipNamespace) {
        continue;
      }
      final id = relationship.getAttribute('Id');
      final target = relationship.getAttribute('Target');
      if (id == null || target == null || id.isEmpty || target.isEmpty) {
        continue;
      }
      result[id] = target;
    }
    return result;
  }

  String? _relationshipId(XmlElement sheet) {
    for (final attribute in sheet.attributes) {
      if (attribute.name.local == 'id' &&
          attribute.name.namespaceUri == _relationshipNamespace) {
        return attribute.value;
      }
    }
    return null;
  }

  String _resolveWorksheetTarget(String target) {
    final source = target.startsWith('/')
        ? target.substring(1)
        : target.startsWith('xl/')
        ? target
        : 'xl/$target';
    final parts = <String>[];
    for (final part in source.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return parts.join('/');
  }

  Iterable<XmlElement> _elements(XmlNode root, String localName) sync* {
    for (final node in root.descendants) {
      if (node is XmlElement && node.name.local == localName) {
        yield node;
      }
    }
  }

  bool _isTrue(String? value) => _parseBoolean(value) == true;

  bool? _parseBoolean(String? value) => switch (value?.toLowerCase()) {
    '1' || 'true' || 'on' => true,
    '0' || 'false' || 'off' => false,
    null => false,
    _ => null,
  };
}


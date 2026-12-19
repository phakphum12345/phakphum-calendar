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
    this.drawingAnchors = const [],
  });

  final WorksheetVisibility visibility;
  final List<int> hiddenRowIndexes;
  final List<int> hiddenColumnIndexes;
  final Map<String, XlsxFormulaCellMetadata> formulaCellsByA1;
  final Map<String, String> cellTypesByA1;
  final List<WorksheetDrawingAnchorInfo> drawingAnchors;
}

enum XlsxNumberFormatKind { number, date, time, elapsedTime, dateTime, unknown }

class _XlsxNumberFormatDescriptor {
  const _XlsxNumberFormatDescriptor(
    this.sectionKinds, {
    this.hasConditionalSections = false,
  });

  final List<XlsxNumberFormatKind> sectionKinds;
  final bool hasConditionalSections;

  XlsxNumberFormatKind kindForNumericValue(num value) {
    if (hasConditionalSections ||
        sectionKinds.isEmpty ||
        sectionKinds.length > 4) {
      return XlsxNumberFormatKind.unknown;
    }
    if (sectionKinds.length == 1) return sectionKinds.first;
    if (!value.isFinite) return XlsxNumberFormatKind.unknown;
    if (sectionKinds.length == 2) {
      return sectionKinds[value < 0 ? 1 : 0];
    }
    // Excel numeric sections are positive; negative; zero. A fourth section
    // applies to text values and is not used for numeric formula caches.
    return sectionKinds[value > 0 ? 0 : value < 0 ? 1 : 2];
  }
}

class XlsxFormulaCellMetadata {
  const XlsxFormulaCellMetadata({
    required this.formula,
    required this.cachedValue,
    required this.cellType,
    this.isDateFormatted,
    this.numberFormatKind,
  });

  final String formula;
  final Object? cachedValue;
  final String? cellType;
  /// Null means number-format metadata is unavailable or malformed.
  final bool? isDateFormatted;
  /// Parsed Excel number format for a formula's cached numeric result.
  /// Null means the cell style could not be established.
  final XlsxNumberFormatKind? numberFormatKind;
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
      final referencedDrawingParts = <String>{};
      final numberFormatMetadataByStyleIndex = _readNumberFormatMetadataByStyleIndex(entries);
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
        final drawingAnchors = _readDrawingAnchorSummaries(
          entries,
          worksheetPath,
          name,
          warnings,
          referencedDrawingParts,
        );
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
          worksheets[name] = XlsxWorksheetMetadata(
            visibility: visibility,
            drawingAnchors: drawingAnchors,
          );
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
            numberFormatMetadataByStyleIndex,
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
            drawingAnchors: drawingAnchors,
          );
        } on Object {
          worksheets[name] = XlsxWorksheetMetadata(
            visibility: visibility,
            drawingAnchors: drawingAnchors,
          );
          warnings.add(
            'Worksheet "$name" มี XML metadata ที่อ่านไม่ได้; '
            'สถานะ hidden row/column เป็น unknown',
          );
        }
      }

      _addUnsupportedPartWarnings(
        entries,
        warnings,
        referencedDrawingParts,
      );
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




  List<WorksheetDrawingAnchorInfo> _readDrawingAnchorSummaries(
    Map<String, String> entries,
    String worksheetPath,
    String worksheetName,
    List<String> warnings,
    Set<String> referencedDrawingParts,
  ) {
    final pathParts = worksheetPath.split('/');
    final worksheetFileName = pathParts.removeLast();
    final relationshipsPath =
        '${pathParts.join('/')}/_rels/$worksheetFileName.rels';
    final worksheetXml = entries[worksheetPath];
    if (worksheetXml == null) {
      warnings.add('Worksheet "$worksheetName" อ่าน XML เพื่อยืนยัน drawing relationship ไม่ได้; anchor evidence คงเป็น unknown');
      return const [];
    }
    final XmlDocument worksheetDocument;
    try {
      worksheetDocument = XmlDocument.parse(worksheetXml);
    } on Object {
      warnings.add('Worksheet "$worksheetName" มี XML ที่อ่านไม่ได้; ไม่สามารถยืนยัน drawing relationship');
      return const [];
    }
    final drawingElements = worksheetDocument.rootElement.children
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'drawing')
        .toList();
    if (drawingElements.length != 1) {
      if (drawingElements.length > 1) {
        warnings.add('Worksheet "$worksheetName" มี drawing element ซ้ำ; anchor evidence คงเป็น unknown');
      }
      return const [];
    }
    final relationshipsXml = entries[relationshipsPath];
    if (relationshipsXml == null) {
      warnings.add('Worksheet "$worksheetName" มี drawing element แต่ worksheet relationships อ่านไม่ได้; anchor evidence คงเป็น unknown');
      return const [];
    }
    final drawingRelationshipId = _relationshipId(drawingElements.single);
    if (drawingRelationshipId == null || drawingRelationshipId.isEmpty) {
      warnings.add('Worksheet "$worksheetName" ไม่มี drawing relationship id ที่ยืนยันได้');
      return const [];
    }

    try {
      final relationshipsDocument = XmlDocument.parse(relationshipsXml);
      final summaries = <WorksheetDrawingAnchorInfo>[];
      for (final relationship in _elements(relationshipsDocument, 'Relationship')) {
        if (relationship.getAttribute('Id') != drawingRelationshipId ||
            relationship.getAttribute('Type')?.endsWith('/drawing') != true) {
          continue;
        }
        final target = relationship.getAttribute('Target');
        if (target == null || target.isEmpty) {
          warnings.add('Worksheet "$worksheetName" มี drawing relationship ที่ไม่มี Target');
          continue;
        }
        final partName = _resolvePackageRelationshipTarget(pathParts.join('/'), target);
        referencedDrawingParts.add(partName);
        final xml = entries[partName];
        if (xml == null) {
          warnings.add('Worksheet "$worksheetName" อ้าง drawing part $partName ที่อ่านไม่ได้; พิกัด object คงเป็น unknown');
          continue;
        }
        try {
          final document = XmlDocument.parse(xml);
          for (final anchor in document.descendants.whereType<XmlElement>()) {
            final anchorType = anchor.name.local;
            if (anchorType != 'twoCellAnchor' &&
                anchorType != 'oneCellAnchor' &&
                anchorType != 'absoluteAnchor') {
              continue;
            }
            const drawableKinds = {
              'pic', 'graphicFrame', 'sp', 'cxnSp', 'grpSp', 'contentPart',
            };
            final objectKinds = anchor.children
                .whereType<XmlElement>()
                .map((element) => element.name.local)
                .where(drawableKinds.contains)
                .toSet()
                .toList(growable: false);
            if (objectKinds.isEmpty) continue;
            final from = _readDrawingMarker(anchor, 'from');
            final to = anchorType == 'twoCellAnchor'
                ? _readDrawingMarker(anchor, 'to')
                : null;
            if (anchorType != 'absoluteAnchor' && from == null) {
              warnings.add('Worksheet "$worksheetName" มี $anchorType ใน $partName ที่ไม่มี from marker ที่ถูกต้อง');
            }
            if (anchorType == 'twoCellAnchor' && to == null) {
              warnings.add('Worksheet "$worksheetName" มี twoCellAnchor ใน $partName ที่ไม่มี to marker ที่ถูกต้อง');
            }
            if (anchorType == 'absoluteAnchor') {
              warnings.add('Worksheet "$worksheetName" มี absolute drawing anchor ใน $partName; ไม่มี source-cell coordinate');
            }
            summaries.add(
              WorksheetDrawingAnchorInfo(
                drawingPartName: partName,
                anchorType: anchorType,
                objectKinds: objectKinds,
                fromRowIndex: from?.$1,
                fromColumnIndex: from?.$2,
                toRowIndex: to?.$1,
                toColumnIndex: to?.$2,
              ),
            );
          }
        } on Object {
          warnings.add('อ่าน drawing part $partName ไม่ได้; anchor geometry ของ Worksheet "$worksheetName" คงเป็น unknown');
        }
      }
      return List.unmodifiable(summaries);
    } on Object {
      warnings.add('Worksheet "$worksheetName" มี drawing relationships metadata ที่อ่านไม่ได้; ไม่สามารถยืนยัน anchor source-cell mapping');
      return const [];
    }
  }

  (int, int)? _readDrawingMarker(XmlElement anchor, String markerName) {
    // OOXML requires from/to markers to be direct children of the anchor,
    // with col/row as direct children of the marker. Recursive lookup could
    // mistake malformed nested payload for trustworthy cell geometry.
    final markers = anchor.children
        .whereType<XmlElement>()
        .where((element) => element.name.local == markerName)
        .toList();
    if (markers.length != 1) return null;
    const allowedMarkerChildren = {'col', 'colOff', 'row', 'rowOff'};
    final markerChildren = markers.single.children
        .whereType<XmlElement>()
        .toList();
    if (markerChildren.any(
      (element) => !allowedMarkerChildren.contains(element.name.local),
    )) {
      return null;
    }
    final columns = markerChildren
        .where((element) => element.name.local == 'col')
        .toList();
    final rows = markerChildren
        .where((element) => element.name.local == 'row')
        .toList();
    final columnOffsets = markerChildren
        .where((element) => element.name.local == 'colOff')
        .length;
    final rowOffsets = markerChildren
        .where((element) => element.name.local == 'rowOff')
        .length;
    if (columns.length != 1 || rows.length != 1 ||
        columnOffsets != 1 || rowOffsets != 1 ||
        markerChildren.map((element) => element.name.local).join(',') !=
            'col,colOff,row,rowOff') {
      return null;
    }
    final column = int.tryParse(columns.single.innerText.trim());
    final row = int.tryParse(rows.single.innerText.trim());
    if (column == null || row == null || column < 0 || column > 16383 ||
        row < 0 || row > 1048575) {
      return null;
    }
    return (row, column);
  }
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
    Set<String> referencedDrawingParts,
  ) {
    final names = entries.keys
        .map((name) => name.startsWith('__part__/') ? name.substring(9) : name)
        .toList();
    if (names.any((name) => name.startsWith('xl/comments'))) {
      warnings.add('Workbook มี comments/notes; ตำแหน่งและเนื้อหายังไม่ถูกนำเข้าเป็น roster evidence');
    }
    // Empty drawing containers and empty anchors are common in generated
    // workbooks and do not represent source content. Warn only when a drawing
    // contains an actual drawable object, or when its XML is unavailable or
    // malformed (unknown). An anchor without a child object has no cell evidence.
    // An unreferenced package part is not worksheet evidence. Count only
    // drawing parts reached through a worksheet's own <drawing r:id>.
    final drawingParts = referencedDrawingParts
        .where(
          (name) => name.startsWith('xl/drawings/') && name.endsWith('.xml'),
        )
        .toSet();
    var hasDrawingEvidence = false;
    var hasUnknownDrawingMetadata = false;
    for (final partName in drawingParts) {
      final xml = entries[partName];
      if (xml == null) {
        hasUnknownDrawingMetadata = true;
        continue;
      }
      try {
        final document = XmlDocument.parse(xml);
        const evidenceElements = {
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
        hasUnknownDrawingMetadata = true;
      }
    }
    if (hasDrawingEvidence) {
      warnings.add(
        'Workbook มี drawing anchors/objects; เก็บพิกัด anchor และชนิด object เมื่อยืนยันได้ '
        'แต่ยังไม่อ่านเนื้อหาภาพหรือแปลงเป็น roster assignments',
      );
    }
    if (hasUnknownDrawingMetadata) {
      warnings.add(
        'Workbook มี drawing metadata ที่อ่านไม่ได้หรือไม่ครบ; ไม่สามารถยืนยันชนิด object หรือพิกัดได้ และคงหลักฐานเป็น unknown',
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



  Map<int, _XlsxNumberFormatDescriptor>?
      _readNumberFormatMetadataByStyleIndex(Map<String, String> entries) {
    final xml = entries['xl/styles.xml'];
    if (xml == null) return null;
    const builtInDateFormatIds = {
      14, 15, 16, 17, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36,
      50, 51, 52, 53, 54, 55, 56, 57, 58,
    };
    const builtInTimeFormatIds = {18, 19, 20, 21, 45, 47};
    const builtInElapsedTimeFormatIds = {46};
    try {
      final document = XmlDocument.parse(xml);
      final customFormats = <int, String>{};
      for (final format in _elements(document, 'numFmt')) {
        final id = int.tryParse(format.getAttribute('numFmtId') ?? '');
        final code = format.getAttribute('formatCode');
        if (id != null && code != null && code.isNotEmpty) {
          customFormats[id] = code;
        }
      }
      final cellXfs = _elements(document, 'cellXfs').toList();
      if (cellXfs.length != 1) return null;
      final formats = _elements(cellXfs.single, 'xf').toList();
      if (formats.isEmpty) return null;
      final metadata = <int, _XlsxNumberFormatDescriptor>{};
      for (var index = 0; index < formats.length; index++) {
        final rawId = formats[index].getAttribute('numFmtId');
        final id = rawId == null ? 0 : int.tryParse(rawId);
        if (id == null) return null;
        if (customFormats.containsKey(id)) {
          metadata[index] = _parseCustomNumberFormat(customFormats[id]!);
        } else if (id >= 164) {
          metadata[index] = const _XlsxNumberFormatDescriptor([
            XlsxNumberFormatKind.unknown,
          ]);
        } else if (id == 22) {
          metadata[index] = const _XlsxNumberFormatDescriptor([
            XlsxNumberFormatKind.dateTime,
          ]);
        } else if (builtInDateFormatIds.contains(id)) {
          metadata[index] = const _XlsxNumberFormatDescriptor([
            XlsxNumberFormatKind.date,
          ]);
        } else if (builtInTimeFormatIds.contains(id)) {
          metadata[index] = const _XlsxNumberFormatDescriptor([
            XlsxNumberFormatKind.time,
          ]);
        } else if (builtInElapsedTimeFormatIds.contains(id)) {
          metadata[index] = const _XlsxNumberFormatDescriptor([
            XlsxNumberFormatKind.elapsedTime,
          ]);
        } else {
          metadata[index] = const _XlsxNumberFormatDescriptor([
            XlsxNumberFormatKind.number,
          ]);
        }
      }
      return Map.unmodifiable(metadata);
    } on Object {
      return null;
    }
  }

  List<String>? _splitNumberFormatSections(String formatCode) {
    final sections = <String>[];
    var current = StringBuffer();
    var inQuotedLiteral = false;
    var escaped = false;
    for (var index = 0; index < formatCode.length; index++) {
      final character = formatCode[index];
      if (escaped) {
        current.write(character);
        escaped = false;
        continue;
      }
      if (character.codeUnitAt(0) == 0x5C) {
        current.write(character);
        escaped = true;
        continue;
      }
      if (character == '"') {
        current.write(character);
        if (inQuotedLiteral &&
            index + 1 < formatCode.length &&
            formatCode[index + 1] == '"') {
          current.write(formatCode[++index]);
          continue;
        }
        inQuotedLiteral = !inQuotedLiteral;
        continue;
      }
      if (character == ';' && !inQuotedLiteral) {
        sections.add(current.toString());
        current = StringBuffer();
        continue;
      }
      current.write(character);
    }
    if (inQuotedLiteral || escaped) return null;
    sections.add(current.toString());
    if (sections.length > 4) return null;
    return sections;
  }

  _XlsxNumberFormatDescriptor _parseCustomNumberFormat(
    String formatCode,
  ) {
    final sections = _splitNumberFormatSections(formatCode);
    if (sections == null) {
      return const _XlsxNumberFormatDescriptor([
        XlsxNumberFormatKind.unknown,
      ]);
    }
    // Conditional format sections ([>=100], [<0], etc.) need the full Excel
    // condition evaluator. Until implemented, fail closed instead of guessing.
    final conditionSource = _withoutQuotedAndEscapedLiterals(formatCode);
    final hasConditions = RegExp(
      r'\[(?:<=|>=|<>|=|<|>)[^\]]+\]',
    ).hasMatch(conditionSource);
    return _XlsxNumberFormatDescriptor(
      List.unmodifiable(
        sections.map(_classifyCustomNumberFormatSection),
      ),
      hasConditionalSections: hasConditions,
    );
  }

  XlsxNumberFormatKind _classifyCustomNumberFormatSection(String section) {
    final withoutQuotedLiterals = section.replaceAll(
      RegExp(r'"(?:[^"]|"")*"'),
      '',
    );
    final hasElapsedTime = RegExp(
      r'\[(?:h+|m+|s+)\]',
      caseSensitive: false,
    ).hasMatch(withoutQuotedLiterals);
    final normalized = withoutQuotedLiterals
        .replaceAll(RegExp(r'\\.'), '')
        .replaceAll(RegExp(r'[_*].'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .toLowerCase();
    final hasAmPm = RegExp(r'am/pm|a/p').hasMatch(normalized);
    final hasYearOrDay = RegExp(r'[yd]').hasMatch(normalized);
    final hasHour = RegExp(r'h+').hasMatch(normalized);
    final hasSecond = RegExp(r's+').hasMatch(normalized);
    final hasMonthToken = RegExp(r'm+').hasMatch(normalized);
    final hasColon = normalized.contains(':');
    final monthIsMinute = hasHour ||
        hasSecond ||
        hasElapsedTime ||
        hasAmPm ||
        (hasColon && !hasYearOrDay);
    final hasDate = hasYearOrDay || (hasMonthToken && !monthIsMinute);
    final hasTime = hasHour ||
        hasSecond ||
        hasElapsedTime ||
        hasAmPm ||
        (hasMonthToken && monthIsMinute);
    if (hasDate && hasTime) return XlsxNumberFormatKind.dateTime;
    if (hasDate) return XlsxNumberFormatKind.date;
    if (hasElapsedTime) return XlsxNumberFormatKind.elapsedTime;
    if (hasTime) return XlsxNumberFormatKind.time;
    return XlsxNumberFormatKind.number;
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
    Map<int, _XlsxNumberFormatDescriptor>? numberFormatMetadataByStyleIndex,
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
      final rawStyleIndex = cell.getAttribute('s');
      final styleIndex = rawStyleIndex == null
          ? 0
          : int.tryParse(rawStyleIndex);
      final numberFormatMetadata = styleIndex == null
          ? null
          : numberFormatMetadataByStyleIndex?[styleIndex];
      var numberFormatKind = XlsxNumberFormatKind.unknown;
      bool? isDateFormatted;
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
          case 'd':
            final parsed = _parseIsoDateCachedValue(rawCache);
            if (parsed == null) {
              warnings.add('Worksheet "$worksheetName" formula $address มี ISO date cache ที่ไม่ถูกต้อง');
            } else {
              cachedValue = parsed;
            }
          default:
            cachedValue = int.tryParse(rawCache) ?? double.tryParse(rawCache);
            if (cachedValue is num) {
              numberFormatKind =
                  numberFormatMetadata?.kindForNumericValue(cachedValue) ??
                  XlsxNumberFormatKind.unknown;
            }
            if (cachedValue is num && !cachedValue.isFinite) {
              warnings.add('Worksheet "$worksheetName" formula $address มี numeric cache ที่ไม่ finite');
              cachedValue = null;
            } else if (cachedValue is num &&
                numberFormatKind == XlsxNumberFormatKind.unknown) {
              warnings.add('Worksheet "$worksheetName" formula $address มี numeric cache แต่ไม่ทราบ number format; ไม่ใช้เป็นค่า roster');
              cachedValue = null;
            } else if (cachedValue is num &&
                (numberFormatKind == XlsxNumberFormatKind.date ||
                    numberFormatKind == XlsxNumberFormatKind.dateTime)) {
              if (date1904 == null) {
                warnings.add('Worksheet "$worksheetName" formula $address เป็นวันที่แต่ไม่ทราบ date system');
                cachedValue = null;
              } else {
                final converted = _dateTimeFromExcelSerial(
                  cachedValue.toDouble(),
                  date1904,
                );
                if (converted == null) {
                  warnings.add('Worksheet "$worksheetName" formula $address มี Excel date serial ที่ไม่สามารถแทนวันที่ได้');
                  cachedValue = null;
                } else {
                  cachedValue = converted;
                }
              }
            } else if (cachedValue is num &&
                numberFormatKind == XlsxNumberFormatKind.time) {
              final serialDays = cachedValue.toDouble();
              if (!serialDays.isFinite || serialDays < 0) {
                warnings.add('Worksheet "$worksheetName" formula $address มี time serial ที่ไม่ถูกต้อง');
                cachedValue = null;
              } else {
                // Ordinary h:mm/mm:ss formats display the time-of-day
                // fraction; elapsed-time formats retain complete day totals.
                final timeOfDay = serialDays - serialDays.floorToDouble();
                cachedValue = Duration(
                  microseconds:
                      (timeOfDay * Duration.microsecondsPerDay).round(),
                );
              }
            } else if (cachedValue is num &&
                numberFormatKind == XlsxNumberFormatKind.elapsedTime) {
              final elapsedMicroseconds =
                  cachedValue.toDouble() * Duration.microsecondsPerDay;
              // Keep elapsed values inside the exact integer range shared by
              // Dart VM and JavaScript-backed Flutter web builds. Outside this
              // range, rounding can silently saturate or lose precision.
              const maximumSafeMicroseconds = 9007199254740991.0;
              if (!elapsedMicroseconds.isFinite ||
                  elapsedMicroseconds > maximumSafeMicroseconds ||
                  elapsedMicroseconds < -maximumSafeMicroseconds) {
                warnings.add(
                  'Worksheet "$worksheetName" formula $address มี elapsed-time serial ที่เกินช่วง Duration',
                );
                cachedValue = null;
              } else {
                cachedValue = Duration(
                  microseconds: elapsedMicroseconds.round(),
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
      isDateFormatted = numberFormatKind == XlsxNumberFormatKind.unknown
          ? null
          : numberFormatKind == XlsxNumberFormatKind.date ||
                numberFormatKind == XlsxNumberFormatKind.dateTime;
      result[address] = XlsxFormulaCellMetadata(
        formula: formula,
        cachedValue: cachedValue,
        cellType: cellType,
        isDateFormatted: isDateFormatted,
        numberFormatKind: numberFormatKind,
      );
    }
    return result;
  }

  DateTime? _parseIsoDateCachedValue(String rawValue) {
    final pattern = StringBuffer()
      ..write(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})')
      ..write(r'(?:T([0-9]{2}):([0-9]{2}):([0-9]{2})')
      ..write(r'(?:\.([0-9]{1,6}))?')
      ..write(r'(Z|([+-])([0-9]{2}):([0-9]{2}))?')
      ..write(r')?$');
    final match = RegExp(pattern.toString()).firstMatch(rawValue);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    final calendarDate = DateTime.utc(year, month, day);
    if (calendarDate.year != year ||
        calendarDate.month != month ||
        calendarDate.day != day) {
      return null;
    }
    final hour = int.tryParse(match.group(4) ?? '0');
    final minute = int.tryParse(match.group(5) ?? '0');
    final second = int.tryParse(match.group(6) ?? '0');
    if (hour == null || minute == null || second == null ||
        hour > 23 || minute > 59 || second > 59) {
      return null;
    }
    final offsetHour = int.tryParse(match.group(10) ?? '0');
    final offsetMinute = int.tryParse(match.group(11) ?? '0');
    if (offsetHour == null || offsetMinute == null ||
        offsetHour > 23 || offsetMinute > 59) {
      return null;
    }
    final parsed = DateTime.tryParse(rawValue);
    if (parsed == null) return null;
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
      parsed.microsecond,
    );
  }

  String _withoutQuotedAndEscapedLiterals(String value) {
    final result = StringBuffer();
    var inQuotedLiteral = false;
    for (var index = 0; index < value.length; index++) {
      final character = value[index];
      if (character == '\\') {
        if (index + 1 < value.length) index++;
        continue;
      }
      if (character == '"') {
        if (inQuotedLiteral &&
            index + 1 < value.length &&
            value[index + 1] == '"') {
          index++;
          continue;
        }
        inQuotedLiteral = !inQuotedLiteral;
        continue;
      }
      if (!inQuotedLiteral) result.write(character);
    }
    return result.toString();
  }

  DateTime? _dateTimeFromExcelSerial(double serialDays, bool date1904) {
    if (!serialDays.isFinite || serialDays < 0) return null;

    final epoch = date1904
        ? DateTime.utc(1904, 1, 1)
        : DateTime.utc(1899, 12, 30);
    final maximumDate = DateTime.utc(275760, 9, 13);
    final maximumMicroseconds =
        maximumDate.difference(epoch).inMicroseconds;
    final maximumSerialDays =
        maximumMicroseconds / Duration.microsecondsPerDay;
    if (serialDays > maximumSerialDays) return null;

    // Excel's 1900 date system includes the fictitious 1900-02-29.
    // Correct serials before that value, and fail closed for the invalid day.
    // The upper-bound check above also guarantees floor() stays in range.
    final wholeDays = serialDays.floor();
    if (!date1904 && wholeDays == 60) return null;
    final adjustedSerial = !date1904 && wholeDays < 60
        ? serialDays + 1
        : serialDays;
    final microseconds =
        adjustedSerial * Duration.microsecondsPerDay;
    // DateTime supports a narrower range than every finite double/int.
    // Reject values before constructing Duration or calling DateTime.add so
    // one invalid cell cannot make the worksheet-level reader discard every
    // other formula cache in the same sheet.
    if (!microseconds.isFinite ||
        microseconds > maximumMicroseconds.toDouble()) {
      return null;
    }
    final roundedMicroseconds = microseconds.round();
    if (roundedMicroseconds > maximumMicroseconds) return null;
    try {
      return epoch.add(Duration(microseconds: roundedMicroseconds));
    } on Object {
      return null;
    }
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
},
    ).firstMatch(rawValue);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    final calendarDate = DateTime.utc(year, month, day);
    if (calendarDate.year != year ||
        calendarDate.month != month ||
        calendarDate.day != day) {
      return null;
    }

    final hour = int.tryParse(match.group(4) ?? '0');
    final minute = int.tryParse(match.group(5) ?? '0');
    final second = int.tryParse(match.group(6) ?? '0');
    if (hour == null ||
        minute == null ||
        second == null ||
        hour > 23 ||
        minute > 59 ||
        second > 59) {
      return null;
    }

    final offsetHour = int.tryParse(match.group(10) ?? '0');
    final offsetMinute = int.tryParse(match.group(11) ?? '0');
    if (offsetHour == null ||
        offsetMinute == null ||
        offsetHour > 23 ||
        offsetMinute > 59) {
      return null;
    }

    final parsed = DateTime.tryParse(rawValue);
    if (parsed == null) return null;
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
      parsed.microsecond,
    );
  }

  String _withoutQuotedAndEscapedLiterals(String value) {
    final result = StringBuffer();
    var inQuotedLiteral = false;
    for (var index = 0; index < value.length; index++) {
      final character = value[index];
      if (character == r'\') {
        // A backslash escapes the following format character outside quotes.
        if (index + 1 < value.length) index++;
        continue;
      }
      if (character == '"') {
        if (inQuotedLiteral &&
            index + 1 < value.length &&
            value[index + 1] == '"') {
          index++;
          continue;
        }
        inQuotedLiteral = !inQuotedLiteral;
        continue;
      }
      if (!inQuotedLiteral) result.write(character);
    }
    return result.toString();
  }

  DateTime? _dateTimeFromExcelSerial(double serialDays, bool date1904) {
    if (!serialDays.isFinite || serialDays < 0) return null;

    final epoch = date1904
        ? DateTime.utc(1904, 1, 1)
        : DateTime.utc(1899, 12, 30);
    final maximumDate = DateTime.utc(275760, 9, 13);
    final maximumMicroseconds =
        maximumDate.difference(epoch).inMicroseconds;
    final maximumSerialDays =
        maximumMicroseconds / Duration.microsecondsPerDay;
    if (serialDays > maximumSerialDays) return null;

    // Excel's 1900 date system includes the fictitious 1900-02-29.
    // Correct serials before that value, and fail closed for the invalid day.
    // The upper-bound check above also guarantees floor() stays in range.
    final wholeDays = serialDays.floor();
    if (!date1904 && wholeDays == 60) return null;
    final adjustedSerial = !date1904 && wholeDays < 60
        ? serialDays + 1
        : serialDays;
    final microseconds =
        adjustedSerial * Duration.microsecondsPerDay;
    // DateTime supports a narrower range than every finite double/int.
    // Reject values before constructing Duration or calling DateTime.add so
    // one invalid cell cannot make the worksheet-level reader discard every
    // other formula cache in the same sheet.
    if (!microseconds.isFinite ||
        microseconds > maximumMicroseconds.toDouble()) {
      return null;
    }
    final roundedMicroseconds = microseconds.round();
    if (roundedMicroseconds > maximumMicroseconds) return null;
    try {
      return epoch.add(Duration(microseconds: roundedMicroseconds));
    } on Object {
      return null;
    }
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
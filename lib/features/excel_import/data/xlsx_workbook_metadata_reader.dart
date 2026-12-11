import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../domain/worksheet_info.dart';

class XlsxWorksheetMetadata {
  const XlsxWorksheetMetadata({
    this.visibility = WorksheetVisibility.unknown,
    this.hiddenRowIndexes = const [],
    this.hiddenColumnIndexes = const [],
  });

  final WorksheetVisibility visibility;
  final List<int> hiddenRowIndexes;
  final List<int> hiddenColumnIndexes;
}

class XlsxWorkbookMetadataReadResult {
  XlsxWorkbookMetadataReadResult({
    required Map<String, XlsxWorksheetMetadata> worksheets,
    List<String> warnings = const [],
  }) : worksheets = Map.unmodifiable(worksheets),
       warnings = List.unmodifiable(warnings);

  final Map<String, XlsxWorksheetMetadata> worksheets;
  final List<String> warnings;
}

/// Reads worksheet visibility and hidden row/column state directly from OOXML.
/// The excel package's Sheet API does not expose these workbook-level properties.
/// Unknown metadata is retained as unknown and never treated as visible.
class XlsxWorkbookMetadataReader {
  const XlsxWorkbookMetadataReader();

  static const _maxMetadataEntryBytes = 2 * 1024 * 1024;
  static const _relationshipNamespace =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _packageRelationshipNamespace =
      'http://schemas.openxmlformats.org/package/2006/relationships';

  XlsxWorkbookMetadataReadResult read(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final entries = <String, String>{};
      for (final entry in archive.files) {
        if (!entry.isFile || !entry.name.startsWith('xl/')) continue;
        if (entry.size > _maxMetadataEntryBytes) continue;
        final content = entry.content;
        if (content is! List<int>) continue;
        try {
          entries[entry.name] = utf8.decode(content, allowMalformed: false);
        } on FormatException {
          // Keep the affected entry unknown; do not discard other metadata.
        }
      }
      return readEntries(entries);
    } on Object {
      return _unknownMetadataResult();
    }
  }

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

  bool _isTrue(String? value) =>
      value == '1' || value?.toLowerCase() == 'true';
}

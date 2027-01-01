import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'package:excel_ce/excel_ce.dart';
import 'package:file_selector/file_selector.dart';

import '../models/shift.dart';

class LocalRosterDocument {
  const LocalRosterDocument({
    required this.extension,
    required this.snapshots,
    this.sourceFingerprint,
    this.sourceFileName,
  });

  final String extension;
  final List<SheetSnapshot> snapshots;
  final String? sourceFingerprint;
  final String? sourceFileName;
}

/// Selects and reads roster files from the local device.
abstract interface class LocalRosterSource {
  Future<LocalRosterDocument?> pickAndRead();
}

abstract interface class LocalDelimitedRosterSource {
  Future<LocalRosterDocument?> pickAndReadDelimited();
}

class LocalRosterFileService
    implements LocalRosterSource, LocalDelimitedRosterSource {
  const LocalRosterFileService();

  static const supportedExtensions = ['xlsx', 'csv', 'tsv', 'txt'];
  static const maxBytes = 15 * 1024 * 1024;
  static const maxCells = 200000;

  @override
  Future<LocalRosterDocument?> pickAndRead() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'ตารางเวร',
          extensions: supportedExtensions,
          mimeTypes: [
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'text/csv',
            'text/tab-separated-values',
            'text/plain',
          ],
        ),
      ],
      confirmButtonText: 'อ่านตารางเวร',
    );
    if (file == null) return null;
    return readBytes(name: file.name, bytes: await file.readAsBytes());
  }

  @override
  Future<LocalRosterDocument?> pickAndReadDelimited() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'ตารางเวรแบบข้อความ',
          extensions: ['csv', 'tsv', 'txt'],
          mimeTypes: ['text/csv', 'text/tab-separated-values', 'text/plain'],
        ),
      ],
      confirmButtonText: 'อ่านตารางเวร',
    );
    if (file == null) return null;
    return readBytes(name: file.name, bytes: await file.readAsBytes());
  }

  LocalRosterDocument readBytes({
    required String name,
    required Uint8List bytes,
  }) {
    if (bytes.length > maxBytes) {
      throw const FormatException('ไฟล์ใหญ่เกิน 15 MB กรุณาแบ่งไฟล์ก่อนอ่าน');
    }
    final extension = name.split('.').last.toLowerCase();
    if (!supportedExtensions.contains(extension)) {
      throw FormatException(
        'ไม่รองรับ .$extension กรุณาใช้ .xlsx, .csv, .tsv หรือ .txt',
      );
    }
    final snapshots = extension == 'xlsx'
        ? _readExcel(bytes)
        : [_readDelimited(bytes, extension: extension)];
    final cellCount = snapshots.fold<int>(
      0,
      (count, sheet) =>
          count + sheet.rows.fold(0, (sum, row) => sum + row.length),
    );
    if (cellCount > maxCells) {
      throw const FormatException(
        'ไฟล์มีข้อมูลเกิน 200,000 เซลล์ กรุณาแบ่งไฟล์ก่อนอ่าน',
      );
    }
    return LocalRosterDocument(
      extension: extension,
      snapshots: snapshots,
      sourceFingerprint: 'sha256:${sha256.convert(bytes)}',
      sourceFileName: name,
    );
  }

  List<SheetSnapshot> _readExcel(Uint8List bytes) {
    try {
      final workbook = Excel.decodeBytes(bytes);
      return [
        for (final entry in workbook.tables.entries)
          SheetSnapshot(
            title: entry.key,
            rows: [
              for (final row in entry.value.rows)
                [for (final cell in row) _cellValue(cell?.value)],
            ],
            backgroundColors: [
              for (final row in entry.value.rows)
                [for (final cell in row) _backgroundColor(cell)],
            ],
          ),
      ];
    } catch (_) {
      // excel_ce crashes on some real-world cells; read the xlsx zip/XML
      // directly so general users can still import their roster files.
      return _readExcelFallback(bytes);
    }
  }

  SheetSnapshot _readDelimited(Uint8List bytes, {required String extension}) {
    final text = utf8
        .decode(bytes, allowMalformed: true)
        .replaceFirst('\uFEFF', '');
    final delimiter = extension == 'tsv'
        ? '\t'
        : extension == 'csv'
        ? ','
        : text.contains('\t')
        ? '\t'
        : ',';
    return SheetSnapshot(
      title: 'ไฟล์ในเครื่อง',
      rows: _parseDelimited(text, delimiter),
    );
  }

  List<List<Object?>> _parseDelimited(String text, String delimiter) {
    final rows = <List<Object?>>[];
    var row = <Object?>[];
    var field = StringBuffer();
    var quoted = false;
    for (var index = 0; index < text.length; index++) {
      final character = text[index];
      if (character == '"') {
        if (quoted && index + 1 < text.length && text[index + 1] == '"') {
          field.write('"');
          index++;
        } else {
          quoted = !quoted;
        }
      } else if (!quoted && character == delimiter) {
        row.add(field.toString());
        field = StringBuffer();
      } else if (!quoted && (character == '\n' || character == '\r')) {
        if (character == '\r' &&
            index + 1 < text.length &&
            text[index + 1] == '\n') {
          index++;
        }
        row.add(field.toString());
        // Keep empty spacer rows: their original row positions are source
        // provenance and must not shift later roster coordinates.
        rows.add(row);
        row = <Object?>[];
        field = StringBuffer();
      } else {
        field.write(character);
      }
    }
    // Do not create a phantom row after a trailing newline, but retain a
    // final row that contains data or explicit delimiter-separated cells.
    if (field.length > 0 || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows;
  }

  Object? _cellValue(CellValue? value) => switch (value) {
    null => null,
    TextCellValue() => value.value.text,
    IntCellValue() => value.value,
    DoubleCellValue() => value.value,
    BoolCellValue() => value.value,
    DateCellValue() => value.asDateTimeLocal(),
    DateTimeCellValue() => value.asDateTimeLocal(),
    TimeCellValue() => value.asDuration().toString(),
    FormulaCellValue() => value.formula,
  };

  int? _backgroundColor(Data? cell) {
    final color = cell?.cellStyle?.backgroundColor;
    if (color == null || color.colorHex == 'none') return null;
    return 0xFF000000 | (color.colorInt & 0xFFFFFF);
  }

  List<SheetSnapshot> _readExcelFallback(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final files = <String, String>{};
    for (final f in archive.files) {
      if (f.isFile) {
        files[f.name] = utf8.decode(
          f.content as List<int>,
          allowMalformed: true,
        );
      }
    }
    String unesc(String s) => s
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAllMapped(
          RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
        )
        .replaceAllMapped(
          RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)),
        )
        .replaceAll('&amp;', '&');
    String attr(String attrs, String name) {
      final m = RegExp(name + r'="([^"]*)"').firstMatch(attrs);
      return m == null ? '' : unesc(m.group(1)!);
    }

    String texts(String xml) => RegExp(
      r'<t[^>]*>(.*?)</t>',
      dotAll: true,
    ).allMatches(xml).map((m) => unesc(m.group(1)!)).join();

    final shared = <String>[];
    final ssXml = files['xl/sharedStrings.xml'];
    if (ssXml != null) {
      for (final m in RegExp(
        r'<si>(.*?)</si>',
        dotAll: true,
      ).allMatches(ssXml)) {
        shared.add(texts(m.group(1)!));
      }
    }

    // Styles: date detection + fill colors.
    final dateStyles = <int>{};
    final fillColors = <int?>[];
    final stylesXml = files['xl/styles.xml'] ?? '';
    final customFmt = <int, String>{};
    for (final m in RegExp(
      r'<numFmt[^>]*numFmtId="(\d+)"[^>]*formatCode="([^"]*)"',
    ).allMatches(stylesXml)) {
      customFmt[int.parse(m.group(1)!)] = unesc(m.group(2)!).toLowerCase();
    }
    bool isDateFmt(int id) {
      if ({
        14,
        15,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
        27,
        28,
        29,
        30,
        31,
        32,
        33,
        34,
        35,
        36,
        45,
        46,
        47,
        50,
        57,
      }.contains(id))
        return true;
      final f = customFmt[id];
      if (f == null) return false;
      final cleaned = f
          .replaceAll(RegExp(r'"[^"]*"'), '')
          .replaceAll(RegExp(r'\[[^\]]*\]'), '');
      return RegExp(r'[ymdh]').hasMatch(cleaned) &&
          cleaned.contains(RegExp(r'[/\-:]'));
    }

    final fillsBlock =
        RegExp(
          r'<fills[^>]*>(.*?)</fills>',
          dotAll: true,
        ).firstMatch(stylesXml)?.group(1) ??
        '';
    for (final m in RegExp(
      r'<fill>(.*?)</fill>',
      dotAll: true,
    ).allMatches(fillsBlock)) {
      final rgb = RegExp(
        r'<fgColor[^>]*rgb="([0-9A-Fa-f]{6,8})"',
      ).firstMatch(m.group(1)!)?.group(1);
      fillColors.add(
        rgb == null
            ? null
            : 0xFF000000 | (int.parse(rgb, radix: 16) & 0xFFFFFF),
      );
    }
    final xfFill = <int>[];
    final xfsBlock =
        RegExp(
          r'<cellXfs[^>]*>(.*?)</cellXfs>',
          dotAll: true,
        ).firstMatch(stylesXml)?.group(1) ??
        '';
    var xfIndex = 0;
    for (final m in RegExp(r'<xf\b([^>]*?)(/>|>)').allMatches(xfsBlock)) {
      final a = m.group(1)!;
      final fmtId = int.tryParse(attr(a, 'numFmtId')) ?? 0;
      if (isDateFmt(fmtId)) dateStyles.add(xfIndex);
      xfFill.add(int.tryParse(attr(a, 'fillId')) ?? 0);
      xfIndex++;
    }

    final rels = <String, String>{};
    final relsXml = files['xl/_rels/workbook.xml.rels'] ?? '';
    for (final m in RegExp(r'<Relationship\b([^>]*?)/?>').allMatches(relsXml)) {
      final a = m.group(1)!;
      var target = attr(a, 'Target');
      if (target.startsWith('/')) target = target.substring(1);
      if (!target.startsWith('xl/')) target = 'xl/$target';
      rels[attr(a, 'Id')] = target;
    }

    final wbXml = files['xl/workbook.xml'] ?? '';
    final snapshots = <SheetSnapshot>[];
    for (final m in RegExp(r'<sheet\b([^>]*?)/?>').allMatches(wbXml)) {
      final a = m.group(1)!;
      final title = attr(a, 'name');
      final rid = attr(a, 'r:id');
      final path = rels[rid];
      final sheetXml = path == null ? null : files[path];
      if (sheetXml == null) continue;
      final rows = <List<Object?>>[];
      final colors = <List<int?>>[];
      void ensure(int r, int c) {
        while (rows.length <= r) {
          rows.add(<Object?>[]);
          colors.add(<int?>[]);
        }
        while (rows[r].length <= c) {
          rows[r].add(null);
          colors[r].add(null);
        }
      }

      for (final cm in RegExp(
        r'<c\b([^>]*?)(/>|>(.*?)</c>)',
        dotAll: true,
      ).allMatches(sheetXml)) {
        final ca = cm.group(1)!;
        final inner = cm.group(3) ?? '';
        final ref = attr(ca, 'r');
        final refM = RegExp(r'^([A-Z]+)(\d+)$').firstMatch(ref);
        if (refM == null) continue;
        var col = 0;
        for (final ch in refM.group(1)!.codeUnits) {
          col = col * 26 + (ch - 64);
        }
        col -= 1;
        final rowIdx = int.parse(refM.group(2)!) - 1;
        ensure(rowIdx, col);
        final type = attr(ca, 't');
        final styleIdx = int.tryParse(attr(ca, 's'));
        if (styleIdx != null && styleIdx < xfFill.length) {
          final fid = xfFill[styleIdx];
          if (fid < fillColors.length) colors[rowIdx][col] = fillColors[fid];
        }
        final v = RegExp(
          r'<v>(.*?)</v>',
          dotAll: true,
        ).firstMatch(inner)?.group(1);
        Object? value;
        if (type == 's' && v != null) {
          final i = int.tryParse(v.trim());
          value = (i != null && i >= 0 && i < shared.length) ? shared[i] : null;
        } else if (type == 'inlineStr') {
          value = texts(inner);
        } else if (type == 'str') {
          value = v == null ? null : unesc(v);
        } else if (type == 'b') {
          value = v?.trim() == '1';
        } else if (type == 'e') {
          value = null;
        } else if (v != null && v.trim().isNotEmpty) {
          final n = num.tryParse(v.trim());
          if (n != null && styleIdx != null && dateStyles.contains(styleIdx)) {
            value = DateTime(1899, 12, 30).add(
              Duration(milliseconds: (n * Duration.millisecondsPerDay).round()),
            );
          } else {
            value = n ?? unesc(v);
          }
        }
        rows[rowIdx][col] = value;
      }
      snapshots.add(
        SheetSnapshot(title: title, rows: rows, backgroundColors: colors),
      );
    }
    if (snapshots.isEmpty) {
      throw const FormatException(
        'อ่านไฟล์ Excel ไม่ได้ กรุณาบันทึกเป็น .xlsx ใหม่แล้วลองอีกครั้ง',
      );
    }
    return snapshots;
  }
}

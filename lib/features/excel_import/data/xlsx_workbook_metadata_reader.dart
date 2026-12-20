import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

import '../domain/worksheet_info.dart';
import '../domain/xlsx_embedded_media_asset.dart';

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
    List<XlsxEmbeddedMediaAsset> embeddedMediaAssets = const [],
    List<String> warnings = const [],
  }) : worksheets = Map.unmodifiable(worksheets),
       definedNames = List.unmodifiable(definedNames),
       threadedComments = List.unmodifiable(threadedComments),
       cellNotes = List.unmodifiable(cellNotes),
       embeddedMediaAssets = List.unmodifiable(embeddedMediaAssets),
       warnings = List.unmodifiable(warnings);

  final Map<String, XlsxWorksheetMetadata> worksheets;
  /// Null means the workbook properties could not be established.
  final bool? date1904;
  final List<XlsxDefinedNameMetadata> definedNames;
  /// Source-cell locations/counts only; no author IDs or comment text.
  final List<XlsxThreadedCommentSummary> threadedComments;
  /// Legacy cell-note source coordinates/counts without note text or authors.
  final List<XlsxCellNoteSummary> cellNotes;
  /// Only bounded, internal media parts referenced by unambiguous drawings.
  final List<XlsxEmbeddedMediaAsset> embeddedMediaAssets;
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
  static const _maxArchiveDeclaredUncompressedBytes = 128 * 1024 * 1024;
  static const _maxMediaEntryBytes = 8 * 1024 * 1024;
  static const _maxMediaCompressedBytes = 4 * 1024 * 1024;
  static const _maxTotalMediaBytes = 24 * 1024 * 1024;
  static const _maxMediaParts = 32;
  static const _maxImageDimension = 8192;
  static const _maxImagePixels = 12 * 1024 * 1024;
  static const _maxTotalDecodedImagePixels = 24 * 1024 * 1024;
  static const _maxImageExpansionRatio = 200;
  static const _maxTotalNormalizedMediaBytes = 32 * 1024 * 1024;
  static const _maxImageFrames = 500;
  static const _relationshipNamespace =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _packageRelationshipNamespace =
      'http://schemas.openxmlformats.org/package/2006/relationships';

  /// Validates ZIP container metadata before any entry payload is decoded.
  ///
  /// Archive 3.x resolves Unix symbolic-link targets while constructing an
  /// Archive. Reject those entries before ZipDecoder can materialize their
  /// payload, and cap the declared expansion using the central directory.
  /// Zip64 and multi-disk containers fail closed until this preflight parser
  /// supports their extended directory records.
  void validateArchiveContainer(List<int> bytes) {
    if (bytes.length < 22) {
      throw const FormatException(
        'XLSX ZIP end-of-central-directory record is missing.',
      );
    }
    final typedBytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final data = ByteData.sublistView(typedBytes);
    final searchStart = bytes.length > 22 + 0xffff
        ? bytes.length - 22 - 0xffff
        : 0;
    var endRecordOffset = -1;
    for (var offset = bytes.length - 22; offset >= searchStart; offset--) {
      if (data.getUint32(offset, Endian.little) != 0x06054b50) continue;
      final commentLength = data.getUint16(offset + 20, Endian.little);
      if (offset + 22 + commentLength == bytes.length) {
        endRecordOffset = offset;
        break;
      }
    }
    if (endRecordOffset < 0) {
      throw const FormatException(
        'XLSX ZIP end-of-central-directory record is invalid.',
      );
    }

    final diskNumber = data.getUint16(endRecordOffset + 4, Endian.little);
    final centralDirectoryDisk = data.getUint16(
      endRecordOffset + 6,
      Endian.little,
    );
    final entriesOnDisk = data.getUint16(endRecordOffset + 8, Endian.little);
    final totalEntries = data.getUint16(endRecordOffset + 10, Endian.little);
    final centralDirectorySize = data.getUint32(
      endRecordOffset + 12,
      Endian.little,
    );
    final centralDirectoryOffset = data.getUint32(
      endRecordOffset + 16,
      Endian.little,
    );

    if (diskNumber != 0 ||
        centralDirectoryDisk != 0 ||
        entriesOnDisk != totalEntries) {
      throw const FormatException(
        'Multi-disk XLSX ZIP containers are not supported.',
      );
    }
    if (totalEntries == 0xffff ||
        centralDirectorySize == 0xffffffff ||
        centralDirectoryOffset == 0xffffffff) {
      throw const FormatException(
        'Zip64 XLSX containers are not supported by the bounded reader.',
      );
    }
    if (totalEntries > _maxArchiveEntries) {
      throw FormatException(
        'XLSX ZIP has more than $_maxArchiveEntries archive entries.',
      );
    }
    if (centralDirectoryOffset > endRecordOffset ||
        centralDirectorySize > endRecordOffset - centralDirectoryOffset) {
      throw const FormatException(
        'XLSX ZIP central directory is outside the archive bounds.',
      );
    }

    final centralDirectoryEnd = centralDirectoryOffset + centralDirectorySize;
    var cursor = centralDirectoryOffset;
    var totalDeclaredUncompressedBytes = 0;
    for (var index = 0; index < totalEntries; index++) {
      if (cursor > centralDirectoryEnd || centralDirectoryEnd - cursor < 46) {
        throw const FormatException(
          'XLSX ZIP central directory entry is truncated.',
        );
      }
      if (data.getUint32(cursor, Endian.little) != 0x02014b50) {
        throw const FormatException(
          'XLSX ZIP central directory signature is invalid.',
        );
      }

      final versionMadeBy = data.getUint16(cursor + 4, Endian.little);
      final compressedSize = data.getUint32(cursor + 20, Endian.little);
      final uncompressedSize = data.getUint32(cursor + 24, Endian.little);
      final fileNameLength = data.getUint16(cursor + 28, Endian.little);
      final extraLength = data.getUint16(cursor + 30, Endian.little);
      final commentLength = data.getUint16(cursor + 32, Endian.little);
      final localHeaderOffset = data.getUint32(cursor + 42, Endian.little);
      final entryLength = 46 + fileNameLength + extraLength + commentLength;

      if (entryLength > centralDirectoryEnd - cursor) {
        throw const FormatException(
          'XLSX ZIP central directory entry exceeds its declared bounds.',
        );
      }
      if (compressedSize == 0xffffffff ||
          uncompressedSize == 0xffffffff ||
          localHeaderOffset == 0xffffffff) {
        throw const FormatException(
          'Zip64 XLSX entries are not supported by the bounded reader.',
        );
      }

      final operatingSystem = versionMadeBy >> 8;
      final externalAttributes = data.getUint32(cursor + 38, Endian.little);
      final unixMode = (externalAttributes >> 16) & 0xffff;
      if (operatingSystem == 3 && (unixMode & 0xf000) == 0xa000) {
        throw const FormatException(
          'XLSX ZIP contains a Unix symbolic-link entry; it was rejected before decompression.',
        );
      }

      if (localHeaderOffset >= centralDirectoryOffset ||
          centralDirectoryOffset - localHeaderOffset < 30) {
        throw const FormatException(
          'XLSX ZIP local file header offset is invalid.',
        );
      }

      final localHeaderOffsetInt = localHeaderOffset;
      if (data.getUint32(localHeaderOffsetInt, Endian.little) != 0x04034b50) {
        throw const FormatException('XLSX ZIP local file header signature is invalid.');
      }
      final localFlags = data.getUint16(localHeaderOffsetInt + 6, Endian.little);
      final localCompressionMethod =
          data.getUint16(localHeaderOffsetInt + 8, Endian.little);
      final centralFlags = data.getUint16(cursor + 8, Endian.little);
      final centralCompressionMethod = data.getUint16(cursor + 10, Endian.little);
      if ((centralFlags & 0x0041) != 0 || (localFlags & 0x0041) != 0) {
        throw const FormatException(
          'Encrypted XLSX ZIP entries are not supported by the bounded reader.',
        );
      }
      // OOXML permits general-purpose bit 3 (data descriptor) to differ
      // between the local header and central directory. Archive 4.4.0 emitted
      // exactly that legacy shape; all other general-purpose flags must match.
      const dataDescriptorFlag = 0x0008;
      if ((localFlags & ~dataDescriptorFlag) !=
              (centralFlags & ~dataDescriptorFlag) ||
          localCompressionMethod != centralCompressionMethod) {
        throw const FormatException(
          'XLSX ZIP local and central entry metadata do not match.',
        );
      }

      final localCompressedSize =
          data.getUint32(localHeaderOffsetInt + 18, Endian.little);
      final localUncompressedSize =
          data.getUint32(localHeaderOffsetInt + 22, Endian.little);
      if (localCompressedSize == 0xffffffff ||
          localUncompressedSize == 0xffffffff) {
        throw const FormatException(
          'Zip64 XLSX local file entries are not supported by the bounded reader.',
        );
      }
      if ((localFlags & 0x0008) == 0 &&
          (localCompressedSize != compressedSize ||
              localUncompressedSize != uncompressedSize)) {
        throw const FormatException(
          'XLSX ZIP local and central entry sizes do not match.',
        );
      }

      final localFileNameLength =
          data.getUint16(localHeaderOffsetInt + 26, Endian.little);
      final localExtraLength =
          data.getUint16(localHeaderOffsetInt + 28, Endian.little);
      if (localFileNameLength != fileNameLength) {
        throw const FormatException(
          'XLSX ZIP local and central file names have different lengths.',
        );
      }
      final localExtraOffset =
          localHeaderOffsetInt + 30 + localFileNameLength;
      final dataOffset = localExtraOffset + localExtraLength;
      if (dataOffset > centralDirectoryOffset ||
          compressedSize > centralDirectoryOffset - dataOffset) {
        throw const FormatException(
          'XLSX ZIP compressed entry data exceeds its declared container bounds.',
        );
      }
      for (var nameIndex = 0; nameIndex < fileNameLength; nameIndex++) {
        if (bytes[localHeaderOffsetInt + 30 + nameIndex] !=
            bytes[cursor + 46 + nameIndex]) {
          throw const FormatException(
            'XLSX ZIP local and central file names do not match.',
          );
        }
      }

      if (uncompressedSize >
          _maxArchiveDeclaredUncompressedBytes -
              totalDeclaredUncompressedBytes) {
        throw FormatException(
          'XLSX ZIP declared uncompressed size exceeds '
          '$_maxArchiveDeclaredUncompressedBytes bytes.',
        );
      }
      totalDeclaredUncompressedBytes += uncompressedSize;
      cursor += entryLength;
    }
  }

  XlsxWorkbookMetadataReadResult read(List<int> bytes) {
    try {
      validateArchiveContainer(bytes);
      final archive = ZipDecoder().decodeBytes(bytes);
      final entries = <String, String>{};
      final packageFiles = <String, ArchiveFile>{};
      final ambiguousPackagePaths = <String>{};
      final extractionWarnings = <String>[];
      var inspectedEntries = 0;
      var decodedMetadataEntries = 0;
      var totalMetadataBytes = 0;
      var totalDeclaredUncompressedBytes = 0;
      var archiveResourceLimitExceeded = false;
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        if (inspectedEntries >= _maxArchiveEntries) {
          extractionWarnings.add(
            'Workbook มี package entries เกินขีดจำกัด $_maxArchiveEntries; '
            'metadata และ embedded media ที่เหลือจะไม่ถูกอ่าน',
          );
          archiveResourceLimitExceeded = true;
          break;
        }
        inspectedEntries++;
        final partName = _normalizeArchivePartName(entry.name);
        if (partName == null) {
          extractionWarnings.add(
            'ข้าม package part ที่มี path ไม่ปลอดภัยหรือไม่เป็น canonical: ${entry.name}',
          );
          continue;
        }
        if (ambiguousPackagePaths.contains(partName)) continue;
        if (packageFiles.containsKey(partName)) {
          packageFiles.remove(partName);
          entries.remove(partName);
          entries.remove('__part__/$partName');
          ambiguousPackagePaths.add(partName);
          extractionWarnings.add(
            'พบ package part path ซ้ำ $partName; จะไม่เลือก bytes หรือ metadata จาก entry ใด',
          );
          continue;
        }
        if (entry.size < 0) {
          extractionWarnings.add(
            'package part $partName มี uncompressed size ไม่ถูกต้อง',
          );
          continue;
        }
        totalDeclaredUncompressedBytes += entry.size;
        if (totalDeclaredUncompressedBytes >
            _maxArchiveDeclaredUncompressedBytes) {
          archiveResourceLimitExceeded = true;
          extractionWarnings.add(
            'Workbook มี declared uncompressed size เกิน '
            '$_maxArchiveDeclaredUncompressedBytes bytes; ปิดการสกัด embedded media',
          );
        }
        packageFiles[partName] = entry;
        // Preserve part existence separately from its contents. The metadata
        // parser must not mistake an unreadable binary part for missing bytes.
        entries['__part__/$partName'] = '';
        if (!_isMetadataXmlPart(partName)) continue;
        if (decodedMetadataEntries >= _maxMetadataEntries) {
          extractionWarnings.add(
            'Workbook มี metadata XML เกินขีดจำกัด $_maxMetadataEntries entries',
          );
          continue;
        }
        if (entry.size > _maxMetadataEntryBytes) {
          extractionWarnings.add(
            'ข้าม metadata part $partName เพราะมีขนาดเกิน $_maxMetadataEntryBytes bytes',
          );
          continue;
        }
        final compressedLength = entry.rawContent?.length ?? entry.size;
        if (compressedLength > _maxMetadataEntryBytes) {
          extractionWarnings.add(
            'ข้าม metadata part $partName เพราะ compressed size เกินขีดจำกัด',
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
        if (content.length != entry.size) {
          extractionWarnings.add(
            'metadata part $partName มี bytes ไม่ครบตามขนาดที่ระบุ; คง metadata เป็น unknown',
          );
          continue;
        }
        try {
          entries[partName] = utf8.decode(content, allowMalformed: false);
          decodedMetadataEntries++;
          totalMetadataBytes += content.length;
        } on FormatException {
          extractionWarnings.add(
            'metadata part $partName ไม่ใช่ UTF-8 ที่อ่านได้; คงค่าเป็น unknown',
          );
        }
      }

      final result = readEntries(entries);
      final embeddedMediaAssets = archiveResourceLimitExceeded
          ? const <XlsxEmbeddedMediaAsset>[]
          : _extractReferencedMedia(
              worksheets: result.worksheets,
              packageFiles: packageFiles,
              ambiguousPackagePaths: ambiguousPackagePaths,
              workbookFingerprint: 'sha256:${sha256.convert(bytes)}',
              warnings: extractionWarnings,
            );
      return XlsxWorkbookMetadataReadResult(
        worksheets: result.worksheets,
        date1904: result.date1904,
        definedNames: result.definedNames,
        threadedComments: result.threadedComments,
        cellNotes: result.cellNotes,
        embeddedMediaAssets: embeddedMediaAssets,
        warnings: [...extractionWarnings, ...result.warnings],
      );
    } on Object {
      return _unknownMetadataResult();
    }
  }

  String? _normalizeArchivePartName(String rawName) {
    if (rawName.isEmpty ||
        rawName.startsWith('/') ||
        rawName.contains('\\') ||
        rawName.contains(':') ||
        rawName.contains('\u0000') ||
        rawName.contains('?') ||
        rawName.contains('#') ||
        rawName.contains('%')) {
      return null;
    }
    final segments = rawName.split('/');
    if (segments.any(
      (segment) => segment.isEmpty || segment == '.' || segment == '..',
    )) {
      return null;
    }
    return segments.join('/');
  }

  List<XlsxEmbeddedMediaAsset> _extractReferencedMedia({
    required Map<String, XlsxWorksheetMetadata> worksheets,
    required Map<String, ArchiveFile> packageFiles,
    required Set<String> ambiguousPackagePaths,
    required String workbookFingerprint,
    required List<String> warnings,
  }) {
    final sourcesByPart = <String, List<XlsxEmbeddedMediaSource>>{};
    for (final worksheetEntry in worksheets.entries) {
      for (final anchor in worksheetEntry.value.drawingAnchors) {
        for (final reference in anchor.mediaReferences) {
          if (!reference.mediaPartName.startsWith('xl/media/')) continue;
          sourcesByPart
              .putIfAbsent(reference.mediaPartName, () => [])
              .add(
                XlsxEmbeddedMediaSource(
                  worksheetName: worksheetEntry.key,
                  drawingPartName: anchor.drawingPartName,
                  anchorType: anchor.anchorType,
                  relationshipId: reference.relationshipId,
                  fromRowIndex: anchor.fromRowIndex,
                  fromColumnIndex: anchor.fromColumnIndex,
                  toRowIndex: anchor.toRowIndex,
                  toColumnIndex: anchor.toColumnIndex,
                ),
              );
        }
      }
    }

    if (sourcesByPart.isEmpty) return const [];
    final assets = <XlsxEmbeddedMediaAsset>[];
    var totalMediaBytes = 0;
    var totalNormalizedMediaBytes = 0;
    var totalDecodedImagePixels = 0;
    for (final item in sourcesByPart.entries) {
      final partName = item.key;
      if (assets.length >= _maxMediaParts) {
        warnings.add(
          'Workbook มี embedded media ที่อ้างถึงเกินขีดจำกัด $_maxMediaParts parts; '
          'สกัดเฉพาะรายการก่อนหน้าและไม่เดาส่วนที่เหลือ',
        );
        break;
      }
      if (ambiguousPackagePaths.contains(partName)) {
        warnings.add('ไม่สกัด embedded media $partName เพราะ package path ซ้ำ');
        continue;
      }
      final file = packageFiles[partName];
      if (file == null || file.isSymbolicLink) {
        warnings.add('ไม่สกัด embedded media $partName เพราะไม่มี package file ที่ยืนยันได้');
        continue;
      }
      final declaredBytes = file.size;
      final compressedBytes = file.rawContent?.length ?? 0;
      if (declaredBytes <= 0 ||
          declaredBytes > _maxMediaEntryBytes ||
          compressedBytes <= 0 ||
          compressedBytes > _maxMediaCompressedBytes ||
          declaredBytes > compressedBytes * _maxImageExpansionRatio) {
        warnings.add(
          'ไม่สกัด embedded media $partName เพราะขนาดหรือ compression ratio เกินขีดจำกัด',
        );
        continue;
      }
      if (totalMediaBytes + declaredBytes > _maxTotalMediaBytes) {
        warnings.add(
          'หยุดสกัด embedded media เมื่อเกินงบรวม $_maxTotalMediaBytes bytes',
        );
        break;
      }

      final List<int> rawContent;
      try {
        final content = file.content;
        if (content.length != declaredBytes) {
          warnings.add('ไม่สกัด embedded media $partName เพราะ bytes ไม่ครบตามขนาดที่ระบุ');
          continue;
        }
        rawContent = List<int>.from(content, growable: false);
      } on Object {
        warnings.add('ไม่สกัด embedded media $partName เพราะอ่านหรือคลาย ZIP entry ไม่สำเร็จ');
        continue;
      }
      final imageBytes = Uint8List.fromList(rawContent);
      final header = _readImageHeader(imageBytes);
      if (header == null) {
        warnings.add(
          'ไม่สกัด embedded media $partName: ไม่พบ image signature ที่รองรับหรือ header ไม่สมบูรณ์',
        );
        continue;
      }
      final pixels = header.width * header.height;
      if (header.width <= 0 ||
          header.height <= 0 ||
          header.width > _maxImageDimension ||
          header.height > _maxImageDimension ||
          pixels > _maxImagePixels ||
          totalDecodedImagePixels + pixels > _maxTotalDecodedImagePixels ||
          pixels * 4 > 64 * 1024 * 1024) {
        warnings.add(
          'ไม่สกัด embedded media $partName เพราะ dimension หรือ decoded pixel budget เกินขีดจำกัด',
        );
        continue;
      }

      img.Image? decoded;
      var frameCount = 0;
      try {
        // Inspect frame metadata before decoding pixels. Passing frame: 0 to
        // decodeImage returns a single static frame, so its Image object no
        // longer tells us whether the source was animated or multi-page.
        final decoder = img.findDecoderForData(imageBytes);
        if (decoder == null || decoder.startDecode(imageBytes) == null) {
          throw const FormatException('Unsupported or malformed image data.');
        }
        frameCount = decoder.numFrames();
        if (frameCount < 1 || frameCount > _maxImageFrames) {
          throw StateError(
            'Image frame count $frameCount exceeds the supported range.',
          );
        }
        // Decode only the first frame. Never call decode() without a frame,
        // because that expands every frame of GIF/APNG/WebP animations.
        decoded = decoder.decodeFrame(0);
      } on Object {
        warnings.add(
          'ไม่สกัด embedded media $partName เพราะ image decoder ปฏิเสธข้อมูลหรือ frame count เกินขีดจำกัด',
        );
        continue;
      }
      if (decoded == null ||
          decoded.width != header.width ||
          decoded.height != header.height) {
        warnings.add(
          'ไม่สกัด embedded media $partName เพราะ decoder ไม่ยืนยัน image dimensions ตาม signature',
        );
        continue;
      }

      Uint8List? firstFramePngBytes;
      if (frameCount > 1) {
        warnings.add(
          'embedded media $partName มี $frameCount frames/pages; ใช้เฉพาะเฟรม/หน้าแรกสำหรับ OCR และพรีวิว โดยเก็บ bytes ต้นฉบับและ hash ไว้',
        );
        try {
          firstFramePngBytes = Uint8List.fromList(img.encodePng(decoded));
        } on Object {
          warnings.add(
            'ไม่สกัด embedded media $partName เพราะสร้าง PNG จากเฟรม/หน้าแรกไม่สำเร็จ',
          );
          continue;
        }
        if (firstFramePngBytes.length > _maxTotalNormalizedMediaBytes ||
            totalNormalizedMediaBytes + firstFramePngBytes.length >
                _maxTotalNormalizedMediaBytes) {
          warnings.add(
            'ไม่สกัด embedded media $partName เพราะ PNG เฟรม/หน้าแรกเกิน normalized media byte budget',
          );
          continue;
        }
      }

      assets.add(
        XlsxEmbeddedMediaAsset(
          workbookFingerprint: workbookFingerprint,
          mediaPartName: partName,
          sha256: 'sha256:${sha256.convert(imageBytes)}',
          mimeType: header.mimeType,
          width: header.width,
          height: header.height,
          sources: item.value,
          bytes: imageBytes,
          firstFramePngBytes: firstFramePngBytes,
        ),
      );
      totalMediaBytes += imageBytes.length;
      totalNormalizedMediaBytes += firstFramePngBytes?.length ?? 0;
      totalDecodedImagePixels += pixels;
    }
    return List.unmodifiable(assets);
  }

  _XlsxImageHeader? _readImageHeader(Uint8List bytes) {
    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a &&
        bytes[12] == 0x49 &&
        bytes[13] == 0x48 &&
        bytes[14] == 0x44 &&
        bytes[15] == 0x52) {
      final data = ByteData.sublistView(bytes);
      if (data.getUint32(8, Endian.big) != 13) return null;
      return _XlsxImageHeader(
        mimeType: 'image/png',
        width: data.getUint32(16, Endian.big),
        height: data.getUint32(20, Endian.big),
      );
    }

    if (bytes.length >= 10 &&
        (ascii.decode(bytes.sublist(0, 6), allowInvalid: true) == 'GIF87a' ||
            ascii.decode(bytes.sublist(0, 6), allowInvalid: true) == 'GIF89a')) {
      final data = ByteData.sublistView(bytes);
      return _XlsxImageHeader(
        mimeType: 'image/gif',
        width: data.getUint16(6, Endian.little),
        height: data.getUint16(8, Endian.little),
      );
    }

    if (bytes.length >= 4 && bytes[0] == 0xff && bytes[1] == 0xd8) {
      var offset = 2;
      while (offset + 4 <= bytes.length) {
        while (offset < bytes.length && bytes[offset] != 0xff) {
          offset++;
        }
        while (offset < bytes.length && bytes[offset] == 0xff) {
          offset++;
        }
        if (offset >= bytes.length) break;
        final marker = bytes[offset++];
        if (marker == 0xd8 ||
            marker == 0xd9 ||
            marker == 0x01 ||
            (marker >= 0xd0 && marker <= 0xd7)) {
          continue;
        }
        if (offset + 2 > bytes.length) break;
        final segmentLength = ByteData.sublistView(bytes, offset, offset + 2)
            .getUint16(0, Endian.big);
        if (segmentLength < 2 || offset + segmentLength > bytes.length) break;
        final isStartOfFrame =
            (marker >= 0xc0 && marker <= 0xc3) ||
            (marker >= 0xc5 && marker <= 0xc7) ||
            (marker >= 0xc9 && marker <= 0xcb) ||
            (marker >= 0xcd && marker <= 0xcf);
        if (isStartOfFrame) {
          if (segmentLength < 7) return null;
          final data = ByteData.sublistView(bytes, offset);
          return _XlsxImageHeader(
            mimeType: 'image/jpeg',
            height: data.getUint16(3, Endian.big),
            width: data.getUint16(5, Endian.big),
          );
        }
        if (marker == 0xda) break;
        offset += segmentLength;
      }
    }
    return null;
  }

  bool _isMetadataXmlPart(String name) =>
      name == 'xl/workbook.xml' ||
      name == 'xl/_rels/workbook.xml.rels' ||
      name == 'xl/sharedStrings.xml' ||
      name == 'xl/styles.xml' ||
      (name.startsWith('xl/worksheets/') && name.endsWith('.xml')) ||
      (name.startsWith('xl/worksheets/_rels/') && name.endsWith('.rels')) ||
      (name.startsWith('xl/drawings/') && name.endsWith('.xml')) ||
      (name.startsWith('xl/drawings/_rels/') && name.endsWith('.rels')) ||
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
          final imageRelationships = _readDrawingImageRelationships(
            entries,
            partName,
            worksheetName,
            warnings,
          );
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
            final mediaReferences = _readDrawingMediaReferences(
              anchor,
              imageRelationships,
              worksheetName,
              partName,
              warnings,
            );
            final mediaPartNames = mediaReferences
                .map((reference) => reference.mediaPartName)
                .toSet()
                .toList(growable: false);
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
                mediaPartNames: mediaPartNames,
                mediaReferences: mediaReferences,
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

  Map<String, String> _readDrawingImageRelationships(
    Map<String, String> entries,
    String drawingPartName,
    String worksheetName,
    List<String> warnings,
  ) {
    final pathParts = drawingPartName.split('/');
    final drawingFileName = pathParts.removeLast();
    final relationshipsPath =
        '${pathParts.join('/')}/_rels/$drawingFileName.rels';
    final relationshipsXml = entries[relationshipsPath];
    if (relationshipsXml == null) return const {};

    try {
      final document = XmlDocument.parse(relationshipsXml);
      final relationships = <String, String>{};
      final ambiguousIds = <String>{};
      final seenRelationshipIds = <String>{};
      for (final relationship in _elements(document, 'Relationship')) {
        final relationshipType = relationship.getAttribute('Type') ?? '';
        final id = relationship.getAttribute('Id')?.trim() ?? '';
        if (id.isEmpty) {
          if (relationshipType.endsWith('/image')) {
            warnings.add(
              'Drawing part $drawingPartName ของ Worksheet "$worksheetName" มี image relationship ที่ไม่มี Id; media provenance คงเป็น unknown',
            );
          }
          continue;
        }
        // Relationship Id values are unique across the entire .rels part, not
        // only among image relationships. A non-image relation with the same
        // Id makes an image embed ambiguous and must invalidate that mapping.
        if (!seenRelationshipIds.add(id)) {
          relationships.remove(id);
          ambiguousIds.add(id);
          warnings.add(
            'Drawing part $drawingPartName ของ Worksheet "$worksheetName" มี relationship Id ซ้ำข้ามชนิด; media provenance คงเป็น unknown',
          );
          continue;
        }
        if (!relationshipType.endsWith('/image')) continue;

        if (relationship.getAttribute('TargetMode')?.toLowerCase() ==
            'external') {
          ambiguousIds.add(id);
          warnings.add(
            'Drawing part $drawingPartName ของ Worksheet "$worksheetName" อ้าง image relationship ภายนอก; ไม่เก็บ URL ภายนอกเป็น media provenance',
          );
          continue;
        }
        final target = relationship.getAttribute('Target')?.trim() ?? '';
        if (target.isEmpty) {
          ambiguousIds.add(id);
          warnings.add(
            'Drawing part $drawingPartName ของ Worksheet "$worksheetName" มี image relationship ที่ไม่มี Target; media provenance คงเป็น unknown',
          );
          continue;
        }
        final partName = _resolvePackageRelationshipTarget(
          pathParts.join('/'),
          target,
        );
        if (!partName.startsWith('xl/media/') ||
            partName.split('/').any((segment) => segment == '..')) {
          ambiguousIds.add(id);
          warnings.add(
            'Drawing part $drawingPartName ของ Worksheet "$worksheetName" อ้าง media target ที่อยู่นอก xl/media; media provenance คงเป็น unknown',
          );
          continue;
        }
        if (!entries.containsKey('__part__/$partName')) {
          ambiguousIds.add(id);
          warnings.add(
            'Drawing part $drawingPartName ของ Worksheet "$worksheetName" อ้าง media part $partName ที่ไม่มีอยู่ใน package; media provenance คงเป็น unknown',
          );
          continue;
        }
        relationships[id] = partName;
      }
      for (final id in ambiguousIds) {
        relationships.remove(id);
      }
      return Map.unmodifiable(relationships);
    } on Object {
      warnings.add(
        'Drawing relationships ของ Worksheet "$worksheetName" อ่านไม่ได้; media provenance คงเป็น unknown',
      );
      return const {};
    }
  }

  List<WorksheetDrawingMediaReference> _readDrawingMediaReferences(
    XmlElement anchor,
    Map<String, String> imageRelationships,
    String worksheetName,
    String drawingPartName,
    List<String> warnings,
  ) {
    final relationshipIds = <String>{};
    for (final element in anchor.descendants.whereType<XmlElement>()) {
      if (element.name.local != 'blip') continue;
      final relationshipId = _relationshipAttribute(element, 'embed');
      if (relationshipId == null || relationshipId.isEmpty) {
        warnings.add(
          'Drawing anchor ใน $drawingPartName ของ Worksheet "$worksheetName" มี blip ที่ไม่มี r:embed; media provenance คงเป็น unknown',
        );
        continue;
      }
      relationshipIds.add(relationshipId);
    }

    final references = <WorksheetDrawingMediaReference>[];
    for (final relationshipId in relationshipIds) {
      final mediaPart = imageRelationships[relationshipId];
      if (mediaPart == null) {
        warnings.add(
          'Drawing anchor ใน $drawingPartName ของ Worksheet "$worksheetName" อ้าง image relationship "$relationshipId" ที่ไม่สามารถยืนยันเป็น package media part ได้',
        );
        continue;
      }
      references.add(
        WorksheetDrawingMediaReference(
          relationshipId: relationshipId,
          mediaPartName: mediaPart,
        ),
      );
    }
    return List.unmodifiable(references);
  }
  String? _relationshipAttribute(XmlElement element, String localName) {
    for (final attribute in element.attributes) {
      if (attribute.name.local == localName &&
          attribute.name.namespaceUri == _relationshipNamespace) {
        return attribute.value;
      }
    }
    return null;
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
        if (parts.isEmpty) return '';
        parts.removeLast();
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
    final match = RegExp(
      r'^([0-9]{4})-([0-9]{2})-([0-9]{2})(?:T([0-9]{2}):([0-9]{2}):([0-9]{2})(?:\.([0-9]{1,6}))?(Z|([+-])([0-9]{2}):([0-9]{2}))?)?$',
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

  String? _relationshipId(XmlElement sheet) =>
      _relationshipAttribute(sheet, 'id');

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

class _XlsxImageHeader {
  const _XlsxImageHeader({
    required this.mimeType,
    required this.width,
    required this.height,
  });

  final String mimeType;
  final int width;
  final int height;
}

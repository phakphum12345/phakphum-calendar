import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// One exact worksheet/drawing relationship that references an embedded image.
class XlsxEmbeddedMediaSource {
  const XlsxEmbeddedMediaSource({
    required this.worksheetName,
    required this.drawingPartName,
    required this.anchorType,
    required this.relationshipId,
    this.fromRowIndex,
    this.fromColumnIndex,
    this.toRowIndex,
    this.toColumnIndex,
  });

  final String worksheetName;
  final String drawingPartName;
  final String anchorType;
  final String relationshipId;
  final int? fromRowIndex;
  final int? fromColumnIndex;
  final int? toRowIndex;
  final int? toColumnIndex;
}

/// Durable, byte-free lineage for an embedded image and its OCR observations.
class XlsxEmbeddedMediaEvidence {
  XlsxEmbeddedMediaEvidence({
    required this.workbookFingerprint,
    required this.mediaPartName,
    required this.sha256,
    required this.mimeType,
    required this.width,
    required this.height,
    required List<XlsxEmbeddedMediaSource> sources,
    List<String> ocrObservationIds = const [],
    this.coordinateSpace,
  }) : sources = List.unmodifiable(sources),
       ocrObservationIds = List.unmodifiable(ocrObservationIds) {
    if (workbookFingerprint.trim().isEmpty ||
        mediaPartName.trim().isEmpty ||
        sha256.trim().isEmpty ||
        mimeType.trim().isEmpty ||
        width <= 0 ||
        height <= 0 ||
        this.sources.isEmpty) {
      throw ArgumentError('Embedded media evidence must include complete source lineage.');
    }
    if (this.ocrObservationIds.any((id) => id.trim().isEmpty) ||
        this.ocrObservationIds.toSet().length != this.ocrObservationIds.length) {
      throw ArgumentError('Embedded media OCR observation IDs must be unique and non-empty.');
    }
    if (this.ocrObservationIds.isEmpty && coordinateSpace != null) {
      throw ArgumentError('Coordinate space requires OCR observations.');
    }
    if (this.ocrObservationIds.isNotEmpty &&
        (coordinateSpace == null || coordinateSpace!.trim().isEmpty)) {
      throw ArgumentError('OCR observations require a coordinate space.');
    }
  }

  factory XlsxEmbeddedMediaEvidence.fromAsset(
    XlsxEmbeddedMediaAsset asset, {
    List<String> ocrObservationIds = const [],
    String? coordinateSpace,
  }) => XlsxEmbeddedMediaEvidence(
    workbookFingerprint: asset.workbookFingerprint,
    mediaPartName: asset.mediaPartName,
    sha256: asset.sha256,
    mimeType: asset.mimeType,
    width: asset.width,
    height: asset.height,
    sources: asset.sources,
    ocrObservationIds: ocrObservationIds,
    coordinateSpace: coordinateSpace,
  );

  final String workbookFingerprint;
  final String mediaPartName;
  final String sha256;
  final String mimeType;
  final int width;
  final int height;
  final List<XlsxEmbeddedMediaSource> sources;
  final List<String> ocrObservationIds;
  final String? coordinateSpace;

  bool isCurrentFor(String currentWorkbookFingerprint) =>
      workbookFingerprint == currentWorkbookFingerprint;

  String sourceIdentityFor(XlsxEmbeddedMediaSource source) =>
      xlsxEmbeddedMediaSourceIdentity(
        workbookFingerprint: workbookFingerprint,
        mediaPartName: mediaPartName,
        mediaSha256: sha256,
        source: source,
      );

  String get evidenceKind => 'xlsx_embedded_media_lineage';
}

/// A validated image extracted from an internal OOXML media package part.
///
/// Bytes are copied on construction and on access so callers cannot mutate the
/// provenance-bearing payload after its SHA-256 has been established.
class XlsxEmbeddedMediaAsset {
  XlsxEmbeddedMediaAsset({
    required this.workbookFingerprint,
    required this.mediaPartName,
    required this.sha256,
    required this.mimeType,
    required this.width,
    required this.height,
    required List<XlsxEmbeddedMediaSource> sources,
    required Uint8List bytes,
    Uint8List? firstFramePngBytes,
  }) : sources = List.unmodifiable(sources),
       _bytes = Uint8List.fromList(bytes),
       _firstFramePngBytes = firstFramePngBytes == null
           ? null
           : Uint8List.fromList(firstFramePngBytes) {
    if (workbookFingerprint.trim().isEmpty ||
        mediaPartName.trim().isEmpty ||
        sha256.trim().isEmpty ||
        mimeType.trim().isEmpty ||
        sources.isEmpty ||
        width <= 0 ||
        height <= 0 ||
        bytes.isEmpty ||
        (firstFramePngBytes != null && firstFramePngBytes.isEmpty)) {
      throw ArgumentError('Embedded media provenance and image data must be complete.');
    }
  }

  final String workbookFingerprint;
  final String mediaPartName;
  final String sha256;
  final String mimeType;
  final int width;
  final int height;
  final List<XlsxEmbeddedMediaSource> sources;
  final Uint8List _bytes;
  final Uint8List? _firstFramePngBytes;

  Uint8List get bytes => Uint8List.fromList(_bytes);

  /// Static PNG snapshot for animated sources (GIF/APNG/WebP); original bytes remain intact.
  Uint8List? get firstFramePngBytes => _firstFramePngBytes == null
      ? null
      : Uint8List.fromList(_firstFramePngBytes);

  /// Confirms that these transient image bytes belong to the current workbook.
  bool isCurrentFor(String currentWorkbookFingerprint) =>
      workbookFingerprint == currentWorkbookFingerprint;

  int get byteLength => _bytes.length;

  String sourceIdentityFor(XlsxEmbeddedMediaSource source) =>
      xlsxEmbeddedMediaSourceIdentity(
        workbookFingerprint: workbookFingerprint,
        mediaPartName: mediaPartName,
        mediaSha256: sha256,
        source: source,
      );

  String get evidenceKind => 'xlsx_embedded_image_source_evidence';
}

/// Stable identity for one worksheet/drawing anchor occurrence of a media part.
/// Reused binary media in different anchors receives a distinct review scope.
String xlsxEmbeddedMediaSourceIdentity({
  required String workbookFingerprint,
  required String mediaPartName,
  required String mediaSha256,
  required XlsxEmbeddedMediaSource source,
}) {
  final canonical = jsonEncode([
    workbookFingerprint,
    mediaPartName,
    mediaSha256,
    source.worksheetName,
    source.drawingPartName,
    source.anchorType,
    source.relationshipId,
    source.fromRowIndex,
    source.fromColumnIndex,
    source.toRowIndex,
    source.toColumnIndex,
  ]);
  return 'xlsx-media-source:${crypto.sha256.convert(utf8.encode(canonical))}';
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../shift_parser/domain/roster_source_location.dart';
import '../domain/xlsx_embedded_media_asset.dart';
import 'roster_ocr.dart';
import 'roster_ocr_result.dart';

/// Explicit, review-triggered OCR over a previously validated XLSX image.
class XlsxEmbeddedMediaOcrService {
  const XlsxEmbeddedMediaOcrService({
    this.recognizer = recognizeRosterImageWithGeometry,
  });

  final Future<RosterOcrResult> Function(Uint8List bytes) recognizer;

  Future<XlsxEmbeddedMediaOcrEvidence> recognize(
    XlsxEmbeddedMediaAsset asset,
  ) async {
    // OCR providers receive a static first-frame PNG for multi-frame media.
    // This avoids asking Web/iOS decoders to expand the original animation.
    final result = await recognizer(
      asset.firstFramePngBytes ?? asset.bytes,
    );
    final observations = <RosterSourceObservation>[
      for (final source in asset.sources)
        for (var index = 0; index < result.observations.length; index++)
          RosterSourceObservation(
            id: 'xlsx-${asset.workbookFingerprint.replaceFirst('sha256:', '')}-${asset.sha256.replaceFirst('sha256:', '')}-${sha256.convert(utf8.encode(asset.mediaPartName))}-${asset.sourceIdentityFor(source)}-ocr-${(index + 1).toString().padLeft(4, '0')}',
            text: result.observations[index].text,
            bounds: result.observations[index].bounds,
            confidence: result.observations[index].confidence,
            coordinateSpace: 'xlsx_embedded_image_normalized_top_left',
            sourceAssetId: asset.sourceIdentityFor(source),
          ),
    ];
    return XlsxEmbeddedMediaOcrEvidence(
      asset: asset,
      result: result,
      observations: observations,
    );
  }

  /// Processes assets sequentially to keep decoded bitmap memory bounded.
  Future<List<XlsxEmbeddedMediaOcrEvidence>> recognizeAll(
    Iterable<XlsxEmbeddedMediaAsset> assets,
  ) async {
    final evidence = <XlsxEmbeddedMediaOcrEvidence>[];
    for (final asset in assets) {
      evidence.add(await recognize(asset));
    }
    return List.unmodifiable(evidence);
  }
}

/// OCR text/word geometry linked to the exact workbook and embedded media hash.
/// It is observation-only evidence and never constructs a roster cell.
class XlsxEmbeddedMediaOcrEvidence {
  XlsxEmbeddedMediaOcrEvidence({
    required this.asset,
    required this.result,
    required List<RosterSourceObservation> observations,
  }) : observations = List.unmodifiable(observations);

  final XlsxEmbeddedMediaAsset asset;
  final RosterOcrResult result;
  final List<RosterSourceObservation> observations;

  String get workbookFingerprint => asset.workbookFingerprint;
  String get mediaSha256 => asset.sha256;

  String get evidenceKind => 'xlsx_embedded_image_ocr_observations';
}

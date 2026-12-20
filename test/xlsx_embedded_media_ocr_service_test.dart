import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/excel_import/application/xlsx_embedded_media_ocr_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/xlsx_embedded_media_asset.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

void main() {
  test('preserves OCR provider geometry as review-only workbook evidence', () async {
    final asset = XlsxEmbeddedMediaAsset(
      workbookFingerprint: 'sha256:workbook-fingerprint',
      mediaPartName: 'xl/media/roster.png',
      sha256: 'sha256:media-fingerprint',
      mimeType: 'image/png',
      width: 40,
      height: 20,
      sources: const [
        XlsxEmbeddedMediaSource(
          worksheetName: 'November',
          drawingPartName: 'xl/drawings/drawing1.xml',
          anchorType: 'twoCellAnchor',
          relationshipId: 'rIdImage',
          fromRowIndex: 2,
          fromColumnIndex: 3,
          toRowIndex: 14,
          toColumnIndex: 8,
        ),
      ],
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    var receivedBytes = false;
    final service = XlsxEmbeddedMediaOcrService(
      recognizer: (bytes) async {
        receivedBytes = true;
        expect(bytes, [1, 2, 3]);
        return RosterOcrResult(
          text: 'P1 เช้า',
          observations: [
            RosterOcrObservation(
              id: 'provider-observation-1',
              text: 'P1',
              bounds: RosterSourceBounds(
                left: 0.1,
                top: 0.2,
                right: 0.3,
                bottom: 0.4,
              ),
              confidence: 97.5,
            ),
            RosterOcrObservation(
              id: 'provider-observation-2',
              text: 'เช้า',
              bounds: RosterSourceBounds(
                left: 0.35,
                top: 0.2,
                right: 0.6,
                bottom: 0.4,
              ),
              confidence: 96,
            ),
          ],
        );
      },
    );

    final evidence = await service.recognize(asset);

    expect(receivedBytes, isTrue);
    expect(evidence.asset, same(asset));
    expect(evidence.workbookFingerprint, asset.workbookFingerprint);
    expect(evidence.mediaSha256, asset.sha256);
    expect(evidence.evidenceKind, 'xlsx_embedded_image_ocr_observations');
    expect(evidence.result.text, 'P1 เช้า');
    expect(evidence.observations, hasLength(2));
    expect(evidence.observations.first.id, contains('workbook-fingerprint'));
    expect(evidence.observations.first.id, contains('media-fingerprint'));
    expect(evidence.observations.first.id, endsWith('ocr-0001'));
    expect(evidence.observations.first.text, 'P1');
    expect(evidence.observations.first.bounds.left, 0.1);
    expect(evidence.observations.first.bounds.top, 0.2);
    expect(evidence.observations.first.bounds.right, 0.3);
    expect(evidence.observations.first.bounds.bottom, 0.4);
    expect(evidence.observations.first.confidence, 97.5);
    expect(
      evidence.observations.first.coordinateSpace,
      'xlsx_embedded_image_normalized_top_left',
    );
    expect(evidence.observations.last.id, endsWith('ocr-0002'));
  });


  test('passes the normalized first-frame PNG to OCR for animated media', () async {
    final previewBytes = Uint8List.fromList([
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
    ]);
    final asset = XlsxEmbeddedMediaAsset(
      workbookFingerprint: 'sha256:workbook-gif',
      mediaPartName: 'xl/media/animated.gif',
      sha256: 'sha256:animated-gif',
      mimeType: 'image/gif',
      width: 2,
      height: 3,
      sources: const [
        XlsxEmbeddedMediaSource(
          worksheetName: 'Roster',
          drawingPartName: 'xl/drawings/drawing1.xml',
          anchorType: 'oneCellAnchor',
          relationshipId: 'rIdGif',
        ),
      ],
      bytes: Uint8List.fromList([0x47, 0x49, 0x46, 0x38]),
      firstFramePngBytes: previewBytes,
    );
    Uint8List? received;
    final service = XlsxEmbeddedMediaOcrService(
      recognizer: (bytes) async {
        received = Uint8List.fromList(bytes);
        return RosterOcrResult(text: 'P1 เช้า', observations: const []);
      },
    );

    final evidence = await service.recognize(asset);

    expect(received, previewBytes);
    expect(evidence.asset.bytes, [0x47, 0x49, 0x46, 0x38]);
    expect(evidence.result.text, 'P1 เช้า');
  });

  test('processes multiple workbook images sequentially and retains ordering', () async {
    final assets = [
      for (var index = 0; index < 3; index++)
        XlsxEmbeddedMediaAsset(
          workbookFingerprint: 'sha256:workbook-$index',
          mediaPartName: 'xl/media/roster-$index.png',
          sha256: 'sha256:media-$index',
          mimeType: 'image/png',
          width: 10,
          height: 10,
          sources: [
            XlsxEmbeddedMediaSource(
              worksheetName: 'Sheet $index',
              drawingPartName: 'xl/drawings/drawing$index.xml',
              anchorType: 'oneCellAnchor',
              relationshipId: 'rId$index',
            ),
          ],
          bytes: Uint8List.fromList([index]),
        ),
    ];
    var activeRecognitions = 0;
    var maximumConcurrentRecognitions = 0;
    final service = XlsxEmbeddedMediaOcrService(
      recognizer: (bytes) async {
        activeRecognitions++;
        if (activeRecognitions > maximumConcurrentRecognitions) {
          maximumConcurrentRecognitions = activeRecognitions;
        }
        await Future<void>.delayed(Duration.zero);
        activeRecognitions--;
        return RosterOcrResult(text: 'image-${bytes.single}', observations: const []);
      },
    );

    final results = await service.recognizeAll(assets);

    expect(results, hasLength(3));
    expect(maximumConcurrentRecognitions, 1);
    expect(results.map((item) => item.result.text), [
      'image-0',
      'image-1',
      'image-2',
    ]);
    expect(
      results.map((item) => item.workbookFingerprint),
      ['sha256:workbook-0', 'sha256:workbook-1', 'sha256:workbook-2'],
    );
  });

  test('creates distinct OCR observation scopes for reused media anchors', () async {
    final sources = [
      const XlsxEmbeddedMediaSource(
        worksheetName: 'November',
        drawingPartName: 'xl/drawings/drawing1.xml',
        anchorType: 'oneCellAnchor',
        relationshipId: 'rIdFirst',
        fromRowIndex: 1,
        fromColumnIndex: 2,
      ),
      const XlsxEmbeddedMediaSource(
        worksheetName: 'December',
        drawingPartName: 'xl/drawings/drawing2.xml',
        anchorType: 'twoCellAnchor',
        relationshipId: 'rIdSecond',
        fromRowIndex: 4,
        fromColumnIndex: 6,
        toRowIndex: 12,
        toColumnIndex: 10,
      ),
    ];
    final asset = XlsxEmbeddedMediaAsset(
      workbookFingerprint: 'sha256:reused-workbook',
      mediaPartName: 'xl/media/shared.png',
      sha256: 'sha256:shared-image',
      mimeType: 'image/png',
      width: 80,
      height: 40,
      sources: sources,
      bytes: Uint8List.fromList([9, 8, 7]),
    );
    final service = XlsxEmbeddedMediaOcrService(
      recognizer: (bytes) async => RosterOcrResult(
        text: 'P1',
        observations: [
          RosterOcrObservation(
            id: 'provider-word',
            text: 'P1',
            bounds: RosterSourceBounds(
              left: 0.1,
              top: 0.2,
              right: 0.3,
              bottom: 0.4,
            ),
          ),
        ],
      ),
    );

    final evidence = await service.recognize(asset);
    final observations = evidence.observations;

    expect(observations, hasLength(2));
    expect(observations.map((item) => item.id).toSet(), hasLength(2));
    expect(
      observations.map((item) => item.sourceAssetId).toSet(),
      {
        asset.sourceIdentityFor(sources[0]),
        asset.sourceIdentityFor(sources[1]),
      },
    );
    expect(
      observations.map((item) => item.sourceAssetId).toSet().length,
      2,
    );
    expect(evidence.asset.sources, hasLength(2));
  });
}

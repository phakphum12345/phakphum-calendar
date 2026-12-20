import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/excel_import/application/roster_ocr_result.dart';
import 'package:phakphum_calendar/features/excel_import/application/xlsx_embedded_media_ocr_service.dart';
import 'package:phakphum_calendar/features/excel_import/data/xlsx_workbook_metadata_reader.dart';
import 'package:phakphum_calendar/features/excel_import/domain/xlsx_embedded_media_asset.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';

class _MemoryStore implements ScheduleKeyValueStore, ScheduleKeyEnumerator {
  final values = <String, String>{};

  @override
  Future<Set<String>> getKeys() async => values.keys.toSet();

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

const _coordinateSpace = 'xlsx_embedded_image_normalized_top_left';
final _reviewedAt = DateTime.utc(2026, 12, 20, 12);

Map<String, String> _workbookEntries(String drawingXml) => {
  'xl/workbook.xml': '''
    <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
      <sheets><sheet name="Roster" sheetId="1" r:id="rId1"/></sheets>
    </workbook>
  ''',
  'xl/_rels/workbook.xml.rels': '''
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
    </Relationships>
  ''',
  'xl/worksheets/sheet1.xml': '''
    <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
      <drawing r:id="rIdDrawing"/>
    </worksheet>
  ''',
  'xl/worksheets/_rels/sheet1.xml.rels': '''
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rIdDrawing" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>
    </Relationships>
  ''',
  'xl/drawings/drawing1.xml': drawingXml,
  'xl/drawings/_rels/drawing1.xml.rels': '''
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rIdRosterImage" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/roster.png"/>
    </Relationships>
  ''',
};

GridRosterImportProvenance _provenance({
  required GridRosterImportLifecycle lifecycle,
  required XlsxEmbeddedMediaAsset asset,
  required List<RosterSourceObservation> observations,
}) {
  final sourceId = asset.sourceIdentityFor(asset.sources.single);
  final date = observations[0];
  final employee = observations[1];
  final shift = observations[2];
  final dateBounds = date.bounds;
  final employeeBounds = employee.bounds;
  final shiftBounds = shift.bounds;
  final mapping = GridRosterOcrCellMapping(
    sourceAssignmentId: 'section-roster:image-1',
    sourceFingerprint: asset.workbookFingerprint,
    coordinateSpace: _coordinateSpace,
    sourceAssetId: sourceId,
    dateObservationIds: [date.id],
    employeeObservationIds: [employee.id],
    shiftObservationIds: [shift.id],
    reviewerId: 'reviewer-1',
    reviewedAtUtc: _reviewedAt,
    dateCellBounds: dateBounds,
    employeeCellBounds: employeeBounds,
    shiftCellBounds: shiftBounds,
  );
  return GridRosterImportProvenance(
    importRunId: 'embedded-media-e2e-run',
    sourceFingerprint: asset.workbookFingerprint,
    parserVersion: 'grid-parser/embedded-media-e2e',
    createdAtUtc: DateTime.utc(2026, 12, 20, 11),
    targetScheduleId: 'schedule-embedded-media',
    targetScheduleRevision: 'revision-1',
    lifecycle: lifecycle,
    acceptedScheduleFingerprint: lifecycle == GridRosterImportLifecycle.committed
        ? 'sha256:accepted-schedule'
        : null,
    ocrLayoutReview: GridRosterOcrLayoutReview(
      sourceFingerprint: asset.workbookFingerprint,
      coordinateSpace: _coordinateSpace,
      sourceAssetId: sourceId,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'reviewer-1',
      reviewedAtUtc: _reviewedAt,
      sourceObservationIds: observations.map((item) => item.id).toList(),
    ),
    sourceObservations: observations,
    embeddedMediaEvidence: [
      XlsxEmbeddedMediaEvidence.fromAsset(
        asset,
        ocrObservationIds: observations.map((item) => item.id).toList(),
        coordinateSpace: _coordinateSpace,
      ),
    ],
    sections: [
      GridRosterProvenanceSection(
        sectionId: 'section-roster',
        title: 'Roster',
        readinessCode: 'ready',
        reasonCodes: const [],
        sourceSheetTitle: 'Roster',
        ocrObservationIds: observations.map((item) => item.id).toList(),
      ),
    ],
    assignments: [
      GridRosterAssignmentProvenance(
        sourceAssignmentId: 'section-roster:image-1',
        sectionId: 'section-roster',
        sourceCellReference: 'image:xl/media/roster.png',
        sourceLocationKind: RosterSourceLocationKind.imageBoundingBox,
        sourceBounds: shiftBounds,
        assignmentDate: DateTime.utc(2026, 12, 20),
        canonicalEmployeeId: 'employee-1',
        shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
        reviewDecision: GridRosterReviewDecision.include,
        reviewerId: 'reviewer-1',
        reviewedAtUtc: _reviewedAt,
        ocrCellMapping: mapping,
      ),
    ],
    diagnostics: const [],
  );
}

void main() {
  test('embedded XLSX image OCR remains review-only and survives Journal recovery', () async {
    final drawingXml = '''
      <xdr:wsDr
        xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <xdr:twoCellAnchor>
          <xdr:from><xdr:col>1</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>2</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
          <xdr:to><xdr:col>8</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>14</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
          <xdr:pic><xdr:blipFill><a:blip r:embed="rIdRosterImage"/></xdr:blipFill></xdr:pic>
        </xdr:twoCellAnchor>
      </xdr:wsDr>
    ''';
    final archive = Archive();
    for (final entry in _workbookEntries(drawingXml).entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    final imageBytes = Uint8List.fromList(
      img.encodePng(img.Image(width: 2, height: 3)),
    );
    archive.addFile(
      ArchiveFile('xl/media/roster.png', imageBytes.length, imageBytes),
    );

    final workbook = const XlsxWorkbookMetadataReader().read(
      Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    expect(workbook.embeddedMediaAssets, hasLength(1));
    final asset = workbook.embeddedMediaAssets.single;
    expect(asset.sources.single.worksheetName, 'Roster');
    expect(asset.sources.single.drawingPartName, 'xl/drawings/drawing1.xml');
    expect(asset.sources.single.relationshipId, 'rIdRosterImage');
    expect(asset.sources.single.fromRowIndex, 2);
    expect(asset.sources.single.toColumnIndex, 8);
    expect(asset.bytes, imageBytes);

    final ocr = await const XlsxEmbeddedMediaOcrService(
      recognizer: _recognizeRosterImage,
    ).recognize(asset);
    expect(ocr.observations, hasLength(3));
    expect(ocr.observations.map((item) => item.sourceAssetId).toSet(), {
      asset.sourceIdentityFor(asset.sources.single),
    });

    final prepared = _provenance(
      lifecycle: GridRosterImportLifecycle.prepared,
      asset: asset,
      observations: ocr.observations,
    );
    final committed = _provenance(
      lifecycle: GridRosterImportLifecycle.committed,
      asset: asset,
      observations: ocr.observations,
    );
    final store = _MemoryStore();
    final journal = GridRosterBundleJournal(store: store);
    await journal.commit(
      schedule: Schedule(id: 'schedule-embedded-media', name: 'Embedded media roster'),
      preparedProvenance: prepared,
      committedProvenance: committed,
      currentTargetRevision: 'revision-1',
    );

    final recovered = await journal.recover('schedule-embedded-media');
    expect(recovered, isNotNull);
    expect(recovered!.schedule.name, 'Embedded media roster');
    expect(recovered.provenance.embeddedMediaEvidence, hasLength(1));
    final recoveredMedia = recovered.provenance.embeddedMediaEvidence.single;
    expect(recoveredMedia.workbookFingerprint, asset.workbookFingerprint);
    expect(recoveredMedia.mediaPartName, 'xl/media/roster.png');
    expect(recoveredMedia.sha256, asset.sha256);
    expect(recoveredMedia.sources.single.relationshipId, 'rIdRosterImage');
    expect(recoveredMedia.sources.single.fromRowIndex, 2);
    expect(recoveredMedia.ocrObservationIds, ocr.observations.map((item) => item.id));
    expect(
      recovered.provenance.sourceObservations.map((item) => item.sourceAssetId).toSet(),
      {asset.sourceIdentityFor(asset.sources.single)},
    );
    final recoveredMapping = recovered.provenance.assignments.single.ocrCellMapping!;
    expect(recoveredMapping.sourceAssetId, asset.sourceIdentityFor(asset.sources.single));
    expect(
      [recoveredMapping.dateCellBounds!.left, recoveredMapping.dateCellBounds!.top,
        recoveredMapping.dateCellBounds!.right, recoveredMapping.dateCellBounds!.bottom],
      [0.05, 0.05, 0.25, 0.15],
    );
    expect(
      [recoveredMapping.employeeCellBounds!.left, recoveredMapping.employeeCellBounds!.top,
        recoveredMapping.employeeCellBounds!.right, recoveredMapping.employeeCellBounds!.bottom],
      [0.3, 0.2, 0.55, 0.3],
    );
    expect(
      [recoveredMapping.shiftCellBounds!.left, recoveredMapping.shiftCellBounds!.top,
        recoveredMapping.shiftCellBounds!.right, recoveredMapping.shiftCellBounds!.bottom],
      [0.6, 0.2, 0.85, 0.3],
    );
    expect(recoveredMapping.reviewerId, 'reviewer-1');
    expect(recovered.provenance.lifecycle, GridRosterImportLifecycle.committed);
  });
}

Future<RosterOcrResult> _recognizeRosterImage(Uint8List bytes) async {
  expect(bytes, isNotEmpty);
  return RosterOcrResult(
    text: '20 ธันวาคม 2569 นพ.สมชาย P1 เช้า',
    observations: [
      RosterOcrObservation(
        id: 'date',
        text: '20 ธันวาคม 2569',
        bounds: RosterSourceBounds(left: 0.05, top: 0.05, right: 0.25, bottom: 0.15),
        confidence: 99,
      ),
      RosterOcrObservation(
        id: 'employee',
        text: 'นพ.สมชาย',
        bounds: RosterSourceBounds(left: 0.3, top: 0.2, right: 0.55, bottom: 0.3),
        confidence: 98,
      ),
      RosterOcrObservation(
        id: 'shift',
        text: 'P1 เช้า',
        bounds: RosterSourceBounds(left: 0.6, top: 0.2, right: 0.85, bottom: 0.3),
        confidence: 97,
      ),
    ],
  );
}

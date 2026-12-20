import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_import_provenance_json_codec.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/excel_import/domain/xlsx_embedded_media_asset.dart';

void main() {
  const codec = GridRosterImportProvenanceJsonCodec();

  GridRosterImportProvenance fixture({
    GridRosterImportLifecycle lifecycle = GridRosterImportLifecycle.prepared,
    String? sourceRevisionId = 'drive-revision-17',
    GridRosterOcrLayoutReview? ocrLayoutReview,
  }) {
    return GridRosterImportProvenance(
      importRunId: 'run-001',
      sourceFingerprint: 'sha256:source',
      parserVersion: 'grid-parser/1',
      createdAtUtc: DateTime.utc(2026, 11, 24, 10),
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'revision-7',
      lifecycle: lifecycle,
      contextIsolationEnabled: true,
      acceptedScheduleFingerprint:
          lifecycle == GridRosterImportLifecycle.committed ? 'sha256:accepted' : null,
      sourceRevisionId: sourceRevisionId,
      ocrLayoutReview: ocrLayoutReview ?? GridRosterOcrLayoutReview(
        sourceFingerprint: 'sha256:source',
        coordinateSpace: 'cropped_image_normalized_top_left',
        orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
        dateHeaderIndex: 0,
        employeeHeaderIndex: 0,
        reviewerId: 'reviewer-layout',
        reviewedAtUtc: DateTime.utc(2026, 11, 24, 10, 5),
        sourceObservationIds: const [
          'ocr-observation-0001',
          'ocr-observation-0002',
          'ocr-observation-0003',
        ],
      ),
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'sha256:original',
        croppedFingerprint: 'sha256:cropped',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: const RosterImagePixelRect(
          left: 0,
          top: 0,
          right: 1600,
          bottom: 1200,
        ),
      ),
      regionCandidates: [
        GridRosterProvenanceRegionCandidate(
          regionId: 'sheet-10:r0-2:c0-7',
          sheetId: 10,
          sheetTitle: 'X-OPD',
          startRow: 0,
          endRow: 2,
          startColumn: 0,
          endColumn: 7,
          blankColumnGaps: const [3],
          evidence: const ['blank_column_boundary_evidence'],
        ),
      ],
      sourceObservations: [
        RosterSourceObservation(
          id: 'ocr-observation-0001',
          text: 'สมชาย',
          bounds: RosterSourceBounds(left: 0.1, top: 0.2, right: 0.3, bottom: 0.25),
          confidence: 96,
        ),
        RosterSourceObservation(
          id: 'ocr-observation-0002',
          text: 'เวรเช้า',
          bounds: RosterSourceBounds(left: 0.62, top: 0.22, right: 0.68, bottom: 0.28),
          confidence: 94,
        ),
        RosterSourceObservation(
          id: 'ocr-observation-0003',
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.3, bottom: 0.15),
          confidence: 98,
        ),
      ],
      sections: [
        GridRosterProvenanceSection(
          sectionId: 'section-portable',
          title: 'PORTABLE',
          readinessCode: 'ready',
          startDate: DateTime.utc(2026, 11, 16),
          endDate: DateTime.utc(2026, 12, 15),
          sourceRegionId: 'sheet-10:r0-2:c0-7',
          sourceRegionStartRow: 0,
          sourceRegionEndRow: 2,
          sourceRegionStartColumn: 0,
          sourceRegionEndColumn: 7,
          reasonCodes: const [],
          contextSnapshot: GridRosterProvenanceSectionContext(
            contextId: 'section-context-1',
            sourceRevisionFingerprint: 'sha256:source',
            sourceRegionIdentity: '[null,null,null,null,null,"sheet-10:r0-2:c0-7",0,2,0,7]',
            dateScopeStart: DateTime.utc(2026, 11, 16),
            dateScopeEnd: DateTime.utc(2026, 12, 15),
            employeeIds: const ['employee-42', 'employee-43'],
            shiftTemplateIds: const ['template-day'],
            calendarSystem: 'gregorian',
            timeZone: 'Asia/Bangkok',
            shiftRuleFingerprint: 'sha256:shift-rules',
            calendarId: 'calendar-1',
            departmentId: 'department-1',
            usesOrganizationDepartmentIds: true,
          ),
        ),
      ],
      assignments: [
        GridRosterAssignmentProvenance(
          sourceAssignmentId: 'section-portable:B12',
          sectionId: 'section-portable',
          sourceCellReference: 'B12',
          sourceLocationKind: RosterSourceLocationKind.imageBoundingBox,
          sourceBounds: RosterSourceBounds(
            left: 0.6,
            top: 0.2,
            right: 0.7,
            bottom: 0.3,
          ),
          assignmentDate: DateTime.utc(2026, 11, 16),
          canonicalEmployeeId: 'employee-42',
          shiftTemplateId: 'template-day',
          shiftRuleKind: GridRosterShiftRuleKind.configuredTemplate,
          reviewDecision: GridRosterReviewDecision.include,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: DateTime.utc(2026, 11, 24, 10, 5),
          ocrCellMapping: GridRosterOcrCellMapping(
            sourceAssignmentId: 'section-portable:B12',
            sourceFingerprint: 'sha256:source',
            coordinateSpace: 'cropped_image_normalized_top_left',
            dateObservationId: 'ocr-observation-0003',
            employeeObservationId: 'ocr-observation-0001',
            shiftObservationId: 'ocr-observation-0002',
            reviewerId: 'reviewer-1',
            reviewedAtUtc: DateTime.utc(2026, 11, 24, 10, 5),
            dateCellBounds: RosterSourceBounds(
              left: 0.08,
              top: 0.08,
              right: 0.32,
              bottom: 0.17,
            ),
            employeeCellBounds: RosterSourceBounds(
              left: 0.08,
              top: 0.18,
              right: 0.32,
              bottom: 0.27,
            ),
            shiftCellBounds: RosterSourceBounds(
              left: 0.6,
              top: 0.2,
              right: 0.7,
              bottom: 0.3,
            ),
          ),
        ),
        GridRosterAssignmentProvenance(
          sourceAssignmentId: 'section-portable:C12',
          sectionId: 'section-portable',
          sourceCellReference: 'image:page-1:block-4',
          sourceLocationKind: RosterSourceLocationKind.imageBoundingBox,
          sourceBounds: RosterSourceBounds(
            left: 0.1,
            top: 0.2,
            right: 0.4,
            bottom: 0.5,
          ),
          reviewDecision: GridRosterReviewDecision.exclude,
          shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
          reviewerId: 'reviewer-1',
          reviewedAtUtc: DateTime.utc(2026, 11, 24, 10, 6),
        ),
      ],
      diagnostics: [
        GridRosterProvenanceDiagnostic(
          code: 'identity_ambiguous',
          severity: GridRosterDiagnosticSeverity.warning,
          sectionId: 'section-portable',
          sourceCellReference: 'B13',
        ),
      ],
    );
  }

  test('round-trips section, assignment, review and diagnostic evidence', () {
    final original = fixture();
    final encoded = codec.encode(original);
    final decoded = codec.decode(encoded);

    expect(decoded.importRunId, original.importRunId);
    expect(decoded.sourceRevisionId, original.sourceRevisionId);
    expect(decoded.imageProvenance?.originalFingerprint, 'sha256:original');
    expect(decoded.imageProvenance?.croppedFingerprint, 'sha256:cropped');
    expect(decoded.imageProvenance?.originalWidth, 1600);
    expect(decoded.imageProvenance?.cropRectInOriginalImage?.right, 1600);
    expect(decoded.imageProvenance?.hasOriginalImageTransform, isTrue);
    expect(decoded.createdAtUtc, original.createdAtUtc);
    expect(decoded.sections.single.startDate, DateTime.utc(2026, 11, 16));
    expect(decoded.sections.single.sourceRegionId, 'sheet-10:r0-2:c0-7');
    expect(decoded.sections.single.sourceRegionStartRow, 0);
    expect(decoded.sections.single.sourceRegionEndRow, 2);
    expect(decoded.sections.single.sourceRegionStartColumn, 0);
    expect(decoded.sections.single.sourceRegionEndColumn, 7);
    expect(decoded.contextIsolationEnabled, isTrue);
    final context = decoded.sections.single.contextSnapshot!;
    expect(context.contextId, 'section-context-1');
    expect(context.sourceRevisionFingerprint, 'sha256:source');
    expect(
      context.sourceRegionIdentity,
      '[null,null,null,null,null,"sheet-10:r0-2:c0-7",0,2,0,7]',
    );
    expect(context.dateScopeStart, DateTime.utc(2026, 11, 16));
    expect(context.dateScopeEnd, DateTime.utc(2026, 12, 15));
    expect(context.employeeIds, ['employee-42', 'employee-43']);
    expect(context.shiftTemplateIds, ['template-day']);
    expect(context.calendarSystem, 'gregorian');
    expect(context.timeZone, 'Asia/Bangkok');
    expect(context.shiftRuleFingerprint, 'sha256:shift-rules');
    expect(context.calendarId, 'calendar-1');
    expect(context.departmentId, 'department-1');
    expect(context.usesOrganizationDepartmentIds, isTrue);
    expect(decoded.regionCandidates, hasLength(1));
    expect(decoded.regionCandidates.single.regionId, 'sheet-10:r0-2:c0-7');
    expect(decoded.regionCandidates.single.blankColumnGaps, [3]);
    expect(encoded, isNot(contains('sourceCells')));
    expect(encoded, isNot(contains('สมชาย')));
    expect(decoded.assignments.map((item) => item.reviewDecision), [
      GridRosterReviewDecision.include,
      GridRosterReviewDecision.exclude,
    ]);
    expect(decoded.assignments.first.canonicalEmployeeId, 'employee-42');
    expect(decoded.assignments.first.shiftTemplateId, 'template-day');
    expect(
      decoded.assignments.first.ocrCellMapping!.shiftCellBounds!.left,
      0.6,
    );
    expect(
      decoded.assignments.first.ocrCellMapping!.shiftObservationId,
      'ocr-observation-0002',
    );
    expect(decoded.assignments.first.sourceLocationKind, RosterSourceLocationKind.imageBoundingBox);
    expect(decoded.assignments.last.sourceLocationKind, RosterSourceLocationKind.imageBoundingBox);
    expect(decoded.assignments.last.sourceBounds?.right, 0.4);
    expect(decoded.diagnostics.single.code, 'identity_ambiguous');
    expect(decoded.sourceObservations, hasLength(3));
    final redactedEmployeeObservation = decoded.sourceObservations
        .singleWhere((item) => item.id == 'ocr-observation-0001');
    expect(redactedEmployeeObservation.text, '[redacted]');
    expect(redactedEmployeeObservation.textRedacted, isTrue);
    expect(redactedEmployeeObservation.bounds.top, 0.2);
    expect(redactedEmployeeObservation.confidence, 96);
  });


  test('round-trips page-scoped PDF section, assignment and OCR observation evidence', () {
    final original = GridRosterImportProvenance(
      importRunId: 'pdf-run',
      sourceFingerprint: 'sha256:pdf',
      parserVersion: 'grid-parser/1',
      createdAtUtc: DateTime.utc(2026, 12, 11),
      targetScheduleId: 'schedule-pdf',
      targetScheduleRevision: 'revision-1',
      lifecycle: GridRosterImportLifecycle.prepared,
      sections: [
        GridRosterProvenanceSection(
          sectionId: 'pdf-page-0',
          title: 'US Clinic',
          readinessCode: 'ready',
          sourceSheetId: 0,
          sourceSheetTitle: 'Roster.pdf • Page 1',
          sourcePageIndex: 0,
          sourcePageFingerprint: 'sha256:page-0',
          reasonCodes: const [],
        ),
        GridRosterProvenanceSection(
          sectionId: 'pdf-page-1',
          title: 'US Clinic',
          readinessCode: 'ready',
          sourceSheetId: 1,
          sourceSheetTitle: 'Roster.pdf • Page 2',
          sourcePageIndex: 1,
          sourcePageFingerprint: 'sha256:page-1',
          reasonCodes: const [],
        ),
      ],
      assignments: [
        GridRosterAssignmentProvenance(
          sourceAssignmentId: 'page-0:A1',
          sectionId: 'pdf-page-0',
          sourceCellReference: 'A1',
          sourcePageIndex: 0,
          sourceLocationKind: RosterSourceLocationKind.ocrTextSequence,
          reviewDecision: GridRosterReviewDecision.exclude,
          shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
          reviewerId: 'reviewer',
          reviewedAtUtc: DateTime.utc(2026, 12, 11),
        ),
        GridRosterAssignmentProvenance(
          sourceAssignmentId: 'page-1:A1',
          sectionId: 'pdf-page-1',
          sourceCellReference: 'A1',
          sourcePageIndex: 1,
          sourceLocationKind: RosterSourceLocationKind.ocrTextSequence,
          reviewDecision: GridRosterReviewDecision.exclude,
          shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
          reviewerId: 'reviewer',
          reviewedAtUtc: DateTime.utc(2026, 12, 11),
        ),
      ],
      diagnostics: const [],
      sourceObservations: [
        RosterSourceObservation(
          id: 'page-0:word-1',
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.3, bottom: 0.2),
          pageIndex: 0,
        ),
        RosterSourceObservation(
          id: 'page-1:word-1',
          text: '02/12/2569',
          bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.3, bottom: 0.2),
          pageIndex: 1,
        ),
      ],
    );

    final decoded = codec.decode(codec.encode(original));

    expect(decoded.sections.map((item) => item.sourcePageIndex), [0, 1]);
    expect(decoded.sections.map((item) => item.sourceSheetId), [0, 1]);
    expect(
      decoded.sections.map((item) => item.sourceSheetTitle),
      ['Roster.pdf • Page 1', 'Roster.pdf • Page 2'],
    );
    expect(
      decoded.sections.map((item) => item.sourcePageFingerprint),
      ['sha256:page-0', 'sha256:page-1'],
    );
    expect(decoded.assignments.map((item) => item.sourcePageIndex), [0, 1]);
    expect(decoded.sourceObservations.map((item) => item.pageIndex), [0, 1]);
    expect(decoded.sourceObservations.first.text, '[redacted]');
  });


  test('rejects an OCR assignment mapping that mixes observations from PDF pages', () {
    expect(
      () => GridRosterImportProvenance(
        importRunId: 'pdf-run-cross-page',
        sourceFingerprint: 'sha256:pdf',
        parserVersion: 'grid-parser/1',
        createdAtUtc: DateTime.utc(2026, 12, 11),
        targetScheduleId: 'schedule-pdf',
        targetScheduleRevision: 'revision-1',
        lifecycle: GridRosterImportLifecycle.prepared,
        sections: [
          GridRosterProvenanceSection(
            sectionId: 'pdf-page-0',
            title: 'Roster.pdf • Page 1',
            readinessCode: 'ready',
            sourcePageIndex: 0,
            sourcePageFingerprint: 'sha256:page-0',
            reasonCodes: const [],
          ),
        ],
        assignments: [
          GridRosterAssignmentProvenance(
            sourceAssignmentId: 'page-0:A1',
            sectionId: 'pdf-page-0',
            sourceCellReference: 'A1',
            sourcePageIndex: 0,
            sourceLocationKind: RosterSourceLocationKind.pdfTextGeometry,
            reviewDecision: GridRosterReviewDecision.include,
            shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
            reviewerId: 'reviewer',
            reviewedAtUtc: DateTime.utc(2026, 12, 11),
            ocrCellMapping: GridRosterOcrCellMapping(
              sourceAssignmentId: 'page-0:A1',
              sourceFingerprint: 'sha256:pdf',
              coordinateSpace: 'cropped_image_normalized_top_left',
              dateObservationId: 'page-0:date',
              employeeObservationId: 'page-1:employee',
              shiftObservationId: 'page-0:shift',
              reviewerId: 'reviewer',
              reviewedAtUtc: DateTime.utc(2026, 12, 11),
            ),
          ),
        ],
        diagnostics: const [],
        sourceObservations: [
          RosterSourceObservation(
            id: 'page-0:date',
            text: '01/12/2569',
            bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.2, bottom: 0.2),
            pageIndex: 0,
          ),
          RosterSourceObservation(
            id: 'page-1:employee',
            text: 'A Person',
            bounds: RosterSourceBounds(left: 0.2, top: 0.1, right: 0.3, bottom: 0.2),
            pageIndex: 1,
          ),
          RosterSourceObservation(
            id: 'page-0:shift',
            text: 'GEN',
            bounds: RosterSourceBounds(left: 0.3, top: 0.1, right: 0.4, bottom: 0.2),
            pageIndex: 0,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('rejects assignment provenance attached to a different PDF page than its section', () {
    expect(
      () => GridRosterImportProvenance(
        importRunId: 'pdf-run-invalid',
        sourceFingerprint: 'sha256:pdf',
        parserVersion: 'grid-parser/1',
        createdAtUtc: DateTime.utc(2026, 12, 11),
        targetScheduleId: 'schedule-pdf',
        targetScheduleRevision: 'revision-1',
        lifecycle: GridRosterImportLifecycle.prepared,
        sections: [
          GridRosterProvenanceSection(
            sectionId: 'pdf-page-0',
            title: 'Roster.pdf • Page 1',
            readinessCode: 'ready',
            sourcePageIndex: 0,
            sourcePageFingerprint: 'sha256:page-0',
            reasonCodes: const [],
          ),
        ],
        assignments: [
          GridRosterAssignmentProvenance(
            sourceAssignmentId: 'page-1:A1',
            sectionId: 'pdf-page-0',
            sourceCellReference: 'A1',
            sourcePageIndex: 1,
            sourceLocationKind: RosterSourceLocationKind.ocrTextSequence,
            reviewDecision: GridRosterReviewDecision.exclude,
            shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
            reviewerId: 'reviewer',
            reviewedAtUtc: DateTime.utc(2026, 12, 11),
          ),
        ],
        diagnostics: const [],
      ),
      throwsArgumentError,
    );
  });

  test('committed lifecycle requires accepted schedule fingerprint', () {
    final committed = fixture(lifecycle: GridRosterImportLifecycle.committed);
    expect(
      codec.decode(codec.encode(committed)).acceptedScheduleFingerprint,
      'sha256:accepted',
    );
  });

  test('decodes older schema-one envelopes without a source revision id', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    provenance.remove('sourceRevisionId');
    provenance.remove('imageProvenance');
    provenance.remove('sourceObservations');
    final assignments = provenance['assignments']! as List<Object?>;
    (assignments.first! as Map<String, Object?>).remove('sourceLocationKind');

    final decoded = codec.decode(jsonEncode(json));

    expect(decoded.sourceRevisionId, isNull);
    expect(decoded.regionCandidates, hasLength(1));
    expect(decoded.imageProvenance, isNull);
    expect(decoded.sourceObservations, isEmpty);
    expect(decoded.ocrLayoutReview, isNull);
    expect(decoded.sectionOcrLayoutReviews, isEmpty);
    expect(decoded.assignments.first.sourceLocationKind, isNull);
    expect(decoded.assignments.first.ocrCellMapping, isNull);
  });

  test(
    'fails closed when an isolated legacy section has no source-region identity',
    () {
      final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
      final provenance = json['provenance']! as Map<String, Object?>;
      provenance.remove('regionCandidates');
      final sections = provenance['sections']! as List<Object?>;
      final section = sections.single! as Map<String, Object?>;
      section.remove('sourceRegionId');
      section.remove('sourceRegionStartRow');
      section.remove('sourceRegionEndRow');
      section.remove('sourceRegionStartColumn');
      section.remove('sourceRegionEndColumn');

      expect(
        () => codec.decode(jsonEncode(json)),
        throwsFormatException,
      );
    },
  );

  test('rejects accepted section bounds that do not match a source candidate', () {
    final original = fixture();
    final section = original.sections.single;
    final mismatchedSection = GridRosterProvenanceSection(
      sectionId: section.sectionId,
      title: section.title,
      readinessCode: section.readinessCode,
      startDate: section.startDate,
      endDate: section.endDate,
      sourceRegionId: section.sourceRegionId,
      sourceRegionStartRow: section.sourceRegionStartRow,
      sourceRegionEndRow: section.sourceRegionEndRow,
      sourceRegionStartColumn: section.sourceRegionStartColumn,
      sourceRegionEndColumn: 6,
      reasonCodes: section.reasonCodes,
      ocrObservationIds: section.ocrObservationIds,
    );

    expect(
      () => GridRosterImportProvenance(
        importRunId: original.importRunId,
        sourceFingerprint: original.sourceFingerprint,
        parserVersion: original.parserVersion,
        createdAtUtc: original.createdAtUtc,
        targetScheduleId: original.targetScheduleId,
        targetScheduleRevision: original.targetScheduleRevision,
        lifecycle: original.lifecycle,
        acceptedScheduleFingerprint: original.acceptedScheduleFingerprint,
        sourceRevisionId: original.sourceRevisionId,
        imageProvenance: original.imageProvenance,
        ocrLayoutReview: original.ocrLayoutReview,
        sectionOcrLayoutReviews: original.sectionOcrLayoutReviews,
        regionCandidates: original.regionCandidates,
        sourceObservations: original.sourceObservations,
        sections: [mismatchedSection],
        assignments: original.assignments,
        diagnostics: original.diagnostics,
      ),
      throwsArgumentError,
    );
  });


  test('rejects an OCR layout that combines different embedded media anchors', () {
    const coordinateSpace = 'xlsx_embedded_image_normalized_top_left';
    const firstSource = XlsxEmbeddedMediaSource(
      worksheetName: 'November',
      drawingPartName: 'xl/drawings/drawing1.xml',
      anchorType: 'oneCellAnchor',
      relationshipId: 'rIdFirst',
    );
    const secondSource = XlsxEmbeddedMediaSource(
      worksheetName: 'December',
      drawingPartName: 'xl/drawings/drawing2.xml',
      anchorType: 'oneCellAnchor',
      relationshipId: 'rIdSecond',
    );
    final asset = XlsxEmbeddedMediaAsset(
      workbookFingerprint: 'sha256:multi-sheet-workbook',
      mediaPartName: 'xl/media/shared.png',
      sha256: 'sha256:shared-media',
      mimeType: 'image/png',
      width: 100,
      height: 50,
      sources: const [firstSource, secondSource],
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    final firstId = asset.sourceIdentityFor(firstSource);
    final secondId = asset.sourceIdentityFor(secondSource);
    final observations = [
      RosterSourceObservation(
        id: 'first-observation',
        text: 'P1',
        bounds: RosterSourceBounds(
          left: 0.1,
          top: 0.1,
          right: 0.3,
          bottom: 0.3,
        ),
        sourceAssetId: firstId,
        coordinateSpace: coordinateSpace,
      ),
      RosterSourceObservation(
        id: 'second-observation',
        text: 'P2',
        bounds: RosterSourceBounds(
          left: 0.5,
          top: 0.5,
          right: 0.7,
          bottom: 0.7,
        ),
        sourceAssetId: secondId,
        coordinateSpace: coordinateSpace,
      ),
    ];

    expect(
      () => GridRosterImportProvenance(
        importRunId: 'multi-anchor-run',
        sourceFingerprint: 'sha256:multi-sheet-workbook',
        parserVersion: 'grid-parser/1',
        createdAtUtc: DateTime.utc(2026, 12, 20),
        targetScheduleId: 'schedule-multi-anchor',
        targetScheduleRevision: 'revision-1',
        lifecycle: GridRosterImportLifecycle.prepared,
        sections: const [],
        assignments: const [],
        diagnostics: const [],
        embeddedMediaEvidence: [
          XlsxEmbeddedMediaEvidence.fromAsset(
            asset,
            ocrObservationIds: const [
              'first-observation',
              'second-observation',
            ],
            coordinateSpace: coordinateSpace,
          ),
        ],
        sourceObservations: observations,
        ocrLayoutReview: GridRosterOcrLayoutReview(
          sourceFingerprint: 'sha256:multi-sheet-workbook',
          coordinateSpace: coordinateSpace,
          sourceAssetId: firstId,
          orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
          dateHeaderIndex: 0,
          employeeHeaderIndex: 0,
          reviewerId: 'reviewer',
          reviewedAtUtc: DateTime.utc(2026, 12, 20),
          sourceObservationIds: const [
            'first-observation',
            'second-observation',
          ],
        ),
      ),
      throwsArgumentError,
    );
  });

  test('round-trips redacted embedded-media OCR lineage without image bytes', () {
    const coordinateSpace = 'xlsx_embedded_image_normalized_top_left';
    final evidence = XlsxEmbeddedMediaEvidence(
      workbookFingerprint: 'sha256:workbook',
      mediaPartName: 'xl/media/roster.png',
      sha256: 'sha256:media',
      mimeType: 'image/png',
      width: 1200,
      height: 800,
      sources: const [
        XlsxEmbeddedMediaSource(
          worksheetName: 'November',
          drawingPartName: 'xl/drawings/drawing2.xml',
          anchorType: 'twoCellAnchor',
          relationshipId: 'rIdRoster',
          fromRowIndex: 4,
          fromColumnIndex: 2,
          toRowIndex: 28,
          toColumnIndex: 16,
        ),
      ],
      ocrObservationIds: const ['media-ocr-0001'],
      coordinateSpace: coordinateSpace,
    );
    final original = GridRosterImportProvenance(
      importRunId: 'xlsx-image-run',
      sourceFingerprint: 'sha256:workbook',
      parserVersion: 'grid-parser/1',
      createdAtUtc: DateTime.utc(2026, 12, 19),
      targetScheduleId: 'schedule-image',
      targetScheduleRevision: 'revision-1',
      lifecycle: GridRosterImportLifecycle.prepared,
      sections: const [],
      assignments: const [],
      diagnostics: const [],
      embeddedMediaEvidence: [evidence],
      ocrLayoutReview: GridRosterOcrLayoutReview(
        sourceFingerprint: 'sha256:workbook',
        coordinateSpace: coordinateSpace,
        sourceAssetId: evidence.sourceIdentityFor(evidence.sources.single),
        orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
        dateHeaderIndex: 0,
        employeeHeaderIndex: 0,
        reviewerId: 'reviewer',
        reviewedAtUtc: DateTime.utc(2026, 12, 19),
        sourceObservationIds: const ['media-ocr-0001'],
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'media-ocr-0001',
          text: 'P1 เช้า',
          bounds: RosterSourceBounds(
            left: 0.1,
            top: 0.2,
            right: 0.35,
            bottom: 0.4,
          ),
          confidence: 96,
          coordinateSpace: coordinateSpace,
          sourceAssetId: evidence.sourceIdentityFor(evidence.sources.single),
        ),
      ],
    );

    final encoded = codec.encode(original);
    final legacyEnvelope = jsonDecode(encoded) as Map<String, dynamic>;
    final legacyProvenance = Map<String, dynamic>.from(
      legacyEnvelope['provenance'] as Map,
    );
    final legacyObservations =
        (legacyProvenance['sourceObservations'] as List).map((entry) {
          final observation = Map<String, dynamic>.from(entry as Map);
          observation.remove('sourceAssetId');
          return observation;
        }).toList(growable: false);
    legacyProvenance['sourceObservations'] = legacyObservations;
    final legacyLayout = Map<String, dynamic>.from(
      legacyProvenance['ocrLayoutReview'] as Map,
    );
    legacyLayout.remove('sourceAssetId');
    legacyProvenance['ocrLayoutReview'] = legacyLayout;
    legacyEnvelope['provenance'] = legacyProvenance;
    final decoded = codec.decode(jsonEncode(legacyEnvelope));
    final restored = decoded.embeddedMediaEvidence.single;

    expect(restored.workbookFingerprint, 'sha256:workbook');
    expect(restored.mediaPartName, 'xl/media/roster.png');
    expect(restored.sha256, 'sha256:media');
    expect(restored.mimeType, 'image/png');
    expect(restored.width, 1200);
    expect(restored.height, 800);
    expect(restored.sources.single.worksheetName, 'November');
    expect(restored.sources.single.drawingPartName, 'xl/drawings/drawing2.xml');
    expect(restored.sources.single.anchorType, 'twoCellAnchor');
    expect(restored.sources.single.relationshipId, 'rIdRoster');
    expect(restored.sources.single.fromRowIndex, 4);
    expect(restored.sources.single.toColumnIndex, 16);
    expect(restored.ocrObservationIds, ['media-ocr-0001']);
    expect(decoded.sourceObservations.single.sourceAssetId, evidence.sourceIdentityFor(evidence.sources.single));
    expect(decoded.ocrLayoutReview!.sourceAssetId, evidence.sourceIdentityFor(evidence.sources.single));
    expect(restored.coordinateSpace, coordinateSpace);
    expect(decoded.sourceObservations.single.text, '[redacted]');
    expect(decoded.sourceObservations.single.textRedacted, isTrue);
    expect(decoded.sourceObservations.single.coordinateSpace, coordinateSpace);
    expect(encoded, isNot(contains('P1 เช้า')));
    expect(encoded, isNot(contains('base64')));
  });

  test('unsupported schema versions fail explicitly', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    json['version'] = 2;
    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<UnsupportedGridRosterProvenanceVersionException>()),
    );
  });

  test('missing required fields fail explicitly', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    provenance.remove('sourceFingerprint');
    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<GridRosterProvenanceCodecException>()),
    );
  });

  test('unknown enum values fail closed', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    provenance['lifecycle'] = 'maybe';
    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<GridRosterProvenanceCodecException>()),
    );
  });

  test('rejects unknown source-location kinds', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final assignments = provenance['assignments']! as List<Object?>;
    (assignments.first! as Map<String, Object?>)['sourceLocationKind'] = 'guessedGridCell';

    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<GridRosterProvenanceCodecException>()),
    );
  });

  test('round-trips reviewer-confirmed OCR layout mapping', () {
    final review = GridRosterOcrLayoutReview(
      sourceFingerprint: 'sha256:source',
      coordinateSpace: 'cropped_image_normalized_top_left',
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      dateHeaderIndices: const [0, 1],
      employeeHeaderIndices: const [0, 1],
      reviewerId: 'reviewer-ocr',
      reviewedAtUtc: DateTime.utc(2026, 12, 7, 12),
      sourceObservationIds: const [
        'ocr-observation-0001',
        'ocr-observation-0002',
        'ocr-observation-0003',
      ],
    );
    final original = fixture(ocrLayoutReview: review);
    final decoded = codec.decode(codec.encode(original));

    expect(decoded.ocrLayoutReview, isNotNull);
    expect(decoded.ocrLayoutReview!.sourceFingerprint, 'sha256:source');
    expect(decoded.ocrLayoutReview!.orientation,
        GridRosterOcrLayoutOrientation.datesAcrossColumns);
    expect(decoded.ocrLayoutReview!.dateHeaderIndex, 0);
    expect(decoded.ocrLayoutReview!.employeeHeaderIndex, 0);
    expect(decoded.ocrLayoutReview!.dateHeaderIndices, [0, 1]);
    expect(decoded.ocrLayoutReview!.employeeHeaderIndices, [0, 1]);
    expect(decoded.ocrLayoutReview!.reviewerId, 'reviewer-ocr');
    expect(decoded.ocrLayoutReview!.sourceObservationIds,
        ['ocr-observation-0001', 'ocr-observation-0002', 'ocr-observation-0003']);
  });

  test('decodes schema-one OCR layout reviews without multi-level index arrays', () {
    final review = GridRosterOcrLayoutReview(
      sourceFingerprint: 'sha256:source',
      coordinateSpace: 'cropped_image_normalized_top_left',
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'reviewer-ocr',
      reviewedAtUtc: DateTime.utc(2026, 12, 7, 12),
      sourceObservationIds: const [
        'ocr-observation-0001',
        'ocr-observation-0002',
        'ocr-observation-0003',
      ],
    );
    final json = jsonDecode(codec.encode(fixture(ocrLayoutReview: review)))
        as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final layout = provenance['ocrLayoutReview']! as Map<String, Object?>;
    layout.remove('dateHeaderIndices');
    layout.remove('employeeHeaderIndices');
    final decoded = codec.decode(jsonEncode(json));
    expect(decoded.ocrLayoutReview!.dateHeaderIndices, [0]);
    expect(decoded.ocrLayoutReview!.employeeHeaderIndices, [0]);
  });

  test('decodes legacy schema-one envelopes without context snapshots', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    provenance.remove('contextIsolationEnabled');
    final sections = provenance['sections']! as List<Object?>;
    (sections.single! as Map<String, Object?>).remove('contextSnapshot');

    final decoded = codec.decode(jsonEncode(json));

    expect(decoded.contextIsolationEnabled, isFalse);
    expect(decoded.sections.single.contextSnapshot, isNull);
  });

  test('fails closed when isolated included assignments lose their context', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final sections = provenance['sections']! as List<Object?>;
    (sections.single! as Map<String, Object?>).remove('contextSnapshot');

    expect(() => codec.decode(jsonEncode(json)), throwsA(isA<GridRosterProvenanceCodecException>()));
  });

  test('fails closed when isolated included assignments lose their date', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final assignments = provenance['assignments']! as List<Object?>;
    for (final assignment in assignments) {
      (assignment! as Map<String, Object?>).remove('assignmentDate');
    }

    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<GridRosterProvenanceCodecException>()),
    );
  });

  test('rejects an included employee outside the persisted context allow-list', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final sections = provenance['sections']! as List<Object?>;
    final section = sections.single! as Map<String, Object?>;
    final context = section['contextSnapshot']! as Map<String, Object?>;
    context['employeeIds'] = ['employee-other'];

    expect(() => codec.decode(jsonEncode(json)), throwsA(isA<GridRosterProvenanceCodecException>()));
  });

  test('rejects a shift template outside the persisted context allow-list', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final sections = provenance['sections']! as List<Object?>;
    final section = sections.single! as Map<String, Object?>;
    final context = section['contextSnapshot']! as Map<String, Object?>;
    context['shiftTemplateIds'] = <String>[];

    expect(() => codec.decode(jsonEncode(json)), throwsA(isA<GridRosterProvenanceCodecException>()));
  });

  test('rejects a context snapshot bound to another source revision', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final sections = provenance['sections']! as List<Object?>;
    final section = sections.single! as Map<String, Object?>;
    final context = section['contextSnapshot']! as Map<String, Object?>;
    context['sourceRevisionFingerprint'] = 'sha256:stale-source';

    expect(() => codec.decode(jsonEncode(json)), throwsA(isA<GridRosterProvenanceCodecException>()));
  });

  test('rejects a context scope that excludes an included assignment date', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final sections = provenance['sections']! as List<Object?>;
    final section = sections.single! as Map<String, Object?>;
    final context = section['contextSnapshot']! as Map<String, Object?>;
    context['dateScopeEnd'] = '2026-11-15';

    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<GridRosterProvenanceCodecException>()),
    );
  });

  test('continues decoding legacy image assignments without OCR cell mappings', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final assignments = provenance['assignments']! as List<Object?>;
    final assignment = assignments.first! as Map<String, Object?>;
    assignment.remove('ocrCellMapping');

    final decoded = codec.decode(jsonEncode(json));

    expect(decoded.imageProvenance, isNotNull);
    expect(decoded.assignments.first.ocrCellMapping, isNull);
    expect(decoded.assignments.first.reviewDecision, GridRosterReviewDecision.include);
  });

  test('decodes legacy OCR mappings without semantic cell-bound fields', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final assignments = provenance['assignments']! as List<Object?>;
    final assignment = assignments.first! as Map<String, Object?>;
    final mapping = assignment['ocrCellMapping']! as Map<String, Object?>;
    mapping.remove('dateCellBounds');
    mapping.remove('employeeCellBounds');
    mapping.remove('shiftCellBounds');

    final decoded = codec.decode(jsonEncode(json));

    expect(decoded.assignments.first.ocrCellMapping, isNotNull);
    expect(decoded.assignments.first.ocrCellMapping!.dateCellBounds, isNull);
    expect(decoded.assignments.first.ocrCellMapping!.employeeCellBounds, isNull);
    expect(decoded.assignments.first.ocrCellMapping!.shiftCellBounds, isNull);
  });

  test('rejects journal cell bounds that do not contain selected shift evidence', () {
    final json = jsonDecode(codec.encode(fixture())) as Map<String, Object?>;
    final provenance = json['provenance']! as Map<String, Object?>;
    final assignments = provenance['assignments']! as List<Object?>;
    final assignment = assignments.first! as Map<String, Object?>;
    final mapping = assignment['ocrCellMapping']! as Map<String, Object?>;
    final invalidBounds = {
      'left': 0.1,
      'top': 0.1,
      'right': 0.2,
      'bottom': 0.2,
    };
    mapping['shiftCellBounds'] = invalidBounds;
    assignment['sourceBounds'] = invalidBounds;

    expect(
      () => codec.decode(jsonEncode(json)),
      throwsA(isA<GridRosterProvenanceCodecException>()),
    );
  });

  test('serialized envelope does not contain workbook bytes or raw cell values', () {
    final encoded = codec.encode(fixture());
    expect(encoded, isNot(contains('workbookBytes')));
    expect(encoded, isNot(contains('rawCellValue')));
    expect(encoded, isNot(contains('สมชาย')));
    expect(encoded, contains('sourceCellReference'));
  });

  test('final review decisions require reviewer evidence', () {
    expect(
      () => GridRosterAssignmentProvenance(
        sourceAssignmentId: 'a1',
        sectionId: 's1',
        reviewDecision: GridRosterReviewDecision.include,
        shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
      ),
      throwsArgumentError,
    );
  });

  test('committed envelope cannot omit accepted fingerprint', () {
    expect(
      () => GridRosterImportProvenance(
        importRunId: 'run',
        sourceFingerprint: 'source',
        parserVersion: '1',
        createdAtUtc: DateTime.utc(2026),
        targetScheduleId: 'schedule',
        targetScheduleRevision: 'rev',
        lifecycle: GridRosterImportLifecycle.committed,
        sections: const [],
        assignments: const [],
        diagnostics: const [],
      ),
      throwsArgumentError,
    );
  });

  test('included assignments require canonical identity and resolved rule', () {
    expect(
      () => GridRosterAssignmentProvenance(
        sourceAssignmentId: 'a2',
        sectionId: 's1',
        reviewDecision: GridRosterReviewDecision.include,
        shiftRuleKind: GridRosterShiftRuleKind.builtInRule,
        reviewerId: 'reviewer',
        reviewedAtUtc: DateTime.utc(2026, 11, 24),
      ),
      throwsArgumentError,
    );
    expect(
      () => GridRosterAssignmentProvenance(
        sourceAssignmentId: 'a3',
        sectionId: 's1',
        canonicalEmployeeId: 'employee',
        reviewDecision: GridRosterReviewDecision.include,
        shiftRuleKind: GridRosterShiftRuleKind.ambiguousTemplate,
        reviewerId: 'reviewer',
        reviewedAtUtc: DateTime.utc(2026, 11, 24),
      ),
      throwsArgumentError,
    );
  });

  test('committed envelope cannot retain pending assignments', () {
    expect(
      () => GridRosterImportProvenance(
        importRunId: 'run',
        sourceFingerprint: 'source',
        parserVersion: '1',
        createdAtUtc: DateTime.utc(2026),
        targetScheduleId: 'schedule',
        targetScheduleRevision: 'rev',
        lifecycle: GridRosterImportLifecycle.committed,
        acceptedScheduleFingerprint: 'accepted',
        sections: [
          GridRosterProvenanceSection(
            sectionId: 's1',
            title: 'Section',
            readinessCode: 'ready',
            reasonCodes: const [],
          ),
        ],
        assignments: [
          GridRosterAssignmentProvenance(
            sourceAssignmentId: 'a1',
            sectionId: 's1',
            reviewDecision: GridRosterReviewDecision.pending,
            shiftRuleKind: GridRosterShiftRuleKind.unresolved,
          ),
        ],
        diagnostics: const [],
      ),
      throwsArgumentError,
    );
  });

}

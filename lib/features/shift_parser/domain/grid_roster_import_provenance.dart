import 'dart:convert';

import 'roster_source_location.dart';
import '../../excel_import/domain/xlsx_embedded_media_asset.dart';

/// Durable, privacy-minimizing evidence for one Grid workbook import.
enum GridRosterImportLifecycle { prepared, committed, aborted }

enum GridRosterOcrLayoutOrientation { datesAcrossColumns, datesDownRows }

/// Explicit reviewer mapping of the OCR table's two semantic header axes.
/// This records interpretation only; it does not create assignment cells.
class GridRosterOcrLayoutReview {
  GridRosterOcrLayoutReview({
    required this.sourceFingerprint,
    required this.coordinateSpace,
    this.sourceAssetId,
    required this.orientation,
    required this.dateHeaderIndex,
    required this.employeeHeaderIndex,
    List<int>? dateHeaderIndices,
    List<int>? employeeHeaderIndices,
    required this.reviewerId,
    required DateTime reviewedAtUtc,
    required List<String> sourceObservationIds,
  }) : reviewedAtUtc = reviewedAtUtc.toUtc(),
       dateHeaderIndices = List.unmodifiable(dateHeaderIndices ?? [dateHeaderIndex]),
       employeeHeaderIndices = List.unmodifiable(employeeHeaderIndices ?? [employeeHeaderIndex]),
       sourceObservationIds = List.unmodifiable(sourceObservationIds) {
    _requireText(sourceFingerprint, 'sourceFingerprint');
    _requireText(coordinateSpace, 'coordinateSpace');
    if (sourceAssetId != null) _requireText(sourceAssetId!, 'sourceAssetId');
    _requireText(reviewerId, 'reviewerId');
    for (final entry in <String, List<int>>{
      'dateHeaderIndices': this.dateHeaderIndices,
      'employeeHeaderIndices': this.employeeHeaderIndices,
    }.entries) {
      if (entry.value.isEmpty ||
          entry.value.any((index) => index < 0) ||
          entry.value.toSet().length != entry.value.length) {
        throw ArgumentError('${entry.key} must contain unique, non-negative header indices.');
      }
    }
    if (this.dateHeaderIndices.first != dateHeaderIndex ||
        this.employeeHeaderIndices.first != employeeHeaderIndex) {
      throw ArgumentError('Legacy primary header indices must match the first selected level.');
    }
    if (this.sourceObservationIds.isEmpty ||
        this.sourceObservationIds.any((id) => id.trim().isEmpty) ||
        this.sourceObservationIds.toSet().length != this.sourceObservationIds.length) {
      throw ArgumentError('OCR layout review requires unique source observation IDs.');
    }
  }

  final String sourceFingerprint;
  final String coordinateSpace;
  /// One exact XLSX media-anchor occurrence; null for PDF/standalone images.
  final String? sourceAssetId;
  final GridRosterOcrLayoutOrientation orientation;
  /// Row index when datesAcrossColumns; column index when datesDownRows.
  final int dateHeaderIndex;
  /// Column index when datesAcrossColumns; row index when datesDownRows.
  final int employeeHeaderIndex;
  /// All reviewer-selected header levels, ordered from primary to secondary.
  final List<int> dateHeaderIndices;
  final List<int> employeeHeaderIndices;
  final String reviewerId;
  final DateTime reviewedAtUtc;
  final List<String> sourceObservationIds;
}

/// A reviewer-confirmed OCR layout scoped to one independently parsed section.
/// The referenced observations must belong to this section's source region.
class GridRosterSectionOcrLayoutReview {
  GridRosterSectionOcrLayoutReview({
    required this.sectionId,
    required this.layoutReview,
  }) {
    _requireText(sectionId, 'sectionId');
  }

  final String sectionId;
  final GridRosterOcrLayoutReview layoutReview;
}

/// Reviewer-attested binding from a parsed assignment to OCR evidence.
/// No proximity-based or inferred mapping is accepted.
class GridRosterOcrCellMapping {
  GridRosterOcrCellMapping({
    required this.sourceAssignmentId,
    required this.sourceFingerprint,
    required this.coordinateSpace,
    this.sourceAssetId,
    List<String>? dateObservationIds,
    List<String>? employeeObservationIds,
    List<String>? shiftObservationIds,
    String? dateObservationId,
    String? employeeObservationId,
    String? shiftObservationId,
    required this.reviewerId,
    required DateTime reviewedAtUtc,
    this.dateCellBounds,
    this.employeeCellBounds,
    this.shiftCellBounds,
  }) : reviewedAtUtc = reviewedAtUtc.toUtc(),
       dateObservationIds = List.unmodifiable(
         dateObservationIds ?? [?dateObservationId],
       ),
       employeeObservationIds = List.unmodifiable(
         employeeObservationIds ?? [?employeeObservationId],
       ),
       shiftObservationIds = List.unmodifiable(
         shiftObservationIds ?? [?shiftObservationId],
       ) {
    for (final entry in <String, String>{
      'sourceAssignmentId': sourceAssignmentId,
      'sourceFingerprint': sourceFingerprint,
      'coordinateSpace': coordinateSpace,
      'reviewerId': reviewerId,
    }.entries) {
      _requireText(entry.value, entry.key);
    }
    if (sourceAssetId != null) _requireText(sourceAssetId!, 'sourceAssetId');
    for (final role in <String, List<String>>{
      'dateObservationIds': this.dateObservationIds,
      'employeeObservationIds': this.employeeObservationIds,
      'shiftObservationIds': this.shiftObservationIds,
    }.entries) {
      if (role.value.isEmpty ||
          role.value.any((id) => id.trim().isEmpty) ||
          role.value.toSet().length != role.value.length) {
        throw ArgumentError('${role.key} must contain unique, non-empty observation IDs.');
      }
    }
    final allRoleObservationIds = [
      ...this.dateObservationIds,
      ...this.employeeObservationIds,
      ...this.shiftObservationIds,
    ];
    if (allRoleObservationIds.toSet().length != allRoleObservationIds.length) {
      throw ArgumentError(
        'An OCR observation cannot be reused across date, employee and shift roles.',
      );
    }
  }

  final String sourceAssignmentId;
  final String sourceFingerprint;
  final String coordinateSpace;
  /// Exact XLSX media-anchor occurrence used by every mapped observation.
  final String? sourceAssetId;
  final List<String> dateObservationIds;
  final List<String> employeeObservationIds;
  final List<String> shiftObservationIds;
  // Compatibility accessors for older schema-one callers and fixtures.
  String get dateObservationId => dateObservationIds.first;
  String get employeeObservationId => employeeObservationIds.first;
  String get shiftObservationId => shiftObservationIds.first;
  final String reviewerId;
  final DateTime reviewedAtUtc;
  /// Reviewer-drawn semantic cell rectangles in the OCR image coordinate space.
  /// Null is retained for legacy mappings; new image conversion requires all three.
  final RosterSourceBounds? dateCellBounds;
  final RosterSourceBounds? employeeCellBounds;
  final RosterSourceBounds? shiftCellBounds;
}

enum GridRosterReviewDecision { pending, include, exclude }

enum GridRosterShiftRuleKind {
  unresolved,
  configuredTemplate,
  builtInRule,
  reviewerConfirmedTime,
  ambiguousTemplate,
  unsupportedLabel,
}

enum GridRosterDiagnosticSeverity { info, warning, blocking }

/// Immutable, privacy-minimizing record of the context used to review one
/// source section. Stable ids and fingerprints are kept; raw employee names
/// and source cell values are deliberately excluded.
class GridRosterProvenanceSectionContext {
  GridRosterProvenanceSectionContext({
    required this.contextId,
    required this.sourceRevisionFingerprint,
    required this.sourceRegionIdentity,
    required DateTime dateScopeStart,
    required DateTime dateScopeEnd,
    required List<String> employeeIds,
    required List<String> shiftTemplateIds,
    required this.calendarSystem,
    required this.timeZone,
    required this.shiftRuleFingerprint,
    this.calendarId,
    this.departmentId,
    this.usesOrganizationDepartmentIds = false,
  }) : dateScopeStart = _dateOnlyUtc(dateScopeStart),
       dateScopeEnd = _dateOnlyUtc(dateScopeEnd),
       employeeIds = List.unmodifiable(employeeIds.toList()..sort()),
       shiftTemplateIds = List.unmodifiable(shiftTemplateIds.toList()..sort()) {
    _requireText(contextId, 'contextId');
    _requireText(sourceRevisionFingerprint, 'sourceRevisionFingerprint');
    _requireText(sourceRegionIdentity, 'sourceRegionIdentity');
    _requireText(calendarSystem, 'calendarSystem');
    _requireText(timeZone, 'timeZone');
    _requireText(shiftRuleFingerprint, 'shiftRuleFingerprint');
    if (!const {'gregorian', 'thaiBuddhist'}.contains(calendarSystem)) {
      throw ArgumentError('calendarSystem has an unsupported value.');
    }
    if (this.dateScopeEnd.isBefore(this.dateScopeStart)) {
      throw ArgumentError('Context date scope must be ordered.');
    }
    for (final entry in <String, List<String>>{
      'employeeIds': this.employeeIds,
      'shiftTemplateIds': this.shiftTemplateIds,
    }.entries) {
      if (entry.value.any((value) => value.trim().isEmpty) ||
          entry.value.toSet().length != entry.value.length) {
        throw ArgumentError('${entry.key} must contain unique, non-empty ids.');
      }
    }
    if (calendarId != null) _requireText(calendarId!, 'calendarId');
    if (departmentId != null) _requireText(departmentId!, 'departmentId');
    if (usesOrganizationDepartmentIds && departmentId == null) {
      throw ArgumentError(
        'Organization department ids require an explicit department id.',
      );
    }
  }

  final String contextId;
  final String sourceRevisionFingerprint;
  final String sourceRegionIdentity;
  final DateTime dateScopeStart;
  final DateTime dateScopeEnd;
  final List<String> employeeIds;
  final List<String> shiftTemplateIds;
  final String calendarSystem;
  final String timeZone;
  final String shiftRuleFingerprint;
  final String? calendarId;
  final String? departmentId;
  final bool usesOrganizationDepartmentIds;

  bool containsDate(DateTime value) {
    final date = _dateOnlyUtc(value);
    return !date.isBefore(dateScopeStart) && !date.isAfter(dateScopeEnd);
  }
}

/// Section-level evidence. Dates are ISO calendar dates, not timestamps.
class GridRosterProvenanceSection {
  GridRosterProvenanceSection({
    required this.sectionId,
    required this.title,
    required this.readinessCode,
    required List<String> reasonCodes,
    this.startDate,
    this.endDate,
    this.sourceSpreadsheetId,
    this.sourceSheetId,
    this.sourceSheetTitle,
    this.sourcePageIndex,
    this.sourcePageFingerprint,
    this.sourceRegionId,
    this.sourceRegionStartRow,
    this.sourceRegionEndRow,
    this.sourceRegionStartColumn,
    this.sourceRegionEndColumn,
    List<String> ocrObservationIds = const [],
    this.contextSnapshot,
  }) : reasonCodes = List.unmodifiable(reasonCodes),
       ocrObservationIds = List.unmodifiable(ocrObservationIds) {
    _requireText(sectionId, 'sectionId');
    _requireText(title, 'title');
    _requireText(readinessCode, 'readinessCode');
    if (sourceSheetId != null && sourceSheetId! < 0) {
      throw ArgumentError('sourceSheetId must be non-negative.');
    }
    if (sourceSheetTitle != null && sourceSheetTitle!.trim().isEmpty) {
      throw ArgumentError('sourceSheetTitle must not be empty when supplied.');
    }
    if (sourceSpreadsheetId != null && sourceSpreadsheetId!.trim().isEmpty) {
      throw ArgumentError('sourceSpreadsheetId must not be empty when supplied.');
    }
    if (sourcePageIndex != null && sourcePageIndex! < 0) {
      throw ArgumentError('sourcePageIndex must be zero-based and non-negative.');
    }
    if ((sourcePageIndex == null) != (sourcePageFingerprint == null) ||
        (sourcePageFingerprint != null && sourcePageFingerprint!.trim().isEmpty)) {
      throw ArgumentError('PDF page index and page fingerprint must be supplied together.');
    }
    if ((startDate == null) != (endDate == null)) {
      throw ArgumentError('Section dates must both be present or both be null.');
    }
    if (startDate != null && endDate!.isBefore(startDate!)) {
      throw ArgumentError('Section endDate must not precede startDate.');
    }
    final regionBounds = [
      sourceRegionStartRow,
      sourceRegionEndRow,
      sourceRegionStartColumn,
      sourceRegionEndColumn,
    ];
    if (sourceRegionId == null) {
      if (regionBounds.any((value) => value != null)) {
        throw ArgumentError('Section region bounds require a sourceRegionId.');
      }
    } else {
      _requireText(sourceRegionId!, 'sourceRegionId');
      if (regionBounds.any((value) => value == null || value < 0) ||
          sourceRegionEndRow! < sourceRegionStartRow! ||
          sourceRegionEndColumn! < sourceRegionStartColumn!) {
        throw ArgumentError('Section source-region bounds must be complete, non-negative and ordered.');
      }
    }
    if (this.ocrObservationIds.any((id) => id.trim().isEmpty) ||
        this.ocrObservationIds.toSet().length != this.ocrObservationIds.length) {
      throw ArgumentError('Section OCR observation IDs must be unique and non-empty.');
    }
  }

  final String sectionId;
  final String title;
  final String readinessCode;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? sourceSpreadsheetId;
  final int? sourceSheetId;
  final String? sourceSheetTitle;
  final int? sourcePageIndex;
  final String? sourcePageFingerprint;
  /// Accepted source-region identity and original worksheet bounds, if split.
  final String? sourceRegionId;
  final int? sourceRegionStartRow;
  final int? sourceRegionEndRow;
  final int? sourceRegionStartColumn;
  final int? sourceRegionEndColumn;
  final List<String> reasonCodes;
  /// OCR evidence explicitly attached to assignments in this source section.
  /// Unselected observations, including blank spacers, remain unassigned.
  final List<String> ocrObservationIds;
  /// Exact source/rule context used for this section's reviewer decisions.
  final GridRosterProvenanceSectionContext? contextSnapshot;
}

/// Privacy-minimizing geometry for a discovered source region candidate.
/// Raw cell values are intentionally excluded from durable provenance.
class GridRosterProvenanceRegionCandidate {
  GridRosterProvenanceRegionCandidate({
    required this.regionId,
    required this.sheetId,
    required this.sheetTitle,
    required this.startRow,
    required this.endRow,
    required this.startColumn,
    required this.endColumn,
    List<int> blankRowGaps = const [],
    List<int> blankColumnGaps = const [],
    List<String> evidence = const [],
  }) : blankRowGaps = List.unmodifiable(blankRowGaps),
       blankColumnGaps = List.unmodifiable(blankColumnGaps),
       evidence = List.unmodifiable(evidence) {
    _requireText(regionId, 'regionId');
    if (sheetId < 0 ||
        startRow < 0 ||
        endRow < startRow ||
        startColumn < 0 ||
        endColumn < startColumn) {
      throw ArgumentError('Region sheet and bounds must be non-negative and ordered.');
    }
    for (final entry in <String, List<int>>{
      'blankRowGaps': this.blankRowGaps,
      'blankColumnGaps': this.blankColumnGaps,
    }.entries) {
      if (entry.value.any((index) => index < 0) ||
          entry.value.toSet().length != entry.value.length) {
        throw ArgumentError('${entry.key} must contain unique, non-negative indices.');
      }
    }
    if (this.evidence.any((item) => item.trim().isEmpty) ||
        this.evidence.toSet().length != this.evidence.length) {
      throw ArgumentError('Region evidence must contain unique, non-empty codes.');
    }
  }

  final String regionId;
  final int sheetId;
  final String sheetTitle;
  final int startRow;
  final int endRow;
  final int startColumn;
  final int endColumn;
  final List<int> blankRowGaps;
  final List<int> blankColumnGaps;
  final List<String> evidence;
}

/// Links one source location to canonical entities without retaining raw cells.
class GridRosterAssignmentProvenance {
  GridRosterAssignmentProvenance({
    required this.sourceAssignmentId,
    required this.sectionId,
    required this.reviewDecision,
    required this.shiftRuleKind,
    this.sourceCellReference,
    this.sourcePageIndex,
    this.sourceLocationKind,
    this.sourceBounds,
    this.assignmentDate,
    this.canonicalEmployeeId,
    this.shiftTemplateId,
    this.reviewerId,
    this.reviewedAtUtc,
    this.ocrCellMapping,
  }) {
    _requireText(sourceAssignmentId, 'sourceAssignmentId');
    _requireText(sectionId, 'sectionId');
    if (sourcePageIndex != null && sourcePageIndex! < 0) {
      throw ArgumentError('sourcePageIndex must be zero-based and non-negative.');
    }
    if (sourceCellReference != null) {
      _requireText(sourceCellReference!, 'sourceCellReference');
    }
    if (sourceLocationKind != null && sourceCellReference == null) {
      throw ArgumentError('Typed source locations require a source reference.');
    }
    final geometryKind =
        sourceLocationKind == RosterSourceLocationKind.imageBoundingBox ||
        sourceLocationKind == RosterSourceLocationKind.pdfTextGeometry;
    // Older schema-one envelopes may contain bounds without the typed
    // sourceLocationKind field. Preserve that untyped evidence during
    // migration; once a kind is present, enforce its geometry contract.
    if (sourceLocationKind != null &&
        geometryKind != (sourceBounds != null)) {
      throw ArgumentError(
        'Image/PDF geometry kinds require bounds, and non-geometry kinds must not carry bounds.',
      );
    }
    if (canonicalEmployeeId != null) {
      _requireText(canonicalEmployeeId!, 'canonicalEmployeeId');
    }
    if (shiftTemplateId != null) _requireText(shiftTemplateId!, 'shiftTemplateId');
    if (reviewerId != null) _requireText(reviewerId!, 'reviewerId');
    if ((reviewerId == null) != (reviewedAtUtc == null)) {
      throw ArgumentError('Reviewer id and review timestamp must be paired.');
    }
    if (reviewDecision == GridRosterReviewDecision.pending &&
        reviewerId != null) {
      throw ArgumentError('Pending decisions cannot have reviewer evidence.');
    }
    if (reviewDecision != GridRosterReviewDecision.pending &&
        (reviewerId == null || reviewedAtUtc == null)) {
      throw ArgumentError('Final decisions require reviewer evidence.');
    }
    if (ocrCellMapping != null &&
        (reviewDecision != GridRosterReviewDecision.include ||
            ocrCellMapping!.sourceAssignmentId != sourceAssignmentId)) {
      throw ArgumentError('OCR cell mapping must belong to an included assignment.');
    }
    if (reviewDecision == GridRosterReviewDecision.include &&
        canonicalEmployeeId == null) {
      throw ArgumentError('Included assignments require a canonical employee id.');
    }
    if (reviewDecision == GridRosterReviewDecision.include &&
        shiftRuleKind != GridRosterShiftRuleKind.configuredTemplate &&
        shiftRuleKind != GridRosterShiftRuleKind.builtInRule &&
        shiftRuleKind != GridRosterShiftRuleKind.reviewerConfirmedTime) {
      throw ArgumentError('Included assignments require a resolved shift rule.');
    }
    if (shiftRuleKind == GridRosterShiftRuleKind.configuredTemplate &&
        shiftTemplateId == null) {
      throw ArgumentError('Configured template decisions require a template id.');
    }
    if (shiftRuleKind != GridRosterShiftRuleKind.configuredTemplate &&
        shiftTemplateId != null) {
      throw ArgumentError('Only configured template evidence may carry a template id.');
    }
  }

  final String sourceAssignmentId;
  final String sectionId;
  final String? sourceCellReference;
  /// Zero-based PDF page index for this assignment, if applicable.
  final int? sourcePageIndex;
  /// Describes whether the locator is an original cell, OCR sequence, or geometry.
  final RosterSourceLocationKind? sourceLocationKind;
  /// Original normalized geometry when the source provider supplied it.
  final RosterSourceBounds? sourceBounds;
  final DateTime? assignmentDate;
  final String? canonicalEmployeeId;
  final String? shiftTemplateId;
  final GridRosterReviewDecision reviewDecision;
  final GridRosterShiftRuleKind shiftRuleKind;
  final String? reviewerId;
  final DateTime? reviewedAtUtc;
  final GridRosterOcrCellMapping? ocrCellMapping;
}

/// A diagnostic code and severity; deliberately excludes raw workbook values.
class GridRosterProvenanceDiagnostic {
  GridRosterProvenanceDiagnostic({
    required this.code,
    required this.severity,
    this.sectionId,
    this.sourceCellReference,
  }) {
    _requireText(code, 'code');
    if (sectionId != null) _requireText(sectionId!, 'sectionId');
    if (sourceCellReference != null) {
      _requireText(sourceCellReference!, 'sourceCellReference');
    }
  }

  final String code;
  final GridRosterDiagnosticSeverity severity;
  final String? sectionId;
  final String? sourceCellReference;
}

/// Separate, versioned import evidence; never embedded in Schedule schema v1.
class GridRosterImportProvenance {
  GridRosterImportProvenance({
    required this.importRunId,
    required this.sourceFingerprint,
    required this.parserVersion,
    required DateTime createdAtUtc,
    required this.targetScheduleId,
    required this.targetScheduleRevision,
    required this.lifecycle,
    required List<GridRosterProvenanceSection> sections,
    required List<GridRosterAssignmentProvenance> assignments,
    required List<GridRosterProvenanceDiagnostic> diagnostics,
    this.acceptedScheduleFingerprint,
    this.sourceRevisionId,
    this.contextIsolationEnabled = false,
    this.imageProvenance,
    this.ocrLayoutReview,
    List<GridRosterSectionOcrLayoutReview> sectionOcrLayoutReviews = const [],
    List<GridRosterProvenanceRegionCandidate> regionCandidates = const [],
    List<RosterSourceObservation> sourceObservations = const [],
    List<XlsxEmbeddedMediaEvidence> embeddedMediaEvidence = const [],
  }) : createdAtUtc = _asUtc(createdAtUtc),
       sectionOcrLayoutReviews = List.unmodifiable(sectionOcrLayoutReviews),
       regionCandidates = List.unmodifiable(regionCandidates),
       sections = List.unmodifiable(sections),
       assignments = List.unmodifiable(assignments),
       diagnostics = List.unmodifiable(diagnostics),
       embeddedMediaEvidence = List.unmodifiable(embeddedMediaEvidence),
       sourceObservations = List.unmodifiable([
         for (final observation in sourceObservations)
           RosterSourceObservation(
             id: observation.id,
             text: '[redacted]',
             bounds: observation.bounds,
             confidence: observation.confidence,
             pageIndex: observation.pageIndex,
             sourceAssetId: observation.sourceAssetId,
             coordinateSpace: observation.coordinateSpace,
             textRedacted: true,
           ),
       ]) {
    _requireText(importRunId, 'importRunId');
    _requireText(sourceFingerprint, 'sourceFingerprint');
    _requireText(parserVersion, 'parserVersion');
    _requireText(targetScheduleId, 'targetScheduleId');
    _requireText(targetScheduleRevision, 'targetScheduleRevision');
    if (acceptedScheduleFingerprint != null) {
      _requireText(acceptedScheduleFingerprint!, 'acceptedScheduleFingerprint');
    }
    if (sourceRevisionId != null) {
      _requireText(sourceRevisionId!, 'sourceRevisionId');
    }
    final sectionById = {
      for (final section in this.sections) section.sectionId: section,
    };
    for (final section in this.sections) {
      final context = section.contextSnapshot;
      if (context != null &&
          context.sourceRevisionFingerprint != sourceFingerprint) {
        throw ArgumentError(
          'Section context snapshot must match the import source fingerprint.',
        );
      }
      if (context != null) {
        final expectedRegionIdentity = jsonEncode([
          section.sourceSpreadsheetId,
          section.sourceSheetId,
          section.sourceSheetTitle,
          section.sourcePageIndex,
          section.sourcePageFingerprint,
          section.sourceRegionId,
          section.sourceRegionStartRow,
          section.sourceRegionEndRow,
          section.sourceRegionStartColumn,
          section.sourceRegionEndColumn,
        ]);
        if (context.sourceRegionIdentity != expectedRegionIdentity) {
          throw ArgumentError(
            'Section context snapshot must match the exact source sheet, page and region.',
          );
        }
      }
      if (context != null &&
          section.startDate != null &&
          section.endDate != null &&
          (context.dateScopeStart.isBefore(_dateOnlyUtc(section.startDate!)) ||
              context.dateScopeEnd.isAfter(_dateOnlyUtc(section.endDate!)))) {
        throw ArgumentError(
          'Section context date scope must remain inside its explicit section date range.',
        );
      }
    }
    if (ocrLayoutReview != null) {
      if (ocrLayoutReview!.sourceFingerprint != sourceFingerprint) {
        throw ArgumentError('OCR layout review must match the source fingerprint.');
      }
      final sourceIds = this.sourceObservations.map((item) => item.id).toSet();
      if (ocrLayoutReview!.sourceObservationIds.any((id) => !sourceIds.contains(id))) {
        throw ArgumentError('OCR layout review references unknown source observations.');
      }
      if (ocrLayoutReview!.sourceObservationIds.length != sourceIds.length) {
        throw ArgumentError('OCR layout review must cover every retained source observation.');
      }
      final globalReviewPages = ocrLayoutReview!.sourceObservationIds
          .map((id) => this.sourceObservations.singleWhere((item) => item.id == id).pageIndex)
          .toSet();
      if (globalReviewPages.length > 1) {
        throw ArgumentError('A global OCR layout review cannot span multiple PDF pages.');
      }
      if (this.sourceObservations.any(
        (item) => item.coordinateSpace != ocrLayoutReview!.coordinateSpace,
      )) {
        throw ArgumentError('OCR layout review coordinate space does not match its evidence.');
      }
      final globalAssetIds = ocrLayoutReview!.sourceObservationIds
          .map((id) => this.sourceObservations.singleWhere((item) => item.id == id).sourceAssetId)
          .toSet();
      if (globalAssetIds.length != 1 ||
          globalAssetIds.single != ocrLayoutReview!.sourceAssetId) {
        throw ArgumentError('OCR layout review must remain within one exact source asset.');
      }
    }
    final observationIds = this.sourceObservations.map((item) => item.id).toSet();
    if (observationIds.length != this.sourceObservations.length) {
      throw ArgumentError('Source observation ids must be unique.');
    }
    final mediaKeys = <String>{};
    final mediaObservationOwners = <String, String>{};
    final mediaSourceWorksheets = <String, String>{};
    for (final media in this.embeddedMediaEvidence) {
      if (!media.isCurrentFor(sourceFingerprint)) {
        throw ArgumentError('Embedded media evidence must match the workbook fingerprint.');
      }
      final mediaKey = '${media.mediaPartName}|${media.sha256}';
      if (!mediaKeys.add(mediaKey)) {
        throw ArgumentError('Embedded media evidence must not duplicate a media hash/part pair.');
      }
      for (final source in media.sources) {
        final sourceId = media.sourceIdentityFor(source);
        final previousWorksheet = mediaSourceWorksheets[sourceId];
        if (previousWorksheet != null && previousWorksheet != source.worksheetName) {
          throw ArgumentError('An embedded media source identity cannot map to multiple worksheets.');
        }
        mediaSourceWorksheets[sourceId] = source.worksheetName;
      }
      final validSourceIds = media.sources
          .map(media.sourceIdentityFor)
          .toSet();
      for (final observationId in media.ocrObservationIds) {
        if (!observationIds.contains(observationId)) {
          throw ArgumentError('Embedded media evidence references an unknown OCR observation.');
        }
        final owner = mediaObservationOwners[observationId];
        if (owner != null && owner != mediaKey) {
          throw ArgumentError('An OCR observation cannot be attributed to multiple embedded media assets.');
        }
        mediaObservationOwners[observationId] = mediaKey;
        final observation = this.sourceObservations.singleWhere(
          (item) => item.id == observationId,
        );
        if (observation.coordinateSpace != media.coordinateSpace) {
          throw ArgumentError('Embedded media OCR observations must use the media coordinate space.');
        }
        if (observation.sourceAssetId == null ||
            !validSourceIds.contains(observation.sourceAssetId)) {
          throw ArgumentError('Embedded media OCR observation must identify one exact worksheet/drawing anchor.');
        }
      }
    }
    final observationById = {
      for (final item in this.sourceObservations) item.id: item,
    };
    final regionIds = this.regionCandidates
        .map((region) => region.regionId)
        .toSet();
    if (regionIds.length != this.regionCandidates.length) {
      throw ArgumentError('Region candidate ids must be unique.');
    }
    final regionById = {
      for (final region in this.regionCandidates) region.regionId: region,
    };
    for (final section in this.sections) {
      final acceptedRegionId = section.sourceRegionId;
      if (acceptedRegionId == null) continue;
      final candidate = regionById[acceptedRegionId];
      if (candidate == null ||
          section.sourceRegionStartRow != candidate.startRow ||
          section.sourceRegionEndRow != candidate.endRow ||
          section.sourceRegionStartColumn != candidate.startColumn ||
          section.sourceRegionEndColumn != candidate.endColumn) {
        throw ArgumentError(
          'Accepted section region identity and bounds must match a discovered source candidate.',
        );
      }
    }
    final sectionIds = this.sections.map((section) => section.sectionId).toSet();
    if (sectionIds.length != this.sections.length) {
      throw ArgumentError('Section ids must be unique.');
    }
    if (ocrLayoutReview != null && this.sectionOcrLayoutReviews.isNotEmpty) {
      throw ArgumentError('Global and section-scoped OCR layout reviews cannot be mixed.');
    }
    final layoutReviewBySection = <String, GridRosterOcrLayoutReview>{};
    final layoutObservationOwners = <String, String>{};
    for (final scoped in this.sectionOcrLayoutReviews) {
      final review = scoped.layoutReview;
      if (!sectionIds.contains(scoped.sectionId) ||
          layoutReviewBySection.containsKey(scoped.sectionId)) {
        throw ArgumentError('Section OCR layout reviews must reference unique known sections.');
      }
      if (review.sourceFingerprint != sourceFingerprint) {
        throw ArgumentError('Section OCR layout review must match the source fingerprint.');
      }
      final ids = review.sourceObservationIds;
      if (ids.any((id) => !observationIds.contains(id))) {
        throw ArgumentError('Section OCR layout review references unknown observations.');
      }
      final section = this.sections.singleWhere((item) => item.sectionId == scoped.sectionId);
      final scopedPages = ids.map((id) => observationById[id]!.pageIndex).toSet();
      final scopedAssetIds = ids.map((id) => observationById[id]!.sourceAssetId).toSet();
      if (scopedAssetIds.length != 1 ||
          scopedAssetIds.single != review.sourceAssetId) {
        throw ArgumentError('Section OCR layout review must remain within one exact source asset.');
      }
      if (review.sourceAssetId != null &&
          mediaSourceWorksheets[review.sourceAssetId] != section.sourceSheetTitle) {
        throw ArgumentError('Embedded media OCR layout must match its source worksheet.');
      }
      if (scopedPages.length > 1 ||
          (section.sourcePageIndex != null &&
              (scopedPages.length != 1 || scopedPages.single != section.sourcePageIndex))) {
        throw ArgumentError('Section OCR layout review must remain within its source PDF page.');
      }
      for (final id in ids) {
        if (observationById[id]!.coordinateSpace != review.coordinateSpace) {
          throw ArgumentError('Section OCR layout review coordinate space does not match its evidence.');
        }
        final previousOwner = layoutObservationOwners[id];
        if (previousOwner != null && previousOwner != scoped.sectionId) {
          throw ArgumentError('An OCR observation cannot belong to multiple section layout reviews.');
        }
        layoutObservationOwners[id] = scoped.sectionId;
      }
      layoutReviewBySection[scoped.sectionId] = review;
    }
    final hasSectionScopedOcrEvidence =
        this.sections.any((section) => section.ocrObservationIds.isNotEmpty);
    final sectionObservationOwners = <String, String>{};
    for (final section in this.sections) {
      final sectionObservationPages = section.ocrObservationIds
          .where(observationIds.contains)
          .map((id) => observationById[id]!.pageIndex)
          .toSet();
      if (sectionObservationPages.length > 1 ||
          (section.sourcePageIndex != null &&
              (sectionObservationPages.isNotEmpty &&
                  sectionObservationPages.single != section.sourcePageIndex))) {
        throw ArgumentError('Section OCR observations must remain within their source PDF page.');
      }
      for (final observationId in section.ocrObservationIds) {
        if (!observationIds.contains(observationId)) {
          throw ArgumentError('Section OCR evidence references an unknown source observation.');
        }
        final previousOwner = sectionObservationOwners[observationId];
        if (previousOwner != null && previousOwner != section.sectionId) {
          throw ArgumentError('An OCR observation cannot be assigned to multiple sections.');
        }
        sectionObservationOwners[observationId] = section.sectionId;
      }
    }
    final assignmentIds =
        this.assignments.map((assignment) => assignment.sourceAssignmentId).toSet();
    if (assignmentIds.length != this.assignments.length) {
      throw ArgumentError('Source assignment ids must be unique.');
    }
    if (this.assignments.any((item) => !sectionIds.contains(item.sectionId))) {
      throw ArgumentError('Every assignment must reference a known section.');
    }
    for (final assignment in this.assignments) {
      final section = sectionById[assignment.sectionId]!;
      final context = section.contextSnapshot;
      if (contextIsolationEnabled &&
          assignment.reviewDecision == GridRosterReviewDecision.include &&
          assignment.assignmentDate == null) {
        throw ArgumentError(
          'Included assignments under context isolation require an explicit assignment date.',
        );
      }
      if (contextIsolationEnabled &&
          assignment.reviewDecision == GridRosterReviewDecision.include &&
          context == null) {
        throw ArgumentError(
          'Included assignments under context isolation require a persisted section context snapshot.',
        );
      }
      if (context != null) {
        if (assignment.assignmentDate != null &&
            !context.containsDate(assignment.assignmentDate!)) {
          throw ArgumentError(
            'Assignment date must remain inside its persisted section context scope.',
          );
        }
        if (assignment.canonicalEmployeeId != null &&
            !context.employeeIds.contains(assignment.canonicalEmployeeId)) {
          throw ArgumentError(
            'Canonical employee must belong to its persisted section context.',
          );
        }
        if (assignment.shiftTemplateId != null &&
            !context.shiftTemplateIds.contains(assignment.shiftTemplateId)) {
          throw ArgumentError(
            'Shift template must belong to its persisted section context.',
          );
        }
      }
      if (assignment.sourcePageIndex != section.sourcePageIndex) {
        throw ArgumentError('Assignment PDF page index must match its source section.');
      }
      final mapping = assignment.ocrCellMapping;
      if (mapping == null) continue;
      final mappedObservationIds = [
        ...mapping.dateObservationIds,
        ...mapping.employeeObservationIds,
        ...mapping.shiftObservationIds,
      ];
      final mappedPages = mappedObservationIds
          .map((id) => observationById[id]?.pageIndex)
          .toSet();
      if (mappedPages.length > 1 ||
          (mappedPages.isNotEmpty && mappedPages.single != assignment.sourcePageIndex)) {
        throw ArgumentError('OCR assignment mapping must remain within its source PDF page.');
      }
      if (mapping.sourceFingerprint != sourceFingerprint) {
        throw ArgumentError('OCR cell mapping must match the import source fingerprint.');
      }
      final ids = [
        ...mapping.dateObservationIds,
        ...mapping.employeeObservationIds,
        ...mapping.shiftObservationIds,
      ];
      if (ids.any((id) => !observationById.containsKey(id))) {
        throw ArgumentError('OCR cell mapping references unknown source observations.');
      }
      if (ids.any((id) => observationById[id]!.coordinateSpace != mapping.coordinateSpace)) {
        throw ArgumentError('OCR cell mapping coordinate space does not match its observations.');
      }
      final mappedAssetIds = ids.map((id) => observationById[id]!.sourceAssetId).toSet();
      if (mappedAssetIds.length != 1 ||
          mappedAssetIds.single != mapping.sourceAssetId) {
        throw ArgumentError('OCR cell mapping must remain within one exact source asset.');
      }
      bool containsAll(
        RosterSourceBounds? cell,
        List<String> observationIds,
      ) => cell != null && observationIds.every((id) {
        final bounds = observationById[id]!.bounds;
        return bounds.left >= cell.left &&
            bounds.top >= cell.top &&
            bounds.right <= cell.right &&
            bounds.bottom <= cell.bottom;
      });
      if ((mapping.dateCellBounds != null &&
              !containsAll(mapping.dateCellBounds, mapping.dateObservationIds)) ||
          (mapping.employeeCellBounds != null &&
              !containsAll(mapping.employeeCellBounds, mapping.employeeObservationIds)) ||
          (mapping.shiftCellBounds != null &&
              !containsAll(mapping.shiftCellBounds, mapping.shiftObservationIds))) {
        throw ArgumentError('Reviewer-confirmed semantic cell bounds must contain their selected OCR observations.');
      }
      final hasSemanticCellBounds =
          mapping.dateCellBounds != null ||
          mapping.employeeCellBounds != null ||
          mapping.shiftCellBounds != null;
      if ((assignment.sourcePageIndex != null || mapping.sourceAssetId != null) &&
          (mapping.dateCellBounds == null ||
              mapping.employeeCellBounds == null ||
              mapping.shiftCellBounds == null)) {
        throw ArgumentError(
          'PDF OCR assignments require reviewer-confirmed date, employee and shift cell bounds.',
        );
      }
      final shiftCellBounds = mapping.shiftCellBounds;
      if (shiftCellBounds != null && mapping.sourceAssetId == null) {
        final originalImageBounds =
            imageProvenance?.hasOriginalImageTransform == true
                ? imageProvenance!.mapCroppedBoundsToOriginalImage(
                    shiftCellBounds,
                  )
                : null;
        final assignmentBounds = assignment.sourceBounds;
        if (originalImageBounds != null) {
          if (assignment.sourceLocationKind !=
                  RosterSourceLocationKind.imageBoundingBox ||
              assignmentBounds == null ||
              assignmentBounds.left != originalImageBounds.left ||
              assignmentBounds.top != originalImageBounds.top ||
              assignmentBounds.right != originalImageBounds.right ||
              assignmentBounds.bottom != originalImageBounds.bottom) {
            throw ArgumentError(
              'Assignment source geometry must match the reviewer-confirmed shift cell in original-image coordinates.',
            );
          }
        } else if (assignment.sourceLocationKind ==
            RosterSourceLocationKind.pdfTextGeometry) {
          if (assignment.sourcePageIndex == null ||
              assignmentBounds == null ||
              assignmentBounds.left != shiftCellBounds.left ||
              assignmentBounds.top != shiftCellBounds.top ||
              assignmentBounds.right != shiftCellBounds.right ||
              assignmentBounds.bottom != shiftCellBounds.bottom) {
            throw ArgumentError(
              'PDF assignment geometry must match the reviewer-confirmed shift cell in its source page coordinates.',
            );
          }
        } else if (assignment.sourceLocationKind ==
                RosterSourceLocationKind.imageBoundingBox ||
            assignmentBounds != null) {
          throw ArgumentError(
            'Unknown crop transforms cannot be represented as original-image assignment geometry.',
          );
        }
      }
      if (mapping.sourceAssetId == null &&
          imageProvenance == null &&
          hasSemanticCellBounds &&
          assignment.sourceLocationKind !=
              RosterSourceLocationKind.pdfTextGeometry) {
        throw ArgumentError(
          'OCR semantic cell bounds require image or PDF page geometry provenance.',
        );
      }
      final confirmedLayout = layoutReviewBySection[assignment.sectionId] ?? ocrLayoutReview;
      if (confirmedLayout == null ||
          ids.any((id) => !confirmedLayout.sourceObservationIds.contains(id))) {
        throw ArgumentError('OCR cell mapping references observations outside the confirmed layout review.');
      }
      if (hasSectionScopedOcrEvidence &&
          ids.any((id) => sectionObservationOwners[id] != assignment.sectionId)) {
        throw ArgumentError('OCR cell mapping references evidence outside its source section.');
      }
      if (mapping.reviewerId != assignment.reviewerId ||
          mapping.reviewedAtUtc != assignment.reviewedAtUtc?.toUtc()) {
        throw ArgumentError('OCR cell mapping reviewer evidence must match the assignment decision.');
      }
      if (confirmedLayout.sourceFingerprint != sourceFingerprint ||
          confirmedLayout.coordinateSpace != mapping.coordinateSpace ||
          confirmedLayout.sourceAssetId != mapping.sourceAssetId) {
        throw ArgumentError('OCR cell mapping requires a matching confirmed OCR layout.');
      }
    }
    if (this.diagnostics.any(
      (item) => item.sectionId != null && !sectionIds.contains(item.sectionId),
    )) {
      throw ArgumentError('Diagnostics must reference a known section.');
    }
    if (lifecycle == GridRosterImportLifecycle.committed &&
        acceptedScheduleFingerprint == null) {
      throw ArgumentError('Committed provenance requires an accepted schedule fingerprint.');
    }
    if (lifecycle == GridRosterImportLifecycle.committed &&
        this.assignments.any(
          (item) => item.reviewDecision == GridRosterReviewDecision.pending,
        )) {
      throw ArgumentError('Committed provenance cannot contain pending assignments.');
    }
    if (lifecycle != GridRosterImportLifecycle.committed &&
        acceptedScheduleFingerprint != null) {
      throw ArgumentError('Only committed provenance may carry an accepted fingerprint.');
    }
  }

  static const format = 'shift-tools.grid-roster-import-provenance';
  static const schemaVersion = 1;

  final String importRunId;
  final String sourceFingerprint;
  final String parserVersion;
  final DateTime createdAtUtc;
  final String targetScheduleId;
  final String targetScheduleRevision;
  final GridRosterImportLifecycle lifecycle;
  /// True when employee and shift resolution was fail-closed per source section.
  final bool contextIsolationEnabled;
  final String? acceptedScheduleFingerprint;
  final String? sourceRevisionId;
  final RosterImageProvenance? imageProvenance;
  final GridRosterOcrLayoutReview? ocrLayoutReview;
  final List<GridRosterSectionOcrLayoutReview> sectionOcrLayoutReviews;
  /// Candidate boundaries retained without raw source-cell values.
  final List<GridRosterProvenanceRegionCandidate> regionCandidates;
  final List<GridRosterProvenanceSection> sections;
  final List<GridRosterAssignmentProvenance> assignments;
  final List<GridRosterProvenanceDiagnostic> diagnostics;
  /// Byte-free embedded-image lineage persisted with the import journal.
  final List<XlsxEmbeddedMediaEvidence> embeddedMediaEvidence;
  /// Original provider word/line observations, separate from assignment cells.
  final List<RosterSourceObservation> sourceObservations;
}

void _requireText(String value, String name) {
  if (value.trim().isEmpty) {
    throw ArgumentError.value(value, name, 'Must not be empty.');
  }
}

DateTime _asUtc(DateTime value) => value.toUtc();

DateTime _dateOnlyUtc(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

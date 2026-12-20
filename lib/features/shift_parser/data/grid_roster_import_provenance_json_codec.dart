import 'dart:convert';

import '../domain/grid_roster_import_provenance.dart';
import '../domain/roster_source_location.dart';
import '../../excel_import/domain/xlsx_embedded_media_asset.dart';

/// Controlled failure while decoding or encoding import provenance.
class GridRosterProvenanceCodecException extends FormatException {
  const GridRosterProvenanceCodecException(super.message);
}

/// Unsupported provenance envelope schema version.
final class UnsupportedGridRosterProvenanceVersionException
    extends GridRosterProvenanceCodecException {
  const UnsupportedGridRosterProvenanceVersionException(super.message);
}

/// Strict JSON codec for the additive Grid import provenance envelope.
class GridRosterImportProvenanceJsonCodec {
  const GridRosterImportProvenanceJsonCodec();

  String encode(GridRosterImportProvenance value) => jsonEncode({
    'format': GridRosterImportProvenance.format,
    'version': GridRosterImportProvenance.schemaVersion,
    'provenance': {
      'importRunId': value.importRunId,
      'sourceFingerprint': value.sourceFingerprint,
      'parserVersion': value.parserVersion,
      'createdAtUtc': value.createdAtUtc.toIso8601String(),
      'targetScheduleId': value.targetScheduleId,
      'targetScheduleRevision': value.targetScheduleRevision,
      'lifecycle': value.lifecycle.name,
      'contextIsolationEnabled': value.contextIsolationEnabled,
      'acceptedScheduleFingerprint': value.acceptedScheduleFingerprint,
      'sourceRevisionId': value.sourceRevisionId,
      'imageProvenance': value.imageProvenance?.toMap(),
      'ocrLayoutReview': value.ocrLayoutReview == null
          ? null
          : {
              'sourceFingerprint': value.ocrLayoutReview!.sourceFingerprint,
              'coordinateSpace': value.ocrLayoutReview!.coordinateSpace,
              'sourceAssetId': value.ocrLayoutReview!.sourceAssetId,
              'orientation': value.ocrLayoutReview!.orientation.name,
              'dateHeaderIndex': value.ocrLayoutReview!.dateHeaderIndex,
              'employeeHeaderIndex': value.ocrLayoutReview!.employeeHeaderIndex,
              'dateHeaderIndices': value.ocrLayoutReview!.dateHeaderIndices,
              'employeeHeaderIndices': value.ocrLayoutReview!.employeeHeaderIndices,
              'reviewerId': value.ocrLayoutReview!.reviewerId,
              'reviewedAtUtc': value.ocrLayoutReview!.reviewedAtUtc.toIso8601String(),
              'sourceObservationIds': value.ocrLayoutReview!.sourceObservationIds,
            },
      'sectionOcrLayoutReviews': [
        for (final scoped in value.sectionOcrLayoutReviews)
          {
            'sectionId': scoped.sectionId,
            'layoutReview': {
              'sourceFingerprint': scoped.layoutReview.sourceFingerprint,
              'coordinateSpace': scoped.layoutReview.coordinateSpace,
              'sourceAssetId': scoped.layoutReview.sourceAssetId,
              'orientation': scoped.layoutReview.orientation.name,
              'dateHeaderIndex': scoped.layoutReview.dateHeaderIndex,
              'employeeHeaderIndex': scoped.layoutReview.employeeHeaderIndex,
              'dateHeaderIndices': scoped.layoutReview.dateHeaderIndices,
              'employeeHeaderIndices': scoped.layoutReview.employeeHeaderIndices,
              'reviewerId': scoped.layoutReview.reviewerId,
              'reviewedAtUtc': scoped.layoutReview.reviewedAtUtc.toIso8601String(),
              'sourceObservationIds': scoped.layoutReview.sourceObservationIds,
            },
          },
      ],
      'embeddedMediaEvidence': [
        for (final media in value.embeddedMediaEvidence)
          {
            'workbookFingerprint': media.workbookFingerprint,
            'mediaPartName': media.mediaPartName,
            'sha256': media.sha256,
            'mimeType': media.mimeType,
            'width': media.width,
            'height': media.height,
            'coordinateSpace': media.coordinateSpace,
            'ocrObservationIds': media.ocrObservationIds,
            'sources': [
              for (final source in media.sources)
                {
                  'worksheetName': source.worksheetName,
                  'drawingPartName': source.drawingPartName,
                  'anchorType': source.anchorType,
                  'relationshipId': source.relationshipId,
                  'fromRowIndex': source.fromRowIndex,
                  'fromColumnIndex': source.fromColumnIndex,
                  'toRowIndex': source.toRowIndex,
                  'toColumnIndex': source.toColumnIndex,
                },
            ],
          },
      ],
      'sourceObservations': [
        for (final observation in value.sourceObservations)
          {
            'id': observation.id,
            'textRedacted': true,
            'bounds': {
              'left': observation.bounds.left,
              'top': observation.bounds.top,
              'right': observation.bounds.right,
              'bottom': observation.bounds.bottom,
            },
            'confidence': observation.confidence,
            'pageIndex': observation.pageIndex,
            'sourceAssetId': observation.sourceAssetId,
            'coordinateSpace': observation.coordinateSpace,
          },
      ],
      'regionCandidates': [
        for (final region in value.regionCandidates)
          {
            'regionId': region.regionId,
            'sheetId': region.sheetId,
            'sheetTitle': region.sheetTitle,
            'startRow': region.startRow,
            'endRow': region.endRow,
            'startColumn': region.startColumn,
            'endColumn': region.endColumn,
            'blankRowGaps': region.blankRowGaps,
            'blankColumnGaps': region.blankColumnGaps,
            'evidence': region.evidence,
          },
      ],
      'sections': [
        for (final section in value.sections)
          {
            'sectionId': section.sectionId,
            'title': section.title,
            'readinessCode': section.readinessCode,
            'startDate': _dateOnly(section.startDate),
            'endDate': _dateOnly(section.endDate),
            'sourceSpreadsheetId': section.sourceSpreadsheetId,
            'sourceSheetId': section.sourceSheetId,
            'sourceSheetTitle': section.sourceSheetTitle,
            'sourcePageIndex': section.sourcePageIndex,
            'sourcePageFingerprint': section.sourcePageFingerprint,
            'sourceRegionId': section.sourceRegionId,
            'sourceRegionStartRow': section.sourceRegionStartRow,
            'sourceRegionEndRow': section.sourceRegionEndRow,
            'sourceRegionStartColumn': section.sourceRegionStartColumn,
            'sourceRegionEndColumn': section.sourceRegionEndColumn,
            'reasonCodes': section.reasonCodes,
            'ocrObservationIds': section.ocrObservationIds,
            'contextSnapshot': section.contextSnapshot == null
                ? null
                : {
                    'contextId': section.contextSnapshot!.contextId,
                    'sourceRevisionFingerprint':
                        section.contextSnapshot!.sourceRevisionFingerprint,
                    'sourceRegionIdentity':
                        section.contextSnapshot!.sourceRegionIdentity,
                    'dateScopeStart': _dateOnly(
                      section.contextSnapshot!.dateScopeStart,
                    ),
                    'dateScopeEnd': _dateOnly(
                      section.contextSnapshot!.dateScopeEnd,
                    ),
                    'employeeIds': section.contextSnapshot!.employeeIds,
                    'shiftTemplateIds': section.contextSnapshot!.shiftTemplateIds,
                    'calendarSystem': section.contextSnapshot!.calendarSystem,
                    'timeZone': section.contextSnapshot!.timeZone,
                    'shiftRuleFingerprint':
                        section.contextSnapshot!.shiftRuleFingerprint,
                    'calendarId': section.contextSnapshot!.calendarId,
                    'departmentId': section.contextSnapshot!.departmentId,
                    'usesOrganizationDepartmentIds':
                        section.contextSnapshot!.usesOrganizationDepartmentIds,
                  },
          },
      ],
      'assignments': [
        for (final assignment in value.assignments)
          {
            'sourceAssignmentId': assignment.sourceAssignmentId,
            'sectionId': assignment.sectionId,
            'sourceCellReference': assignment.sourceCellReference,
            'sourcePageIndex': assignment.sourcePageIndex,
            'sourceLocationKind': assignment.sourceLocationKind?.name,
            'sourceBounds': assignment.sourceBounds == null
                ? null
                : {
                    'left': assignment.sourceBounds!.left,
                    'top': assignment.sourceBounds!.top,
                    'right': assignment.sourceBounds!.right,
                    'bottom': assignment.sourceBounds!.bottom,
                  },
            'assignmentDate': _dateOnly(assignment.assignmentDate),
            'canonicalEmployeeId': assignment.canonicalEmployeeId,
            'shiftTemplateId': assignment.shiftTemplateId,
            'reviewDecision': assignment.reviewDecision.name,
            'shiftRuleKind': assignment.shiftRuleKind.name,
            'reviewerId': assignment.reviewerId,
            'reviewedAtUtc': assignment.reviewedAtUtc?.toUtc().toIso8601String(),
            'ocrCellMapping': assignment.ocrCellMapping == null ? null : {
              'sourceAssignmentId': assignment.ocrCellMapping!.sourceAssignmentId,
              'sourceFingerprint': assignment.ocrCellMapping!.sourceFingerprint,
              'coordinateSpace': assignment.ocrCellMapping!.coordinateSpace,
              'sourceAssetId': assignment.ocrCellMapping!.sourceAssetId,
              'dateObservationIds': assignment.ocrCellMapping!.dateObservationIds,
              'employeeObservationIds': assignment.ocrCellMapping!.employeeObservationIds,
              'shiftObservationIds': assignment.ocrCellMapping!.shiftObservationIds,
              'reviewerId': assignment.ocrCellMapping!.reviewerId,
              'reviewedAtUtc': assignment.ocrCellMapping!.reviewedAtUtc.toIso8601String(),
              'dateCellBounds': _sourceBoundsMap(
                assignment.ocrCellMapping!.dateCellBounds,
              ),
              'employeeCellBounds': _sourceBoundsMap(
                assignment.ocrCellMapping!.employeeCellBounds,
              ),
              'shiftCellBounds': _sourceBoundsMap(
                assignment.ocrCellMapping!.shiftCellBounds,
              ),
            },
          },
      ],
      'diagnostics': [
        for (final diagnostic in value.diagnostics)
          {
            'code': diagnostic.code,
            'severity': diagnostic.severity.name,
            'sectionId': diagnostic.sectionId,
            'sourceCellReference': diagnostic.sourceCellReference,
          },
      ],
    },
  });

  GridRosterImportProvenance decode(String source) {
    final root = _object(jsonDecode(source), r'$');
    if (_string(root, 'format', r'$.format') !=
        GridRosterImportProvenance.format) {
      throw const GridRosterProvenanceCodecException(
        'Unsupported Grid provenance format.',
      );
    }
    final version = _integer(root, 'version', r'$.version');
    if (version != GridRosterImportProvenance.schemaVersion) {
      throw UnsupportedGridRosterProvenanceVersionException(
        'Unsupported Grid provenance schema version $version.',
      );
    }
    final json = _object(root['provenance'], r'$.provenance');
    final decodedSourceObservations = json['sourceObservations'] == null
        ? const <RosterSourceObservation>[]
        : _array(json, 'sourceObservations', r'$.provenance.sourceObservations')
              .map((entry) => _sourceObservation(entry, r'$.provenance.sourceObservations[]'))
              .toList(growable: false);
    final embeddedMediaEvidence = json['embeddedMediaEvidence'] == null
        ? const <XlsxEmbeddedMediaEvidence>[]
        : _array(
            json,
            'embeddedMediaEvidence',
            r'$.provenance.embeddedMediaEvidence',
          ).map((entry) {
            const path = r'$.provenance.embeddedMediaEvidence[]';
            final item = _object(entry, path);
            final sources = _array(item, 'sources', '$path.sources')
                .map((sourceEntry) {
                  final source = _object(sourceEntry, '$path.sources[]');
                  return XlsxEmbeddedMediaSource(
                    worksheetName: _string(
                      source,
                      'worksheetName',
                      '$path.sources[].worksheetName',
                    ),
                    drawingPartName: _string(
                      source,
                      'drawingPartName',
                      '$path.sources[].drawingPartName',
                    ),
                    anchorType: _string(
                      source,
                      'anchorType',
                      '$path.sources[].anchorType',
                    ),
                    relationshipId: _string(
                      source,
                      'relationshipId',
                      '$path.sources[].relationshipId',
                    ),
                    fromRowIndex: _optionalInteger(
                      source,
                      'fromRowIndex',
                      '$path.sources[].fromRowIndex',
                    ),
                    fromColumnIndex: _optionalInteger(
                      source,
                      'fromColumnIndex',
                      '$path.sources[].fromColumnIndex',
                    ),
                    toRowIndex: _optionalInteger(
                      source,
                      'toRowIndex',
                      '$path.sources[].toRowIndex',
                    ),
                    toColumnIndex: _optionalInteger(
                      source,
                      'toColumnIndex',
                      '$path.sources[].toColumnIndex',
                    ),
                  );
                })
                .toList(growable: false);
            return XlsxEmbeddedMediaEvidence(
              workbookFingerprint: _string(
                item,
                'workbookFingerprint',
                '$path.workbookFingerprint',
              ),
              mediaPartName: _string(
                item,
                'mediaPartName',
                '$path.mediaPartName',
              ),
              sha256: _string(item, 'sha256', '$path.sha256'),
              mimeType: _string(item, 'mimeType', '$path.mimeType'),
              width: _integer(item, 'width', '$path.width'),
              height: _integer(item, 'height', '$path.height'),
              sources: sources,
              ocrObservationIds:
                  _optionalStringList(item, 'ocrObservationIds', path) ??
                  const [],
              coordinateSpace: _optionalString(item, 'coordinateSpace', path),
            );
          }).toList(growable: false);
    final sourceObservations = _migrateLegacyEmbeddedMediaSourceIdentities(
      decodedSourceObservations,
      embeddedMediaEvidence,
    );
    final sourceObservationById = {
      for (final observation in sourceObservations) observation.id: observation,
    };

    final sections = _array(json, 'sections', r'$.provenance.sections')
        .asMap()
        .entries
        .map((entry) {
          final path = r'$.provenance.sections[]';
          final item = _object(entry.value, path);
          final start = _optionalDate(item, 'startDate', path);
          final end = _optionalDate(item, 'endDate', path);
          return GridRosterProvenanceSection(
            sectionId: _string(item, 'sectionId', '$path.sectionId'),
            title: _string(item, 'title', '$path.title'),
            readinessCode: _string(item, 'readinessCode', '$path.readinessCode'),
            startDate: start,
            endDate: end,
            sourceSpreadsheetId: _optionalString(item, 'sourceSpreadsheetId', path),
            sourceSheetId: _optionalInteger(item, 'sourceSheetId', '$path.sourceSheetId'),
            sourceSheetTitle: _optionalString(item, 'sourceSheetTitle', path),
            sourcePageIndex: _optionalInteger(item, 'sourcePageIndex', '$path.sourcePageIndex'),
            sourcePageFingerprint: _optionalString(item, 'sourcePageFingerprint', path),
            sourceRegionId: _optionalString(item, 'sourceRegionId', path),
            sourceRegionStartRow: _optionalInteger(item, 'sourceRegionStartRow', '$path.sourceRegionStartRow'),
            sourceRegionEndRow: _optionalInteger(item, 'sourceRegionEndRow', '$path.sourceRegionEndRow'),
            sourceRegionStartColumn: _optionalInteger(item, 'sourceRegionStartColumn', '$path.sourceRegionStartColumn'),
            sourceRegionEndColumn: _optionalInteger(item, 'sourceRegionEndColumn', '$path.sourceRegionEndColumn'),
            reasonCodes: _stringList(item, 'reasonCodes', '$path.reasonCodes'),
            ocrObservationIds: _optionalStringList(
              item,
              'ocrObservationIds',
              '$path.ocrObservationIds',
            ) ?? const [],
            contextSnapshot: _optionalSectionContext(
              item['contextSnapshot'],
              '$path.contextSnapshot',
            ),
          );
        })
        .toList(growable: false);
    final regionCandidates = json['regionCandidates'] == null
        ? const <GridRosterProvenanceRegionCandidate>[]
        : _array(
            json,
            'regionCandidates',
            r'$.provenance.regionCandidates',
          ).map((entry) {
            const path = r'$.provenance.regionCandidates[]';
            final item = _object(entry, path);
            return GridRosterProvenanceRegionCandidate(
              regionId: _string(item, 'regionId', '$path.regionId'),
              sheetId: _integer(item, 'sheetId', '$path.sheetId'),
              sheetTitle: _string(item, 'sheetTitle', '$path.sheetTitle'),
              startRow: _integer(item, 'startRow', '$path.startRow'),
              endRow: _integer(item, 'endRow', '$path.endRow'),
              startColumn: _integer(item, 'startColumn', '$path.startColumn'),
              endColumn: _integer(item, 'endColumn', '$path.endColumn'),
              blankRowGaps: _optionalIntegerList(
                    item,
                    'blankRowGaps',
                    '$path.blankRowGaps',
                  ) ??
                  const [],
              blankColumnGaps: _optionalIntegerList(
                    item,
                    'blankColumnGaps',
                    '$path.blankColumnGaps',
                  ) ??
                  const [],
              evidence:
                  _optionalStringList(item, 'evidence', path) ?? const [],
            );
          }).toList(growable: false);
    final assignments = _array(
      json,
      'assignments',
      r'$.provenance.assignments',
    ).map((entry) {
      const path = r'$.provenance.assignments[]';
      final item = _object(entry, path);
      return GridRosterAssignmentProvenance(
        sourceAssignmentId: _string(item, 'sourceAssignmentId', '$path.sourceAssignmentId'),
        sectionId: _string(item, 'sectionId', '$path.sectionId'),
        sourceCellReference: _optionalString(item, 'sourceCellReference', path),
        sourcePageIndex: _optionalInteger(item, 'sourcePageIndex', '$path.sourcePageIndex'),
        sourceLocationKind: _optionalEnumValue(
          RosterSourceLocationKind.values,
          item['sourceLocationKind'],
          '$path.sourceLocationKind',
        ),
        sourceBounds: _optionalSourceBounds(item['sourceBounds'], '$path.sourceBounds'),
        assignmentDate: _optionalDate(item, 'assignmentDate', path),
        canonicalEmployeeId: _optionalString(item, 'canonicalEmployeeId', path),
        shiftTemplateId: _optionalString(item, 'shiftTemplateId', path),
        reviewDecision: _enumValue(
          GridRosterReviewDecision.values,
          _string(item, 'reviewDecision', '$path.reviewDecision'),
          '$path.reviewDecision',
        ),
        shiftRuleKind: _enumValue(
          GridRosterShiftRuleKind.values,
          _string(item, 'shiftRuleKind', '$path.shiftRuleKind'),
          '$path.shiftRuleKind',
        ),
        reviewerId: _optionalString(item, 'reviewerId', path),
        reviewedAtUtc: _optionalTimestamp(item, 'reviewedAtUtc', path),
        // Older schema-one records may retain a semantic mapping after
        // source observations were omitted. Such mappings cannot be
        // independently verified, so do not restore dangling evidence.
        ocrCellMapping: sourceObservations.isEmpty
            ? null
            : _optionalOcrCellMapping(
                item['ocrCellMapping'],
                '$path.ocrCellMapping',
                sourceObservationById,
              ),
      );
    }).toList(growable: false);
    final diagnostics = _array(
      json,
      'diagnostics',
      r'$.provenance.diagnostics',
    ).map((entry) {
      const path = r'$.provenance.diagnostics[]';
      final item = _object(entry, path);
      return GridRosterProvenanceDiagnostic(
        code: _string(item, 'code', '$path.code'),
        severity: _enumValue(
          GridRosterDiagnosticSeverity.values,
          _string(item, 'severity', '$path.severity'),
          '$path.severity',
        ),
        sectionId: _optionalString(item, 'sectionId', path),
        sourceCellReference: _optionalString(item, 'sourceCellReference', path),
      );
    }).toList(growable: false);

    try {
      return GridRosterImportProvenance(
      importRunId: _string(json, 'importRunId', r'$.provenance.importRunId'),
      sourceFingerprint: _string(json, 'sourceFingerprint', r'$.provenance.sourceFingerprint'),
      parserVersion: _string(json, 'parserVersion', r'$.provenance.parserVersion'),
      createdAtUtc: _timestamp(json, 'createdAtUtc', r'$.provenance.createdAtUtc'),
      targetScheduleId: _string(json, 'targetScheduleId', r'$.provenance.targetScheduleId'),
      targetScheduleRevision: _string(json, 'targetScheduleRevision', r'$.provenance.targetScheduleRevision'),
      lifecycle: _enumValue(
        GridRosterImportLifecycle.values,
        _string(json, 'lifecycle', r'$.provenance.lifecycle'),
        r'$.provenance.lifecycle',
      ),
      contextIsolationEnabled:
          _optionalBoolean(json, 'contextIsolationEnabled', r'$.provenance') ??
          false,
      acceptedScheduleFingerprint: _optionalString(
        json,
        'acceptedScheduleFingerprint',
        r'$.provenance',
      ),
      sourceRevisionId: _optionalString(
        json,
        'sourceRevisionId',
        r'$.provenance',
      ),
      imageProvenance: _optionalImageProvenance(
        json['imageProvenance'],
        r'$.provenance.imageProvenance',
      ),
      // Layout decisions are only actionable when their source observations
      // are present. Older schema-one envelopes may omit observations; discard
      // these unverifiable review references rather than retaining dangling IDs
      // or weakening validation for envelopes that do include evidence.
      ocrLayoutReview: sourceObservations.isEmpty
          ? null
          : _optionalOcrLayoutReview(
              json['ocrLayoutReview'],
              r'$.provenance.ocrLayoutReview',
              sourceObservationById,
            ),
      sectionOcrLayoutReviews: sourceObservations.isEmpty
          ? const []
          : _optionalSectionOcrLayoutReviews(
              json['sectionOcrLayoutReviews'],
              r'$.provenance.sectionOcrLayoutReviews',
              sourceObservationById,
            ),
      regionCandidates: regionCandidates,
      sections: sections,
      assignments: assignments,
      diagnostics: diagnostics,
      sourceObservations: sourceObservations,
      embeddedMediaEvidence: embeddedMediaEvidence,
      );
    } on ArgumentError catch (error) {
      throw GridRosterProvenanceCodecException(
        'Invalid Grid provenance: ${error.message}',
      );
    }
  }
}

bool? _optionalBoolean(
  Map<String, Object?> json,
  String key,
  String path,
) {
  final value = json[key];
  if (value == null) return null;
  if (value is! bool) {
    throw GridRosterProvenanceCodecException(
      '$path.$key must be boolean or null.',
    );
  }
  return value;
}

GridRosterProvenanceSectionContext? _optionalSectionContext(
  Object? value,
  String path,
) {
  if (value == null) return null;
  final item = _object(value, path);
  final start = _optionalDate(item, 'dateScopeStart', path);
  final end = _optionalDate(item, 'dateScopeEnd', path);
  if (start == null || end == null) {
    throw GridRosterProvenanceCodecException(
      '$path must include both dateScopeStart and dateScopeEnd.',
    );
  }
  final organizationIds =
      _optionalBoolean(item, 'usesOrganizationDepartmentIds', path) ?? false;
  try {
    return GridRosterProvenanceSectionContext(
      contextId: _string(item, 'contextId', '$path.contextId'),
      sourceRevisionFingerprint: _string(
        item,
        'sourceRevisionFingerprint',
        '$path.sourceRevisionFingerprint',
      ),
      sourceRegionIdentity: _string(
        item,
        'sourceRegionIdentity',
        '$path.sourceRegionIdentity',
      ),
      dateScopeStart: start,
      dateScopeEnd: end,
      employeeIds: _stringList(item, 'employeeIds', '$path.employeeIds'),
      shiftTemplateIds: _stringList(
        item,
        'shiftTemplateIds',
        '$path.shiftTemplateIds',
      ),
      calendarSystem: _string(item, 'calendarSystem', '$path.calendarSystem'),
      timeZone: _string(item, 'timeZone', '$path.timeZone'),
      shiftRuleFingerprint: _string(
        item,
        'shiftRuleFingerprint',
        '$path.shiftRuleFingerprint',
      ),
      calendarId: _optionalString(item, 'calendarId', path),
      departmentId: _optionalString(item, 'departmentId', path),
      usesOrganizationDepartmentIds: organizationIds,
    );
  } on ArgumentError catch (error) {
    throw GridRosterProvenanceCodecException(
      '$path is invalid: ${error.message}',
    );
  }
}

RosterImageProvenance? _optionalImageProvenance(
  Object? value,
  String path,
) {
  if (value == null) return null;
  final item = _object(value, path);
  final original = _object(
    item['originalDimensions'],
    '$path.originalDimensions',
  );
  final cropped = _object(
    item['croppedDimensions'],
    '$path.croppedDimensions',
  );
  final rawRect = item['cropRectInOriginalImage'];
  RosterImagePixelRect? rect;
  if (rawRect != null) {
    final bounds = _object(rawRect, '$path.cropRectInOriginalImage');
    rect = RosterImagePixelRect(
      left: _integer(bounds, 'left', '$path.cropRectInOriginalImage.left'),
      top: _integer(bounds, 'top', '$path.cropRectInOriginalImage.top'),
      right: _integer(bounds, 'right', '$path.cropRectInOriginalImage.right'),
      bottom: _integer(bounds, 'bottom', '$path.cropRectInOriginalImage.bottom'),
    );
  }
  return RosterImageProvenance(
    sourceFileName: _string(
      item,
      'sourceFileName',
      '$path.sourceFileName',
    ),
    originalFingerprint: _string(
      item,
      'originalFingerprint',
      '$path.originalFingerprint',
    ),
    croppedFingerprint: _string(
      item,
      'croppedFingerprint',
      '$path.croppedFingerprint',
    ),
    originalWidth: _integer(original, 'width', '$path.originalDimensions.width'),
    originalHeight: _integer(original, 'height', '$path.originalDimensions.height'),
    croppedWidth: _integer(cropped, 'width', '$path.croppedDimensions.width'),
    croppedHeight: _integer(cropped, 'height', '$path.croppedDimensions.height'),
    cropRectInOriginalImage: rect,
  );
}

String? _dateOnly(DateTime? value) => value == null
    ? null
    : '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

Map<String, Object?> _object(Object? value, String path) {
  if (value is! Map) throw GridRosterProvenanceCodecException('$path must be an object.');
  try {
    return Map<String, Object?>.from(value);
  } on Object {
    throw GridRosterProvenanceCodecException('$path must have string keys.');
  }
}

List<Object?> _array(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value is! List) throw GridRosterProvenanceCodecException('$path must be a list.');
  return List<Object?>.from(value);
}

String _string(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value is! String) throw GridRosterProvenanceCodecException('$path must be a string.');
  return value;
}

String? _optionalString(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) throw GridRosterProvenanceCodecException('$path.$key must be a string or null.');
  return value;
}

int _integer(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value is! int) throw GridRosterProvenanceCodecException('$path must be an integer.');
  return value;
}

int? _optionalInteger(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value == null) return null;
  if (value is! int) {
    throw GridRosterProvenanceCodecException('$path must be an integer or null.');
  }
  return value;
}

List<String> _stringList(Map<String, Object?> json, String key, String path) {
  final values = _array(json, key, path);
  if (values.any((value) => value is! String)) {
    throw GridRosterProvenanceCodecException('$path must contain only strings.');
  }
  return values.cast<String>();
}

List<String>? _optionalStringList(Map<String, Object?> json, String key, String path) {
  if (!json.containsKey(key)) return null;
  return _stringList(json, key, path);
}

List<int>? _optionalIntegerList(Map<String, Object?> json, String key, String path) {
  if (!json.containsKey(key)) return null;
  final values = _array(json, key, path);
  if (values.any((value) => value is! int)) {
    throw GridRosterProvenanceCodecException('$path must contain only integers.');
  }
  return values.cast<int>();
}

DateTime _timestamp(Map<String, Object?> json, String key, String path) {
  final value = _string(json, key, path);
  final parsed = DateTime.tryParse(value);
  if (parsed == null || !value.endsWith('Z')) {
    throw GridRosterProvenanceCodecException('$path must be a valid UTC timestamp.');
  }
  return parsed.toUtc();
}

DateTime? _optionalTimestamp(Map<String, Object?> json, String key, String path) {
  if (json[key] == null) return null;
  return _timestamp(json, key, path);
}

DateTime? _optionalDate(Map<String, Object?> json, String key, String path) {
  final value = _optionalString(json, key, path);
  if (value == null) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null || parsed.toIso8601String().substring(0, 10) != value) {
    throw GridRosterProvenanceCodecException('$path.$key must be an ISO calendar date.');
  }
  return DateTime.utc(parsed.year, parsed.month, parsed.day);
}

T _enumValue<T extends Enum>(List<T> values, String name, String path) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw GridRosterProvenanceCodecException('$path has unknown value "$name".');
}

T? _optionalEnumValue<T extends Enum>(
  List<T> values,
  Object? raw,
  String path,
) {
  if (raw == null) return null;
  if (raw is! String) {
    throw GridRosterProvenanceCodecException('$path must be a string or null.');
  }
  for (final value in values) {
    if (value.name == raw) return value;
  }
  throw GridRosterProvenanceCodecException('$path has unknown value "$raw".');
}

RosterSourceBounds? _optionalSourceBounds(Object? raw, String path) {
  if (raw == null) return null;
  if (raw is! Map) {
    throw GridRosterProvenanceCodecException('$path must be an object or null.');
  }
  final values = Map<String, Object?>.from(raw);
  double number(String key) {
    final value = values[key];
    if (value is! num || !value.toDouble().isFinite) {
      throw GridRosterProvenanceCodecException('$path.$key must be a finite number.');
    }
    return value.toDouble();
  }
  try {
    return RosterSourceBounds(
      left: number('left'),
      top: number('top'),
      right: number('right'),
      bottom: number('bottom'),
    );
  } on ArgumentError catch (error) {
    throw GridRosterProvenanceCodecException('$path is invalid: ${error.message}');
  }
}


RosterSourceObservation _sourceObservation(Object? raw, String path) {
  final item = _object(raw, path);
  final bounds = _optionalSourceBounds(item['bounds'], '$path.bounds');
  if (bounds == null) throw GridRosterProvenanceCodecException('$path.bounds is required.');
  final redactedRaw = item['textRedacted'];
  if (redactedRaw != null && redactedRaw is! bool) {
    throw GridRosterProvenanceCodecException('$path.textRedacted must be boolean.');
  }
  final isRedacted = redactedRaw == true || item['text'] == null;
  final confidenceRaw = item['confidence'];
  if (confidenceRaw != null && confidenceRaw is! num) {
    throw GridRosterProvenanceCodecException('$path.confidence must be numeric or null.');
  }
  try {
    return RosterSourceObservation(
      id: _string(item, 'id', '$path.id'),
      text: isRedacted ? '[redacted]' : _string(item, 'text', '$path.text'),
      bounds: bounds,
      confidence: (confidenceRaw as num?)?.toDouble(),
      pageIndex: _optionalInteger(item, 'pageIndex', '$path.pageIndex'),
      sourceAssetId: _optionalString(item, 'sourceAssetId', path),
      coordinateSpace: _string(item, 'coordinateSpace', '$path.coordinateSpace'),
      textRedacted: isRedacted,
    );
  } on ArgumentError catch (error) {
    throw GridRosterProvenanceCodecException('$path is invalid: ${error.message}');
  }
}

GridRosterOcrLayoutReview? _optionalOcrLayoutReview(
  Object? value,
  String path,
  Map<String, RosterSourceObservation> observationsById,
) {
  if (value == null) return null;
  final item = _object(value, path);
  final observationIds = _stringList(
    item,
    'sourceObservationIds',
    '$path.sourceObservationIds',
  );
  return GridRosterOcrLayoutReview(
    sourceFingerprint: _string(item, 'sourceFingerprint', '$path.sourceFingerprint'),
    coordinateSpace: _string(item, 'coordinateSpace', '$path.coordinateSpace'),
    sourceAssetId: _optionalString(item, 'sourceAssetId', path) ??
        _singleSourceAssetId(observationIds, observationsById),
    orientation: _enumValue(
      GridRosterOcrLayoutOrientation.values,
      _string(item, 'orientation', '$path.orientation'),
      '$path.orientation',
    ),
    dateHeaderIndex: _integer(item, 'dateHeaderIndex', '$path.dateHeaderIndex'),
    employeeHeaderIndex: _integer(item, 'employeeHeaderIndex', '$path.employeeHeaderIndex'),
    dateHeaderIndices: _optionalIntegerList(item, 'dateHeaderIndices', '$path.dateHeaderIndices'),
    employeeHeaderIndices: _optionalIntegerList(item, 'employeeHeaderIndices', '$path.employeeHeaderIndices'),
    reviewerId: _string(item, 'reviewerId', '$path.reviewerId'),
    reviewedAtUtc: _timestamp(item, 'reviewedAtUtc', '$path.reviewedAtUtc'),
    sourceObservationIds: observationIds,
  );
}

List<GridRosterSectionOcrLayoutReview> _optionalSectionOcrLayoutReviews(
  Object? value,
  String path,
  Map<String, RosterSourceObservation> observationsById,
) {
  if (value == null) return const [];
  if (value is! List) {
    throw GridRosterProvenanceCodecException('$path must be a list.');
  }
  return value.map((entry) {
    final item = _object(entry, '$path[]');
    final review = _optionalOcrLayoutReview(
      item['layoutReview'],
      '$path[].layoutReview',
      observationsById,
    );
    if (review == null) {
      throw GridRosterProvenanceCodecException('$path[].layoutReview is required.');
    }
    return GridRosterSectionOcrLayoutReview(
      sectionId: _string(item, 'sectionId', '$path[].sectionId'),
      layoutReview: review,
    );
  }).toList(growable: false);
}

Map<String, double>? _sourceBoundsMap(RosterSourceBounds? bounds) =>
    bounds == null
        ? null
        : {
            'left': bounds.left,
            'top': bounds.top,
            'right': bounds.right,
            'bottom': bounds.bottom,
          };

GridRosterOcrCellMapping? _optionalOcrCellMapping(
  Object? value,
  String path,
  Map<String, RosterSourceObservation> observationsById,
) {
  if (value == null) return null;
  final item = _object(value, path);
  try {
    final dateIds = _optionalStringList(
          item,
          'dateObservationIds',
          '$path.dateObservationIds',
        ) ??
        [_string(item, 'dateObservationId', '$path.dateObservationId')];
    final employeeIds = _optionalStringList(
          item,
          'employeeObservationIds',
          '$path.employeeObservationIds',
        ) ??
        [_string(item, 'employeeObservationId', '$path.employeeObservationId')];
    final shiftIds = _optionalStringList(
          item,
          'shiftObservationIds',
          '$path.shiftObservationIds',
        ) ??
        [_string(item, 'shiftObservationId', '$path.shiftObservationId')];
    final allIds = [...dateIds, ...employeeIds, ...shiftIds];
    return GridRosterOcrCellMapping(
      sourceAssignmentId: _string(item, 'sourceAssignmentId', '$path.sourceAssignmentId'),
      sourceFingerprint: _string(item, 'sourceFingerprint', '$path.sourceFingerprint'),
      coordinateSpace: _string(item, 'coordinateSpace', '$path.coordinateSpace'),
      sourceAssetId: _optionalString(item, 'sourceAssetId', path) ??
          _singleSourceAssetId(allIds, observationsById),
      dateObservationIds: dateIds,
      employeeObservationIds: employeeIds,
      shiftObservationIds: shiftIds,
      reviewerId: _string(item, 'reviewerId', '$path.reviewerId'),
      reviewedAtUtc: _timestamp(item, 'reviewedAtUtc', '$path.reviewedAtUtc'),
      dateCellBounds: _optionalSourceBounds(item['dateCellBounds'], '$path.dateCellBounds'),
      employeeCellBounds: _optionalSourceBounds(item['employeeCellBounds'], '$path.employeeCellBounds'),
      shiftCellBounds: _optionalSourceBounds(item['shiftCellBounds'], '$path.shiftCellBounds'),
    );
  } on ArgumentError catch (error) {
    throw GridRosterProvenanceCodecException('$path is invalid: ${error.message}');
  }
}


String? _singleSourceAssetId(
  List<String> observationIds,
  Map<String, RosterSourceObservation> observationsById,
) {
  final sourceAssetIds = observationIds
      .map((id) => observationsById[id]?.sourceAssetId)
      .toSet();
  return sourceAssetIds.length == 1 ? sourceAssetIds.single : null;
}

List<RosterSourceObservation> _migrateLegacyEmbeddedMediaSourceIdentities(
  List<RosterSourceObservation> observations,
  List<XlsxEmbeddedMediaEvidence> mediaEvidence,
) {
  final mediaByObservationId = <String, XlsxEmbeddedMediaEvidence>{};
  for (final media in mediaEvidence) {
    for (final observationId in media.ocrObservationIds) {
      final previous = mediaByObservationId[observationId];
      if (previous != null &&
          (previous.mediaPartName != media.mediaPartName ||
              previous.sha256 != media.sha256)) {
        throw GridRosterProvenanceCodecException(
          'Legacy embedded-media observation is attributed to multiple media assets.',
        );
      }
      mediaByObservationId[observationId] = media;
    }
  }
  return observations.map((observation) {
    if (observation.sourceAssetId != null) return observation;
    final media = mediaByObservationId[observation.id];
    if (media == null) return observation;
    if (media.sources.length != 1) {
      throw GridRosterProvenanceCodecException(
        'Legacy embedded-media OCR observation cannot be safely scoped because its image is reused by multiple worksheet anchors.',
      );
    }
    return RosterSourceObservation(
      id: observation.id,
      text: observation.text,
      bounds: observation.bounds,
      confidence: observation.confidence,
      pageIndex: observation.pageIndex,
      sourceAssetId: media.sourceIdentityFor(media.sources.single),
      coordinateSpace: observation.coordinateSpace,
      textRedacted: observation.textRedacted,
    );
  }).toList(growable: false);
}

import 'dart:convert';

import '../domain/grid_roster_import_provenance.dart';
import '../domain/roster_source_location.dart';

class GridRosterProvenanceCodecException implements Exception {
  const GridRosterProvenanceCodecException(this.message);

  final String message;

  @override
  String toString() => 'GridRosterProvenanceCodecException: $message';
}

class GridRosterImportProvenanceJsonCodec {
  const GridRosterImportProvenanceJsonCodec();

  String encode(GridRosterImportProvenance value) {
    return jsonEncode({
      'format': GridRosterImportProvenance.format,
      'schemaVersion': GridRosterImportProvenance.schemaVersion,
      'provenance': {
        'importRunId': value.importRunId,
        'sourceFingerprint': value.sourceFingerprint,
        'parserVersion': value.parserVersion,
        'createdAtUtc': value.createdAtUtc.toIso8601String(),
        'targetScheduleId': value.targetScheduleId,
        'targetScheduleRevision': value.targetScheduleRevision,
        'lifecycle': value.lifecycle.name,
        'acceptedScheduleFingerprint': value.acceptedScheduleFingerprint,
        'sourceRevisionId': value.sourceRevisionId,
        'imageProvenance': value.imageProvenance?.toMap(),
        'ocrLayoutReview': value.ocrLayoutReview == null
            ? null
            : {
                'sourceFingerprint': value.ocrLayoutReview!.sourceFingerprint,
                'coordinateSpace': value.ocrLayoutReview!.coordinateSpace,
                'orientation': value.ocrLayoutReview!.orientation.name,
                'dateHeaderIndex': value.ocrLayoutReview!.dateHeaderIndex,
                'employeeHeaderIndex': value.ocrLayoutReview!.employeeHeaderIndex,
                'dateHeaderIndices': value.ocrLayoutReview!.dateHeaderIndices,
                'employeeHeaderIndices': value.ocrLayoutReview!.employeeHeaderIndices,
                'reviewerId': value.ocrLayoutReview!.reviewerId,
                'reviewedAtUtc': value.ocrLayoutReview!.reviewedAtUtc.toIso8601String(),
                'sourceObservationIds': value.ocrLayoutReview!.sourceObservationIds,
              },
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
              'coordinateSpace': observation.coordinateSpace,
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
              'reasonCodes': section.reasonCodes,
              'ocrObservationIds': section.ocrObservationIds,
            },
        ],
        'assignments': [
          for (final assignment in value.assignments)
            {
              'sourceAssignmentId': assignment.sourceAssignmentId,
              'sectionId': assignment.sectionId,
              'sourceCellReference': assignment.sourceCellReference,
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
              'reviewedAtUtc': assignment.reviewedAtUtc?.toIso8601String(),
              'ocrCellMapping': assignment.ocrCellMapping == null
                  ? null
                  : {
                      'sourceAssignmentId': assignment.ocrCellMapping!.sourceAssignmentId,
                      'sourceFingerprint': assignment.ocrCellMapping!.sourceFingerprint,
                      'coordinateSpace': assignment.ocrCellMapping!.coordinateSpace,
                      'dateObservationIds': assignment.ocrCellMapping!.dateObservationIds,
                      'employeeObservationIds': assignment.ocrCellMapping!.employeeObservationIds,
                      'shiftObservationIds': assignment.ocrCellMapping!.shiftObservationIds,
                      'reviewerId': assignment.ocrCellMapping!.reviewerId,
                      'reviewedAtUtc': assignment.ocrCellMapping!.reviewedAtUtc.toIso8601String(),
                    },
            },
        ],
        'diagnostics': [
          for (final diagnostic in value.diagnostics)
            {
              'code': diagnostic.code,
              'severity': diagnostic.severity.name,
              'sectionId': diagnostic.sectionId,
              'sourceAssignmentId': diagnostic.sourceAssignmentId,
              'details': diagnostic.details,
            },
        ],
      },
    });
  }

  GridRosterImportProvenance decode(String encoded) {
    final Object? decoded;
    try {
      decoded = jsonDecode(encoded);
    } on FormatException catch (error) {
      throw GridRosterProvenanceCodecException('Invalid JSON: ${error.message}');
    }
    if (decoded is! Map) {
      throw const GridRosterProvenanceCodecException('Envelope must be a JSON object.');
    }
    final envelope = Map<String, Object?>.from(decoded);
    if (_string(envelope, 'format', r'$.format') != GridRosterImportProvenance.format) {
      throw const GridRosterProvenanceCodecException('Unknown provenance format.');
    }
    if (_integer(envelope, 'schemaVersion', r'$.schemaVersion') !=
        GridRosterImportProvenance.schemaVersion) {
      throw const GridRosterProvenanceCodecException('Unsupported provenance schema version.');
    }
    final json = _object(envelope['provenance'], r'$.provenance');
    final sourceObservations = json['sourceObservations'] == null
        ? const <RosterSourceObservation>[]
        : _array(json, 'sourceObservations', r'$.provenance.sourceObservations')
              .map((entry) => _sourceObservation(entry, r'$.provenance.sourceObservations[]'))
              .toList(growable: false);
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
            reasonCodes: _stringList(item, 'reasonCodes', '$path.reasonCodes'),
            ocrObservationIds: _optionalStringList(
              item,
              'ocrObservationIds',
              '$path.ocrObservationIds',
            ) ?? const [],
          );
        })
        .toList(growable: false);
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
        ocrCellMapping: _optionalOcrCellMapping(
          item['ocrCellMapping'],
          '$path.ocrCellMapping',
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
      final rawDetails = item['details'];
      Map<String, String>? details;
      if (rawDetails != null) {
        final raw = _object(rawDetails, '$path.details');
        if (raw.values.any((value) => value is! String)) {
          throw const GridRosterProvenanceCodecException(
            'Diagnostic details must contain only strings.',
          );
        }
        details = raw.cast<String, String>();
      }
      return GridRosterProvenanceDiagnostic(
        code: _string(item, 'code', '$path.code'),
        severity: _enumValue(
          GridRosterDiagnosticSeverity.values,
          _string(item, 'severity', '$path.severity'),
          '$path.severity',
        ),
        sectionId: _optionalString(item, 'sectionId', path),
        sourceAssignmentId: _optionalString(item, 'sourceAssignmentId', path),
        details: details,
      );
    }).toList(growable: false);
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
      ocrLayoutReview: _optionalOcrLayoutReview(
        json['ocrLayoutReview'],
        r'$.provenance.ocrLayoutReview',
      ),
      sections: sections,
      assignments: assignments,
      diagnostics: diagnostics,
      sourceObservations: sourceObservations,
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
      coordinateSpace: _string(item, 'coordinateSpace', '$path.coordinateSpace'),
      textRedacted: isRedacted,
    );
  } on ArgumentError catch (error) {
    throw GridRosterProvenanceCodecException('$path is invalid: ${error.message}');
  }
}

GridRosterOcrLayoutReview? _optionalOcrLayoutReview(Object? value, String path) {
  if (value == null) return null;
  final item = _object(value, path);
  return GridRosterOcrLayoutReview(
    sourceFingerprint: _string(item, 'sourceFingerprint', '$path.sourceFingerprint'),
    coordinateSpace: _string(item, 'coordinateSpace', '$path.coordinateSpace'),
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
    sourceObservationIds: _stringList(item, 'sourceObservationIds', '$path.sourceObservationIds'),
  );
}


GridRosterOcrCellMapping? _optionalOcrCellMapping(Object? value, String path) {
  if (value == null) return null;
  final item = _object(value, path);
  try {
    return GridRosterOcrCellMapping(
      sourceAssignmentId: _string(item, 'sourceAssignmentId', '$path.sourceAssignmentId'),
      sourceFingerprint: _string(item, 'sourceFingerprint', '$path.sourceFingerprint'),
      coordinateSpace: _string(item, 'coordinateSpace', '$path.coordinateSpace'),
      dateObservationIds: _optionalStringList(item, 'dateObservationIds', '$path.dateObservationIds') ??
          [_string(item, 'dateObservationId', '$path.dateObservationId')],
      employeeObservationIds: _optionalStringList(item, 'employeeObservationIds', '$path.employeeObservationIds') ??
          [_string(item, 'employeeObservationId', '$path.employeeObservationId')],
      shiftObservationIds: _optionalStringList(item, 'shiftObservationIds', '$path.shiftObservationIds') ??
          [_string(item, 'shiftObservationId', '$path.shiftObservationId')],
      reviewerId: _string(item, 'reviewerId', '$path.reviewerId'),
      reviewedAtUtc: _timestamp(item, 'reviewedAtUtc', '$path.reviewedAtUtc'),
    );
  } on ArgumentError catch (error) {
    throw GridRosterProvenanceCodecException('$path is invalid: ${error.message}');
  }
}

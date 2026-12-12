import '../../../domain/entities/employee.dart';
import '../../../domain/entities/schedule.dart';
import '../../../domain/entities/schedule_month.dart';
import '../../../domain/entities/shift_assignment.dart';
import '../../../domain/entities/shift_template.dart';
import '../../../domain/entities/shift_type.dart';
import '../../../models/shift.dart' show ShiftCategory, ShiftCategoryInfo;
import '../domain/grid_roster_import_provenance.dart';
import '../domain/grid_roster_section_context.dart';
import '../../excel_import/application/roster_ocr_layout_candidate.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/roster_source_location.dart';
import 'grid_roster_review_session.dart';
import 'monthly_roster_section_parser.dart';
import 'monthly_roster_section_safety.dart';

/// Explicit reviewer decision for one stable source assignment.
class GridRosterAssignmentDecision {
  const GridRosterAssignmentDecision({
    required this.include,
    required this.reviewerId,
    required this.reviewedAtUtc,
    this.employeeId,
    this.shiftTemplateId,
    this.startTime,
    this.endTime,
  });

  final bool include;
  final String? employeeId;
  final String? shiftTemplateId;
  /// Reviewer-entered local shift times when no trusted time rule exists.
  final Duration? startTime;
  final Duration? endTime;
  final String reviewerId;
  final DateTime reviewedAtUtc;
}

/// Result of converting a fully reviewed Grid session into a canonical
/// Schedule candidate. It is not persisted and does not trigger Calendar sync.
class GridRosterCanonicalConversionResult {
  const GridRosterCanonicalConversionResult({
    required this.schedule,
    required this.preparedProvenance,
    required this.includedAssignmentCount,
    required this.excludedAssignmentCount,
  });

  final Schedule schedule;
  final GridRosterImportProvenance preparedProvenance;
  final int includedAssignmentCount;
  final int excludedAssignmentCount;

  /// Produces the provenance form required by the bundle journal after the
  /// caller has explicitly accepted the Schedule candidate.
  GridRosterImportProvenance committedProvenance({
    required String acceptedScheduleFingerprint,
  }) {
    if (acceptedScheduleFingerprint.trim().isEmpty) {
      throw ArgumentError.value(
        acceptedScheduleFingerprint,
        'acceptedScheduleFingerprint',
        'Must not be empty.',
      );
    }
    return GridRosterImportProvenance(
      importRunId: preparedProvenance.importRunId,
      sourceFingerprint: preparedProvenance.sourceFingerprint,
      parserVersion: preparedProvenance.parserVersion,
      createdAtUtc: preparedProvenance.createdAtUtc,
      targetScheduleId: preparedProvenance.targetScheduleId,
      targetScheduleRevision: preparedProvenance.targetScheduleRevision,
      lifecycle: GridRosterImportLifecycle.committed,
      acceptedScheduleFingerprint: acceptedScheduleFingerprint,
      sourceRevisionId: preparedProvenance.sourceRevisionId,
      imageProvenance: preparedProvenance.imageProvenance,
      ocrLayoutReview: preparedProvenance.ocrLayoutReview,
      sectionOcrLayoutReviews: preparedProvenance.sectionOcrLayoutReviews,
      regionCandidates: preparedProvenance.regionCandidates,
      sourceObservations: preparedProvenance.sourceObservations,
      sections: preparedProvenance.sections,
      assignments: preparedProvenance.assignments,
      diagnostics: preparedProvenance.diagnostics,
    );
  }
}

/// Fail-closed error raised when review evidence cannot be converted safely.
class GridRosterCanonicalConversionException implements Exception {
  const GridRosterCanonicalConversionException(this.message);

  final String message;

  @override
  String toString() => 'GridRosterCanonicalConversionException: $message';
}

/// Converts an immutable review snapshot using explicit, per-assignment
/// human decisions. Existing Schedule data is preserved; collisions fail
/// closed instead of silently replacing or deduplicating assignments.
class GridRosterCanonicalConverter {
  const GridRosterCanonicalConverter();

  GridRosterCanonicalConversionResult convert({
    required GridRosterReviewSession session,
    required Schedule targetSchedule,
    required Iterable<Employee> employees,
    required Iterable<ShiftTemplate> shiftTemplates,
    required Map<String, GridRosterAssignmentDecision> decisions,
    required String importRunId,
    required String parserVersion,
    required DateTime createdAtUtc,
    String? sourceRevisionId,
    GridRosterOcrLayoutReview? ocrLayoutReview,
    Map<String, GridRosterOcrLayoutReview> sectionOcrLayoutReviews = const {},
    Map<String, GridRosterOcrCellMapping> ocrCellMappings = const {},
  }) {
    _requireText(importRunId, 'importRunId');
    _requireText(parserVersion, 'parserVersion');
    if (targetSchedule.id != session.targetScheduleId) {
      throw const GridRosterCanonicalConversionException(
        'Target Schedule id does not match the review session.',
      );
    }

    _validateTargetSchedule(targetSchedule);
    final employeeById = <String, Employee>{
      for (final employee in employees)
        if (employee.active) employee.id: employee,
    };
    final templateById = <String, ShiftTemplate>{
      for (final template in shiftTemplates)
        if (template.active) template.id: template,
    };
    final assignmentReviews = <String, _ReviewedAssignment>{};
    final shiftTypesById = <String, ShiftType>{};
    final sectionIds = <String, String>{};
    final provenanceSections = <GridRosterProvenanceSection>[];
    final diagnostics = <GridRosterProvenanceDiagnostic>[];

    for (final sectionReview in session.sections) {
      final section = sectionReview.assessment.section;
      final sectionId = sectionIdFor(session.sourceFingerprint, section);
      if (sectionIds.containsKey(sectionId)) {
        throw const GridRosterCanonicalConversionException(
          'Duplicate source section identity.',
        );
      }
      sectionIds[sectionId] = section.title;
      final assessment = sectionReview.assessment;
      provenanceSections.add(
        GridRosterProvenanceSection(
          sectionId: sectionId,
          title: section.title,
          readinessCode: assessment.readiness.name,
          startDate: section.startDate,
          endDate: section.endDate,
          sourceSpreadsheetId: _sourceSpreadsheetIdForSection(section),
          sourceSheetId: section.sourceSheetId,
          sourceSheetTitle: section.sourceSheetTitle,
          sourcePageIndex: section.sourcePageIndex,
          sourcePageFingerprint: section.sourcePageFingerprint,
          sourceRegionId: section.sourceRegionId,
          sourceRegionStartRow: section.sourceRegionStartRow,
          sourceRegionEndRow: section.sourceRegionEndRow,
          sourceRegionStartColumn: section.sourceRegionStartColumn,
          sourceRegionEndColumn: section.sourceRegionEndColumn,
          reasonCodes: assessment.reasonCodes,
        ),
      );

      if (assessment.readiness == MonthlyRosterSectionReadiness.empty) {
        diagnostics.add(
          GridRosterProvenanceDiagnostic(
            code: 'SECTION_EMPTY',
            severity: GridRosterDiagnosticSeverity.info,
            sectionId: sectionId,
          ),
        );
      }
      if (assessment.readiness == MonthlyRosterSectionReadiness.blockedDate ||
          assessment.readiness == MonthlyRosterSectionReadiness.unsupported) {
        diagnostics.add(
          GridRosterProvenanceDiagnostic(
            code: 'SECTION_BLOCKED',
            severity: GridRosterDiagnosticSeverity.blocking,
            sectionId: sectionId,
          ),
        );
      }

      for (final review in sectionReview.assignments) {
        final source = review.source;
        final sourceId = assignmentId(session.sourceFingerprint, source);
        if (assignmentReviews.containsKey(sourceId)) {
          throw const GridRosterCanonicalConversionException(
            'Duplicate source assignment identity.',
          );
        }
        final decision = decisions[sourceId];
        if (decision == null) {
          throw GridRosterCanonicalConversionException(
            'Missing explicit reviewer decision for $sourceId.',
          );
        }
        _requireText(decision.reviewerId, 'reviewerId');
        final rule = review.shiftRule;
        final hasManualTime = decision.startTime != null || decision.endTime != null;
        if ((decision.startTime == null) != (decision.endTime == null)) {
          throw GridRosterCanonicalConversionException(
            'Manual shift time for $sourceId must include both start and end.',
          );
        }
        if (hasManualTime && decision.shiftTemplateId != null) {
          throw GridRosterCanonicalConversionException(
            'Choose either a shift template or manually confirmed times for $sourceId, not both.',
          );
        }
        if (session.contextIsolationEnabled) {
          final context = sectionReview.context;
          if (!sectionReview.contextConfigured || context == null) {
            if (decision.include ||
                decision.employeeId != null ||
                decision.shiftTemplateId != null) {
              throw GridRosterCanonicalConversionException(
                'Section $sectionId has no configured Context; global staff and shift rules are blocked.',
              );
            }
          } else {
            if (context.id != GridRosterSectionContext.idFor(section)) {
              throw GridRosterCanonicalConversionException(
                'Section Context identity does not match its source section.',
              );
            }
            if (!hasManualTime &&
                rule.templateId != null &&
                !context.shiftTemplateIds.contains(rule.templateId)) {
              throw GridRosterCanonicalConversionException(
                'A global or out-of-context shift rule cannot be used in $sectionId.',
              );
            }
            if (decision.employeeId != null &&
                !context.employeeIds.contains(decision.employeeId)) {
              throw GridRosterCanonicalConversionException(
                'Selected employee is outside the configured Context for $sectionId.',
              );
            }
            if (decision.shiftTemplateId != null &&
                !context.shiftTemplateIds.contains(decision.shiftTemplateId)) {
              throw GridRosterCanonicalConversionException(
                'Selected shift template is outside the configured Context for $sectionId.',
              );
            }
            if (decision.include &&
                (!context.hasValidTimeZone ||
                    context.employeeIds.isEmpty)) {
              throw GridRosterCanonicalConversionException(
                'Section $sectionId has an incomplete Context configuration.',
              );
            }
          }
        }
        if (review.sectionBlocked && decision.include) {
          throw GridRosterCanonicalConversionException(
            'Assignment $sourceId belongs to a blocked section and cannot be included.',
          );
        }
        if (decision.include &&
            assessment.reasonCodes.contains(
              'ASSIGNMENT_OUTSIDE_SECTION_RANGE:${source.sourceCell}',
            )) {
          throw GridRosterCanonicalConversionException(
            'Assignment $sourceId falls outside its declared section date range.',
          );
        }

        Employee? employee;
        ShiftType? shift;
        String? templateId;
        var ruleKind = switch (rule.status) {
          MonthlyRosterShiftRuleStatus.configuredTemplate =>
            GridRosterShiftRuleKind.configuredTemplate,
          MonthlyRosterShiftRuleStatus.ambiguousTemplate =>
            GridRosterShiftRuleKind.ambiguousTemplate,
          MonthlyRosterShiftRuleStatus.unsupportedLabel =>
            GridRosterShiftRuleKind.unsupportedLabel,
          MonthlyRosterShiftRuleStatus.emptyLabel =>
            GridRosterShiftRuleKind.unresolved,
        };
        if (rule.status == MonthlyRosterShiftRuleStatus.configuredTemplate) {
          templateId = rule.templateId;
        }
        if (hasManualTime) {
          templateId = null;
          ruleKind = GridRosterShiftRuleKind.reviewerConfirmedTime;
        }
        if (decision.shiftTemplateId != null) {
          final selectedTemplate = templateById[decision.shiftTemplateId!];
          if (selectedTemplate == null) {
            throw GridRosterCanonicalConversionException(
              'Selected shift template ${decision.shiftTemplateId} is missing or inactive.',
            );
          }
          final normalizedSourceLabel = _normalizeShiftLabel(source.rowLabel);
          final templateAcceptsSourceLabel = [
            selectedTemplate.code,
            selectedTemplate.name,
            selectedTemplate.shortName,
          ].any((alias) =>
              alias.trim().isNotEmpty &&
              _normalizeShiftLabel(alias) == normalizedSourceLabel);
          if (!templateAcceptsSourceLabel) {
            throw GridRosterCanonicalConversionException(
              'Selected shift template does not accept the original source label for $sourceId. '
              'Choose a matching template or enter confirmed start/end times.',
            );
          }
          templateId = selectedTemplate.id;
          ruleKind = GridRosterShiftRuleKind.configuredTemplate;
        }

        if (decision.include) {
          final employeeId = decision.employeeId;
          if (employeeId == null || employeeId.trim().isEmpty) {
            throw GridRosterCanonicalConversionException(
              'Included assignment $sourceId requires an explicit employee selection.',
            );
          }
          employee = employeeById[employeeId];
          if (employee == null) {
            throw GridRosterCanonicalConversionException(
              'Selected employee $employeeId is missing or inactive.',
            );
          }
          if (templateId != null) {
            final template = templateById[templateId];
            if (template == null) {
              throw GridRosterCanonicalConversionException(
                'Configured shift template for $sourceId is missing or inactive.',
              );
            }
            if (template.id == rule.templateId &&
                (template.code != rule.code ||
                    template.startTime != rule.startTime ||
                    template.endTime != rule.endTime)) {
              throw GridRosterCanonicalConversionException(
                'Configured shift template changed after the review snapshot.',
              );
            }
            final sourceShiftName = source.rowLabel.trim();
            if (sourceShiftName.isEmpty) {
              throw GridRosterCanonicalConversionException(
                'Included assignment $sourceId has no source shift label.',
              );
            }
            // The template supplies confirmed time/pay metadata only. The
            // canonical shift name remains the exact label read from source.
            // One template ID represents one source shift label so existing
            // Shift Pay rules remain linked to the canonical template.
            shift = ShiftType(
              // Keep the configured canonical template ID so Shift Pay
              // rules and existing schedule references remain stable.
              id: template.id,
              code: template.code,
              name: source.rowLabel,
              color: template.color,
              startTime: template.startTime,
              endTime: template.endTime,
              workingHours: template.workingHours,
            );
          } else {
            final start = decision.startTime ?? rule.startTime;
            final end = decision.endTime ?? rule.endTime;
            final sourceShiftName = source.rowLabel.trim();
            if (sourceShiftName.isEmpty || start == null || end == null) {
              throw GridRosterCanonicalConversionException(
                'Included assignment $sourceId needs a source shift label and confirmed start/end times. '
                'Enter both times or select an optional time template.',
              );
            }
            final endForDuration = end <= start
                ? end + const Duration(days: 1)
                : end;
            final category = rule.category ?? ShiftCategory.own;
            final code = hasManualTime ? sourceShiftName : rule.code!;
            final shiftId = _builtInShiftId(code, start, end);
            shift = ShiftType(
              id: shiftId,
              code: code,
              name: source.rowLabel,
              color: category.colorValue,
              startTime: start,
              endTime: end,
              workingHours:
                  endForDuration.inMinutes - start.inMinutes <= 0
                      ? 0
                      : (endForDuration.inMinutes - start.inMinutes) / 60,
            );
          }
          _ensureCompatibleShiftType(targetSchedule, shift);
          final resolvedShift = shift;
          final priorShiftType = shiftTypesById.putIfAbsent(
            resolvedShift.id,
            () => resolvedShift,
          );
          if (priorShiftType.code != resolvedShift.code ||
              priorShiftType.name != resolvedShift.name ||
              priorShiftType.color != resolvedShift.color ||
              priorShiftType.startTime != resolvedShift.startTime ||
              priorShiftType.endTime != resolvedShift.endTime ||
              priorShiftType.workingHours != resolvedShift.workingHours) {
            throw GridRosterCanonicalConversionException(
              'Conflicting shift definitions share one canonical ID in this import. '
              'Review the source label and confirmed times.',
            );
          }
        } else if (decision.employeeId != null &&
            decision.employeeId!.trim().isNotEmpty) {
          employee = employeeById[decision.employeeId!];
          if (employee == null) {
            throw GridRosterCanonicalConversionException(
              'Selected employee ${decision.employeeId} is missing or inactive.',
            );
          }
        }

        assignmentReviews[sourceId] = _ReviewedAssignment(
          sectionId: sectionId,
          sourceId: sourceId,
          source: source,
          decision: decision,
          employee: employee,
          shift: shift,
          templateId: templateId,
          shiftRuleKind: ruleKind,
        );
      }
    }

    final unknownDecisionIds = decisions.keys
        .where((id) => !assignmentReviews.containsKey(id))
        .toList(growable: false);
    if (unknownDecisionIds.isNotEmpty) {
      throw GridRosterCanonicalConversionException(
        'Decisions contain unknown source assignment ids: '
        '${unknownDecisionIds.join(', ')}.',
      );
    }

    final months = <String, ScheduleMonth>{
      for (final month in targetSchedule.months)
        _monthKey(month.month): month,
    };
    var included = 0;
    var excluded = 0;
    final provenanceAssignments = <GridRosterAssignmentProvenance>[];

    for (final reviewed in assignmentReviews.values) {
      final decision = reviewed.decision;
      final source = reviewed.source;
      if (decision.include) {
        final employee = reviewed.employee!;
        final shift = reviewed.shift!;
        final date = DateTime(source.date.year, source.date.month, source.date.day);
        final monthKey = _monthKey(date);
        final month = months[monthKey] ?? ScheduleMonth.empty(date);
        final day = month.day(date);
        if (day == null) {
          throw GridRosterCanonicalConversionException(
            'Target Schedule has no day for ${date.toIso8601String()}.',
          );
        }
        final duplicate = day.assignments.any(
          (assignment) =>
              assignment.employee.id == employee.id &&
              assignment.shift.id == shift.id,
        );
        if (duplicate) {
          throw GridRosterCanonicalConversionException(
            'Assignment collision on ${date.toIso8601String()} for '
            'employee ${employee.id} and shift ${shift.id}.',
          );
        }
        final updatedDay = day.copyWith(
          assignments: [
            ...day.assignments,
            ShiftAssignment(
              employee: employee,
              shift: shift,
              location: reviewed.templateId == null
                  ? null
                  : templateById[reviewed.templateId]?.location,
            ),
          ],
        );
        months[monthKey] = month.replaceDay(updatedDay);
        included++;
      } else {
        excluded++;
      }

      final ocrMapping = ocrCellMappings[reviewed.sourceId];
      final shiftCellBounds = ocrMapping?.shiftCellBounds;
      final imageProvenance = session.imageProvenance;
      final originalImageBounds = shiftCellBounds != null &&
              imageProvenance?.hasOriginalImageTransform == true
          ? imageProvenance!.mapCroppedBoundsToOriginalImage(shiftCellBounds)
          : null;
      final pdfPageBounds = shiftCellBounds != null &&
              source.sourceLocation?.pageIndex != null
          ? shiftCellBounds
          : null;
      provenanceAssignments.add(
        GridRosterAssignmentProvenance(
          sourceAssignmentId: reviewed.sourceId,
          sectionId: reviewed.sectionId,
          sourceCellReference: source.sourceLocation?.reference ?? source.sourceCell,
          sourcePageIndex: source.sourceLocation?.pageIndex,
          sourceLocationKind: originalImageBounds != null
              ? RosterSourceLocationKind.imageBoundingBox
              : pdfPageBounds != null
                  ? RosterSourceLocationKind.pdfTextGeometry
                  : source.sourceLocation?.kind ??
                    (ocrMapping == null
                        ? null
                        : RosterSourceLocationKind.ocrTextSequence),
          // Assignment-level sourceBounds always uses original-image
          // coordinates. The detailed OCR mapping retains crop coordinates
          // and its coordinateSpace for exact reviewer evidence.
          sourceBounds: originalImageBounds ??
              pdfPageBounds ??
              source.sourceLocation?.bounds,
          assignmentDate: DateTime(
            source.date.year,
            source.date.month,
            source.date.day,
          ),
          canonicalEmployeeId: decision.include
              ? reviewed.employee!.id
              : reviewed.employee?.id,
          shiftTemplateId: reviewed.templateId,
          reviewDecision: decision.include
              ? GridRosterReviewDecision.include
              : GridRosterReviewDecision.exclude,
          shiftRuleKind: reviewed.shiftRuleKind,
          reviewerId: decision.reviewerId,
          reviewedAtUtc: decision.reviewedAtUtc.toUtc(),
          ocrCellMapping: ocrMapping,
        ),
      );
    }

    final includedSourceIds = assignmentReviews.values
        .where((item) => item.decision.include)
        .map((item) => item.sourceId)
        .toSet();
    if (ocrLayoutReview != null && sectionOcrLayoutReviews.isNotEmpty) {
      throw const GridRosterCanonicalConversionException(
        'Global and section-scoped OCR layout reviews cannot be mixed.',
      );
    }
    final observations = {
      for (final item in session.sourceObservations) item.id: item,
    };
    if (ocrLayoutReview != null) {
      _validateOcrLayoutReview(
        review: ocrLayoutReview,
        observations: session.sourceObservations,
        sourceFingerprint: session.sourceFingerprint,
      );
    }
    final knownSectionIds = provenanceSections.map((section) => section.sectionId).toSet();
    final observationSectionOwners = <String, String>{};
    for (final entry in sectionOcrLayoutReviews.entries) {
      if (!knownSectionIds.contains(entry.key)) {
        throw GridRosterCanonicalConversionException(
          'OCR layout review references unknown section ${entry.key}.',
        );
      }
      for (final observationId in entry.value.sourceObservationIds) {
        final existingOwner = observationSectionOwners[observationId];
        if (existingOwner != null && existingOwner != entry.key) {
          throw const GridRosterCanonicalConversionException(
            'An OCR observation cannot be owned by more than one Section layout.',
          );
        }
        observationSectionOwners[observationId] = entry.key;
      }
      final scopedObservations = entry.value.sourceObservationIds
          .map((id) => observations[id])
          .whereType<RosterSourceObservation>()
          .toList(growable: false);
      if (scopedObservations.length != entry.value.sourceObservationIds.length) {
        throw const GridRosterCanonicalConversionException(
          'Section OCR layout review references unknown source observations.',
        );
      }
      _validateOcrLayoutReview(
        review: entry.value,
        observations: scopedObservations,
        sourceFingerprint: session.sourceFingerprint,
      );
    }
    if ((session.imageProvenance != null || session.sourceObservations.isNotEmpty) &&
        includedSourceIds.isNotEmpty) {
      if (session.sourceObservations.isEmpty ||
          (ocrLayoutReview == null && sectionOcrLayoutReviews.isEmpty)) {
        throw const GridRosterCanonicalConversionException(
          'OCR assignments require retained source geometry and a confirmed context/section layout before Schedule conversion.',
        );
      }
      if (!ocrCellMappings.keys.toSet().containsAll(includedSourceIds) ||
          ocrCellMappings.keys.any((id) => !includedSourceIds.contains(id))) {
        throw const GridRosterCanonicalConversionException(
          'Every included OCR assignment must have exactly one reviewer-confirmed date, employee and shift evidence mapping.',
        );
      }
      for (final entry in ocrCellMappings.entries) {
        final mapping = entry.value;
        final reviewed = assignmentReviews[entry.key]!;
        final layout = sectionOcrLayoutReviews[reviewed.sectionId] ?? ocrLayoutReview;
        final selected = [
          ...mapping.dateObservationIds,
          ...mapping.employeeObservationIds,
          ...mapping.shiftObservationIds,
        ];
        bool containsEvidence(
          RosterSourceBounds? cellBounds,
          List<String> observationIds,
        ) => cellBounds != null && observationIds.every((id) {
          final bounds = observations[id]?.bounds;
          return bounds != null &&
              bounds.left >= cellBounds.left &&
              bounds.top >= cellBounds.top &&
              bounds.right <= cellBounds.right &&
              bounds.bottom <= cellBounds.bottom;
        });
        final requiresSemanticCellBounds =
            session.imageProvenance != null ||
            reviewed.source.sourceLocation?.pageIndex != null;
        final semanticCellsConfirmed =
            !requiresSemanticCellBounds ||
            (containsEvidence(mapping.dateCellBounds, mapping.dateObservationIds) &&
                containsEvidence(
                  mapping.employeeCellBounds,
                  mapping.employeeObservationIds,
                ) &&
                containsEvidence(
                  mapping.shiftCellBounds,
                  mapping.shiftObservationIds,
                ));
        if (layout == null ||
            mapping.sourceAssignmentId != entry.key ||
            mapping.sourceFingerprint != session.sourceFingerprint ||
            mapping.coordinateSpace != layout.coordinateSpace ||
            selected.any((id) => !observations.containsKey(id)) ||
            selected.any((id) => !layout.sourceObservationIds.contains(id)) ||
            selected.any((id) => observations[id]!.coordinateSpace != mapping.coordinateSpace) ||
            (requiresSemanticCellBounds && !semanticCellsConfirmed)) {
          throw const GridRosterCanonicalConversionException(
            'OCR cell mapping is stale, outside its confirmed section layout, or its reviewer-drawn date/person/shift cell bounds do not contain the selected observations.',
          );
        }
        _validateOcrSemanticEvidence(
          source: reviewed.source,
          mapping: mapping,
          observations: observations,
        );
      }
    } else if (ocrCellMappings.isNotEmpty) {
      throw const GridRosterCanonicalConversionException(
        'OCR cell mappings cannot be applied to a non-image import or excluded assignment.',
      );
    }

    final observationIdsBySection = <String, Set<String>>{};
    for (final entry in ocrCellMappings.entries) {
      final reviewed = assignmentReviews[entry.key];
      if (reviewed == null || !reviewed.decision.include) {
        throw const GridRosterCanonicalConversionException(
          'OCR evidence can only be attached to an included source assignment.',
        );
      }
      final mapping = entry.value;
      observationIdsBySection.putIfAbsent(reviewed.sectionId, () => <String>{})
        ..addAll(mapping.dateObservationIds)
        ..addAll(mapping.employeeObservationIds)
        ..addAll(mapping.shiftObservationIds);
    }
    for (var index = 0; index < provenanceSections.length; index++) {
      final section = provenanceSections[index];
      final ids = observationIdsBySection[section.sectionId]?.toList() ?? <String>[];
      ids.sort();
      provenanceSections[index] = GridRosterProvenanceSection(
        sectionId: section.sectionId,
        title: section.title,
        readinessCode: section.readinessCode,
        startDate: section.startDate,
        endDate: section.endDate,
        sourceSpreadsheetId: section.sourceSpreadsheetId,
        sourceSheetId: section.sourceSheetId,
        sourceSheetTitle: section.sourceSheetTitle,
        sourcePageIndex: section.sourcePageIndex,
        sourcePageFingerprint: section.sourcePageFingerprint,
        sourceRegionId: section.sourceRegionId,
        sourceRegionStartRow: section.sourceRegionStartRow,
        sourceRegionEndRow: section.sourceRegionEndRow,
        sourceRegionStartColumn: section.sourceRegionStartColumn,
        sourceRegionEndColumn: section.sourceRegionEndColumn,
        reasonCodes: section.reasonCodes,
        ocrObservationIds: ids,
      );
    }

    final resultSchedule = targetSchedule.copyWith(
      months: months.values.toList()
        ..sort((left, right) => left.month.compareTo(right.month)),
    );
    if (ocrLayoutReview != null) {
      if (session.sourceObservations.isEmpty) {
        throw const GridRosterCanonicalConversionException(
          'OCR layout review requires retained source observations.',
        );
      }
      final sourceIds = session.sourceObservations.map((item) => item.id).toSet();
      final candidate = RosterOcrLayoutCandidate.buildFromSourceObservations(
        session.sourceObservations,
      );
      final across = ocrLayoutReview.orientation ==
          GridRosterOcrLayoutOrientation.datesAcrossColumns;
      final dateAxisCount =
          across ? candidate.rows.length : candidate.columns.length;
      final employeeAxisCount =
          across ? candidate.columns.length : candidate.rows.length;
      final hasDateAxisEvidence = ocrLayoutReview.dateHeaderIndices.every(
        (headerIndex) => candidate.slots.any(
          (slot) => across
              ? slot.rowIndex == headerIndex
              : slot.alignmentBandIndex == headerIndex,
        ),
      );
      final hasEmployeeAxisEvidence = ocrLayoutReview.employeeHeaderIndices.every(
        (headerIndex) => candidate.slots.any(
          (slot) => across
              ? slot.alignmentBandIndex == headerIndex
              : slot.rowIndex == headerIndex,
        ),
      );
      if (ocrLayoutReview.sourceFingerprint != session.sourceFingerprint ||
          ocrLayoutReview.sourceObservationIds.toSet().difference(sourceIds).isNotEmpty ||
          ocrLayoutReview.sourceObservationIds.length != sourceIds.length ||
          ocrLayoutReview.coordinateSpace != session.sourceObservations.first.coordinateSpace ||
          ocrLayoutReview.dateHeaderIndices.any((index) => index >= dateAxisCount) ||
          ocrLayoutReview.employeeHeaderIndices.any((index) => index >= employeeAxisCount) ||
          !hasDateAxisEvidence ||
          !hasEmployeeAxisEvidence ||
          !candidate.hasTwoDimensionalEvidence) {
        throw const GridRosterCanonicalConversionException(
          'OCR layout review does not match the current source evidence or selected axes.',
        );
      }
    }
    final provenance = GridRosterImportProvenance(
      importRunId: importRunId,
      sourceFingerprint: session.sourceFingerprint,
      parserVersion: parserVersion,
      createdAtUtc: createdAtUtc.toUtc(),
      targetScheduleId: targetSchedule.id,
      targetScheduleRevision: session.targetScheduleRevision,
      lifecycle: GridRosterImportLifecycle.prepared,
      sourceRevisionId: sourceRevisionId,
      imageProvenance: session.imageProvenance,
      ocrLayoutReview: ocrLayoutReview,
      sectionOcrLayoutReviews: [
        for (final entry in sectionOcrLayoutReviews.entries)
          GridRosterSectionOcrLayoutReview(
            sectionId: entry.key,
            layoutReview: entry.value,
          ),
      ],
      regionCandidates: [
        for (final region in session.regionCandidates)
          GridRosterProvenanceRegionCandidate(
            regionId: region.id,
            sheetId: region.sheetId,
            sheetTitle: region.sheetTitle,
            startRow: region.startRow,
            endRow: region.endRow,
            startColumn: region.startColumn,
            endColumn: region.endColumn,
            blankRowGaps: region.blankRowGaps,
            blankColumnGaps: region.blankColumnGaps,
            evidence: region.evidence,
          ),
      ],
      sections: provenanceSections,
      assignments: provenanceAssignments,
      diagnostics: diagnostics,
      sourceObservations: session.sourceObservations,
    );

    return GridRosterCanonicalConversionResult(
      schedule: resultSchedule,
      preparedProvenance: provenance,
      includedAssignmentCount: included,
      excludedAssignmentCount: excluded,
    );
  }

  void _validateOcrLayoutReview({
    required GridRosterOcrLayoutReview review,
    required List<RosterSourceObservation> observations,
    required String sourceFingerprint,
  }) {
    if (observations.isEmpty) {
      throw const GridRosterCanonicalConversionException(
        'OCR layout review requires retained source observations.',
      );
    }
    final sourceIds = observations.map((item) => item.id).toSet();
    final candidate = RosterOcrLayoutCandidate.buildFromSourceObservations(
      observations,
    );
    final across = review.orientation == GridRosterOcrLayoutOrientation.datesAcrossColumns;
    final dateAxisCount = across ? candidate.rows.length : candidate.columns.length;
    final employeeAxisCount = across ? candidate.columns.length : candidate.rows.length;
    final hasDateAxisEvidence = review.dateHeaderIndices.every(
      (headerIndex) => candidate.slots.any(
        (slot) => across
            ? slot.rowIndex == headerIndex
            : slot.alignmentBandIndex == headerIndex,
      ),
    );
    final hasEmployeeAxisEvidence = review.employeeHeaderIndices.every(
      (headerIndex) => candidate.slots.any(
        (slot) => across
            ? slot.alignmentBandIndex == headerIndex
            : slot.rowIndex == headerIndex,
      ),
    );
    if (review.sourceFingerprint != sourceFingerprint ||
        review.sourceObservationIds.toSet().difference(sourceIds).isNotEmpty ||
        review.sourceObservationIds.length != sourceIds.length ||
        observations.any((item) => item.coordinateSpace != review.coordinateSpace) ||
        review.dateHeaderIndices.any((index) => index >= dateAxisCount) ||
        review.employeeHeaderIndices.any((index) => index >= employeeAxisCount) ||
        !hasDateAxisEvidence ||
        !hasEmployeeAxisEvidence ||
        !candidate.hasTwoDimensionalEvidence) {
      throw const GridRosterCanonicalConversionException(
        'OCR layout review does not match its current source region or selected axes.',
      );
    }
  }

  static String assignmentId(
    String sourceFingerprint,
    MonthlyRosterAssignment sourceAssignment,
  ) {
    _requireText(sourceFingerprint, 'sourceFingerprint');
    final sectionTitle = sourceAssignment.sectionTitle;
    final sourceCell = sourceAssignment.sourceCell;
    final spreadsheetId = sourceAssignment.spreadsheetId;
    final sheetId = sourceAssignment.sheetId;
    return '$sourceFingerprint|$sectionTitle|${spreadsheetId ?? ''}|'
        '${sheetId ?? ''}|${sourceCell.toUpperCase()}';
  }


  String? _sourceSpreadsheetIdForSection(MonthlyRosterSection section) {
    final spreadsheetIds = section.assignments
        .map((assignment) => assignment.spreadsheetId?.trim())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    if (spreadsheetIds.length > 1) {
      throw ArgumentError(
        'A source section cannot contain assignments from multiple spreadsheets.',
      );
    }
    return spreadsheetIds.isEmpty ? null : spreadsheetIds.single;
  }

  static String sectionIdFor(String fingerprint, MonthlyRosterSection section) {
    _requireText(fingerprint, 'sourceFingerprint');
    return '$fingerprint|section|${section.sourceSpreadsheetId ?? ''}|'
        '${section.sourceSheetId ?? ''}|${section.sourceSheetTitle ?? ''}|'
        '${section.sourceRegionId ?? ''}|${section.headerRowIndex}|${section.title}';
  }

  void _validateOcrSemanticEvidence({
    required MonthlyRosterAssignment source,
    required GridRosterOcrCellMapping mapping,
    required Map<String, RosterSourceObservation> observations,
  }) {
    String selectedText(List<String> ids, {required String separator}) {
      final selected = ids.map((id) => observations[id]!).toList()
        ..sort((left, right) {
          final vertical = left.bounds.top.compareTo(right.bounds.top);
          return vertical != 0
              ? vertical
              : left.bounds.left.compareTo(right.bounds.left);
        });
      if (selected.any(
        (item) => item.textRedacted || item.text.trim().isEmpty,
      )) {
        throw const GridRosterCanonicalConversionException(
          'OCR semantic evidence is redacted or has no readable source text.',
        );
      }
      return selected.map((item) => item.text.trim()).join(separator);
    }

    final rawDateEvidence = selectedText(
      mapping.dateObservationIds,
      separator: '',
    );
    final observedDate = _parseOcrSemanticDate(rawDateEvidence);
    final expectedDate = DateTime(
      source.date.year,
      source.date.month,
      source.date.day,
    );
    final fullDateMatches = observedDate != null &&
        observedDate.year == expectedDate.year &&
        observedDate.month == expectedDate.month &&
        observedDate.day == expectedDate.day;
    if (!fullDateMatches &&
        !_matchesShortYearOcrDate(rawDateEvidence, expectedDate)) {
      throw const GridRosterCanonicalConversionException(
        'Selected OCR date evidence does not match the parsed source assignment date.',
      );
    }

    final observedEmployee = _normalizePersonLabel(
      selectedText(mapping.employeeObservationIds, separator: ' '),
    );
    if (observedEmployee != _normalizePersonLabel(source.workerName)) {
      throw const GridRosterCanonicalConversionException(
        'Selected OCR employee evidence does not match the parsed source assignment name.',
      );
    }

    final observedShift = _normalizeShiftLabel(
      selectedText(mapping.shiftObservationIds, separator: ' '),
    );
    if (observedShift != _normalizeShiftLabel(source.rowLabel)) {
      throw const GridRosterCanonicalConversionException(
        'Selected OCR shift evidence does not match the original source shift label.',
      );
    }
  }

  /// Accepts two-digit years only when they agree with the already-parsed
  /// source assignment year (Gregorian or Buddhist suffix). This validates
  /// source evidence; it never chooses a century independently.
  bool _matchesShortYearOcrDate(String raw, DateTime expectedDate) {
    const thaiDigits = '๐๑๒๓๔๕๖๗๘๙';
    final value = raw
        .replaceAll(RegExp(r'\s+'), '')
        .split('')
        .map((character) {
          final digit = thaiDigits.indexOf(character);
          return digit < 0 ? character : '$digit';
        })
        .join();
    final dayFirst = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2})$')
        .firstMatch(value);
    final yearFirst = RegExp(r'^(\d{2})[-/.](\d{1,2})[-/.](\d{1,2})$')
        .firstMatch(value);
    final expectedGregorianSuffix = expectedDate.year % 100;
    final expectedBuddhistSuffix = (expectedDate.year + 543) % 100;
    bool yearMatches(String rawYear) {
      final year = int.tryParse(rawYear);
      return year != null &&
          (year == expectedGregorianSuffix ||
              year == expectedBuddhistSuffix);
    }

    final matchesDayFirst = dayFirst != null &&
        int.parse(dayFirst.group(1)!) == expectedDate.day &&
        int.parse(dayFirst.group(2)!) == expectedDate.month &&
        yearMatches(dayFirst.group(3)!);
    final matchesYearFirst = yearFirst != null &&
        yearMatches(yearFirst.group(1)!) &&
        int.parse(yearFirst.group(2)!) == expectedDate.month &&
        int.parse(yearFirst.group(3)!) == expectedDate.day;
    return matchesDayFirst || matchesYearFirst;
  }

  DateTime? _parseOcrSemanticDate(String raw) {
    const thaiDigits = '๐๑๒๓๔๕๖๗๘๙';
    final value = raw
        .replaceAll(RegExp(r'\s+'), '')
        .split('')
        .map((character) {
          final digit = thaiDigits.indexOf(character);
          return digit < 0 ? character : '$digit';
        })
        .join();

    final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$')
        .firstMatch(value);
    final local = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$')
        .firstMatch(value);
    if (iso == null && local == null) return null;

    final match = iso ?? local!;
    var year = int.parse(iso != null ? match.group(1)! : match.group(3)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(iso != null ? match.group(3)! : match.group(1)!);
    if (year >= 2400) year -= 543;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  String _normalizePersonLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  static String _normalizeShiftLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();

  static String _builtInShiftId(String code, Duration start, Duration end) =>
      'grid_builtin_${code}_${start.inMinutes}_${end.inMinutes}';

  static String _monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  static void _validateTargetSchedule(Schedule schedule) {
    final monthKeys = <String>{};
    for (final month in schedule.months) {
      if (!monthKeys.add(_monthKey(month.month))) {
        throw const GridRosterCanonicalConversionException(
          'Target Schedule contains duplicate months.',
        );
      }
      final dayKeys = <String>{};
      for (final day in month.days) {
        final key = '${day.date.year}-${day.date.month}-${day.date.day}';
        if (day.date.year != month.month.year ||
            day.date.month != month.month.month ||
            !dayKeys.add(key)) {
          throw const GridRosterCanonicalConversionException(
            'Target Schedule contains an invalid or duplicate day.',
          );
        }
      }
    }
  }

  static void _ensureCompatibleShiftType(Schedule target, ShiftType shift) {
    for (final month in target.months) {
      for (final day in month.days) {
        for (final assignment in day.assignments) {
          if (assignment.shift.id != shift.id) continue;
          final existing = assignment.shift;
          if (existing.code != shift.code ||
              existing.name != shift.name ||
              existing.color != shift.color ||
              existing.startTime != shift.startTime ||
              existing.endTime != shift.endTime ||
              existing.workingHours != shift.workingHours) {
            throw GridRosterCanonicalConversionException(
              'Shift type id ${shift.id} conflicts with existing canonical data.',
            );
          }
        }
      }
    }
  }

  static void _requireText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
  }
}

class _ReviewedAssignment {
  const _ReviewedAssignment({
    required this.sectionId,
    required this.sourceId,
    required this.source,
    required this.decision,
    required this.employee,
    required this.shift,
    required this.templateId,
    required this.shiftRuleKind,
  });

  final String sectionId;
  final String sourceId;
  final MonthlyRosterAssignment source;
  final GridRosterAssignmentDecision decision;
  final Employee? employee;
  final ShiftType? shift;
  final String? templateId;
  final GridRosterShiftRuleKind shiftRuleKind;
}
)
        .firstMatch(value);
    final yearFirst = RegExp(r'^(\\d{2})[-/.](\\d{1,2})[-/.](\\d{1,2})
    const thaiDigits = '๐๑๒๓๔๕๖๗๘๙';
    final value = raw
        .replaceAll(RegExp(r'\s+'), '')
        .split('')
        .map((character) {
      final digit = thaiDigits.indexOf(character);
      return digit < 0 ? character : '$digit';
    }).join();

    final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$')
        .firstMatch(value);
    final local = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$')
        .firstMatch(value);
    if (iso == null && local == null) return null;

    final match = iso ?? local!;
    var year = int.parse(iso != null ? match.group(1)! : match.group(3)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(iso != null ? match.group(3)! : match.group(1)!);
    if (year >= 2400) year -= 543;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  String _normalizePersonLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  static String _normalizeShiftLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();

  static String _builtInShiftId(String code, Duration start, Duration end) =>
      'grid_builtin_${code}_${start.inMinutes}_${end.inMinutes}';

  static String _monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  static void _validateTargetSchedule(Schedule schedule) {
    final monthKeys = <String>{};
    for (final month in schedule.months) {
      if (!monthKeys.add(_monthKey(month.month))) {
        throw const GridRosterCanonicalConversionException(
          'Target Schedule contains duplicate months.',
        );
      }
      final dayKeys = <String>{};
      for (final day in month.days) {
        final key = '${day.date.year}-${day.date.month}-${day.date.day}';
        if (day.date.year != month.month.year ||
            day.date.month != month.month.month ||
            !dayKeys.add(key)) {
          throw const GridRosterCanonicalConversionException(
            'Target Schedule contains an invalid or duplicate day.',
          );
        }
      }
    }
  }

  static void _ensureCompatibleShiftType(Schedule target, ShiftType shift) {
    for (final month in target.months) {
      for (final day in month.days) {
        for (final assignment in day.assignments) {
          if (assignment.shift.id != shift.id) continue;
          final existing = assignment.shift;
          if (existing.code != shift.code ||
              existing.name != shift.name ||
              existing.color != shift.color ||
              existing.startTime != shift.startTime ||
              existing.endTime != shift.endTime ||
              existing.workingHours != shift.workingHours) {
            throw GridRosterCanonicalConversionException(
              'Shift type id ${shift.id} conflicts with existing canonical data.',
            );
          }
        }
      }
    }
  }

  static void _requireText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
  }
}

class _ReviewedAssignment {
  const _ReviewedAssignment({
    required this.sectionId,
    required this.sourceId,
    required this.source,
    required this.decision,
    required this.employee,
    required this.shift,
    required this.templateId,
    required this.shiftRuleKind,
  });

  final String sectionId;
  final String sourceId;
  final MonthlyRosterAssignment source;
  final GridRosterAssignmentDecision decision;
  final Employee? employee;
  final ShiftType? shift;
  final String? templateId;
  final GridRosterShiftRuleKind shiftRuleKind;
}
)
        .firstMatch(value);
    final expectedGregorianSuffix = expectedDate.year % 100;
    final expectedBuddhistSuffix = (expectedDate.year + 543) % 100;
    bool yearMatches(String rawYear) {
      final year = int.tryParse(rawYear);
      return year != null &&
          (year == expectedGregorianSuffix ||
              year == expectedBuddhistSuffix);
    }

    final matchesDayFirst = dayFirst != null &&
        int.parse(dayFirst.group(1)!) == expectedDate.day &&
        int.parse(dayFirst.group(2)!) == expectedDate.month &&
        yearMatches(dayFirst.group(3)!);
    final matchesYearFirst = yearFirst != null &&
        yearMatches(yearFirst.group(1)!) &&
        int.parse(yearFirst.group(2)!) == expectedDate.month &&
        int.parse(yearFirst.group(3)!) == expectedDate.day;
    return matchesDayFirst || matchesYearFirst;
  }

  DateTime? _parseOcrSemanticDate(String raw) {
    const thaiDigits = '๐๑๒๓๔๕๖๗๘๙';
    final value = raw
        .replaceAll(RegExp(r'\s+'), '')
        .split('')
        .map((character) {
      final digit = thaiDigits.indexOf(character);
      return digit < 0 ? character : '$digit';
    }).join();

    final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$')
        .firstMatch(value);
    final local = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$')
        .firstMatch(value);
    if (iso == null && local == null) return null;

    final match = iso ?? local!;
    var year = int.parse(iso != null ? match.group(1)! : match.group(3)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(iso != null ? match.group(3)! : match.group(1)!);
    if (year >= 2400) year -= 543;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  String _normalizePersonLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  static String _normalizeShiftLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();

  static String _builtInShiftId(String code, Duration start, Duration end) =>
      'grid_builtin_${code}_${start.inMinutes}_${end.inMinutes}';

  static String _monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  static void _validateTargetSchedule(Schedule schedule) {
    final monthKeys = <String>{};
    for (final month in schedule.months) {
      if (!monthKeys.add(_monthKey(month.month))) {
        throw const GridRosterCanonicalConversionException(
          'Target Schedule contains duplicate months.',
        );
      }
      final dayKeys = <String>{};
      for (final day in month.days) {
        final key = '${day.date.year}-${day.date.month}-${day.date.day}';
        if (day.date.year != month.month.year ||
            day.date.month != month.month.month ||
            !dayKeys.add(key)) {
          throw const GridRosterCanonicalConversionException(
            'Target Schedule contains an invalid or duplicate day.',
          );
        }
      }
    }
  }

  static void _ensureCompatibleShiftType(Schedule target, ShiftType shift) {
    for (final month in target.months) {
      for (final day in month.days) {
        for (final assignment in day.assignments) {
          if (assignment.shift.id != shift.id) continue;
          final existing = assignment.shift;
          if (existing.code != shift.code ||
              existing.name != shift.name ||
              existing.color != shift.color ||
              existing.startTime != shift.startTime ||
              existing.endTime != shift.endTime ||
              existing.workingHours != shift.workingHours) {
            throw GridRosterCanonicalConversionException(
              'Shift type id ${shift.id} conflicts with existing canonical data.',
            );
          }
        }
      }
    }
  }

  static void _requireText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
  }
}

class _ReviewedAssignment {
  const _ReviewedAssignment({
    required this.sectionId,
    required this.sourceId,
    required this.source,
    required this.decision,
    required this.employee,
    required this.shift,
    required this.templateId,
    required this.shiftRuleKind,
  });

  final String sectionId;
  final String sourceId;
  final MonthlyRosterAssignment source;
  final GridRosterAssignmentDecision decision;
  final Employee? employee;
  final ShiftType? shift;
  final String? templateId;
  final GridRosterShiftRuleKind shiftRuleKind;
}

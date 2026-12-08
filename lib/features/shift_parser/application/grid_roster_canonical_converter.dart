import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../domain/entities/employee.dart';
import '../../../domain/entities/schedule.dart';
import '../../../domain/entities/shift_template.dart';
import '../../../domain/entities/shift_type.dart';
import '../../excel_import/application/roster_ocr_layout_candidate.dart';
import '../../excel_import/application/roster_ocr_result.dart';
import '../domain/grid_roster_import_provenance.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/roster_source_location.dart';
import 'grid_roster_review_session.dart';

class GridRosterAssignmentDecision {
  const GridRosterAssignmentDecision({
    required this.include,
    this.employeeId,
    this.shiftTemplateId,
    required this.reviewerId,
    required this.reviewedAtUtc,
  });

  final bool include;
  final String? employeeId;
  final String? shiftTemplateId;
  final String reviewerId;
  final DateTime reviewedAtUtc;
}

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

  GridRosterImportProvenance committedProvenance({
    required String acceptedScheduleFingerprint,
  }) {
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
    final sectionIds = <String, String>{};
    final provenanceSections = <GridRosterProvenanceSection>[];
    final diagnostics = <GridRosterProvenanceDiagnostic>[];

    for (final sectionReview in session.sections) {
      final section = sectionReview.assessment.section;
      final sectionId = _sectionId(session.sourceFingerprint, section);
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
      for (final diagnostic in section.dateAnomalies) {
        diagnostics.add(
          GridRosterProvenanceDiagnostic(
            code: diagnostic.code.name,
            severity: GridRosterDiagnosticSeverity.blocking,
            sectionId: sectionId,
            details: {
              'sourceCell': diagnostic.sourceCell,
              if (diagnostic.rawValue != null) 'rawValue': diagnostic.rawValue!,
            },
          ),
        );
      }

      for (final assignment in sectionReview.assignments) {
        final sourceId = assignmentId(session.sourceFingerprint, assignment.source);
        if (assignmentReviews.containsKey(sourceId)) {
          throw const GridRosterCanonicalConversionException(
            'Duplicate source assignment identity.',
          );
        }
        final decision = decisions[sourceId];
        if (decision == null) {
          throw GridRosterCanonicalConversionException(
            'Missing explicit review decision for source assignment $sourceId.',
          );
        }
        if (assignment.sectionBlocked && decision.include) {
          throw const GridRosterCanonicalConversionException(
            'A blocked source section cannot contribute Schedule assignments.',
          );
        }
        _requireText(decision.reviewerId, 'reviewerId');
        final employee = decision.include
            ? employeeById[decision.employeeId]
            : decision.employeeId == null
                ? null
                : employeeById[decision.employeeId];
        if (decision.include && employee == null) {
          throw GridRosterCanonicalConversionException(
            'Included assignment $sourceId requires an active canonical employee.',
          );
        }
        if (decision.include && assignment.identity.isAmbiguous) {
          throw GridRosterCanonicalConversionException(
            'Ambiguous employee identity for source assignment $sourceId must be resolved before inclusion.',
          );
        }
        final template = decision.shiftTemplateId == null
            ? null
            : templateById[decision.shiftTemplateId];
        if (decision.shiftTemplateId != null && template == null) {
          throw GridRosterCanonicalConversionException(
            'Selected shift template is missing or inactive for source assignment $sourceId.',
          );
        }
        final resolvedShift = template?.toShiftType() ??
            (assignment.shiftRule.isResolved
                ? assignment.shiftRule.shift
                : null);
        if (decision.include && resolvedShift == null) {
          throw GridRosterCanonicalConversionException(
            'Included assignment $sourceId requires a resolved shift rule.',
          );
        }
        if (decision.include) {
          _ensureCompatibleShiftType(targetSchedule, resolvedShift!);
        }
        assignmentReviews[sourceId] = _ReviewedAssignment(
          sectionId: sectionId,
          sourceId: sourceId,
          source: assignment.source,
          decision: decision,
          employee: employee,
          shift: resolvedShift,
          templateId: template?.id,
          shiftRuleKind: template != null
              ? GridRosterShiftRuleKind.configuredTemplate
              : assignment.shiftRule.isResolved
                  ? GridRosterShiftRuleKind.builtInRule
                  : GridRosterShiftRuleKind.unresolved,
        );
      }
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
      if (decision.include) {
        included++;
        final date = reviewed.source.date;
        final key = _monthKey(date);
        final month = months.putIfAbsent(
          key,
          () => ScheduleMonth(month: DateTime(date.year, date.month), days: const []),
        );
        final dayIndex = month.days.indexWhere((day) =>
            day.date.year == date.year &&
            day.date.month == date.month &&
            day.date.day == date.day);
        final days = [...month.days];
        final existingDay = dayIndex < 0
            ? ScheduleDay(date: DateTime(date.year, date.month, date.day))
            : days.removeAt(dayIndex);
        if (existingDay.assignments.any((item) => item.employee.id == reviewed.employee!.id)) {
          throw GridRosterCanonicalConversionException(
            'Schedule collision: employee ${reviewed.employee!.id} already has an assignment on $date.',
          );
        }
        final updatedDay = existingDay.copyWith(
          assignments: [
            ...existingDay.assignments,
            ShiftAssignment(
              employee: reviewed.employee!,
              shift: reviewed.shift!,
            ),
          ],
        );
        days.add(updatedDay);
        days.sort((left, right) => left.date.compareTo(right.date));
        months[key] = month.copyWith(days: days);
      } else {
        excluded++;
      }
      provenanceAssignments.add(
        GridRosterAssignmentProvenance(
          sourceAssignmentId: reviewed.sourceId,
          sectionId: reviewed.sectionId,
          sourceCellReference: reviewed.source.sourceCell,
          sourceLocationKind: reviewed.source.sourceLocationKind,
          sourceBounds: reviewed.source.sourceBounds,
          assignmentDate: reviewed.source.date,
          canonicalEmployeeId: reviewed.employee?.id,
          shiftTemplateId: reviewed.templateId,
          reviewDecision: decision.include
              ? GridRosterReviewDecision.include
              : GridRosterReviewDecision.exclude,
          shiftRuleKind: reviewed.shiftRuleKind,
          reviewerId: decision.reviewerId,
          reviewedAtUtc: decision.reviewedAtUtc.toUtc(),
          ocrCellMapping: ocrCellMappings[reviewed.sourceId],
        ),
      );
    }

    final includedSourceIds = assignmentReviews.values
        .where((item) => item.decision.include)
        .map((item) => item.sourceId)
        .toSet();
    if ((session.imageProvenance != null || session.sourceObservations.isNotEmpty) &&
        includedSourceIds.isNotEmpty) {
      if (session.sourceObservations.isEmpty || ocrLayoutReview == null) {
        throw const GridRosterCanonicalConversionException(
          'Image-based assignments require retained OCR geometry and a confirmed layout before Schedule conversion.',
        );
      }
      if (!ocrCellMappings.keys.toSet().containsAll(includedSourceIds) ||
          ocrCellMappings.keys.any((id) => !includedSourceIds.contains(id))) {
        throw const GridRosterCanonicalConversionException(
          'Every included OCR assignment must have exactly one reviewer-confirmed date, employee and shift evidence mapping.',
        );
      }
      final observations = {
        for (final item in session.sourceObservations) item.id: item,
      };
      for (final entry in ocrCellMappings.entries) {
        final mapping = entry.value;
        final selected = [
          ...mapping.dateObservationIds,
          ...mapping.employeeObservationIds,
          ...mapping.shiftObservationIds,
        ];
        if (mapping.sourceAssignmentId != entry.key ||
            mapping.sourceFingerprint != session.sourceFingerprint ||
            mapping.coordinateSpace != ocrLayoutReview.coordinateSpace ||
            selected.any((id) => !observations.containsKey(id)) ||
            selected.any((id) => observations[id]!.coordinateSpace != mapping.coordinateSpace)) {
          throw const GridRosterCanonicalConversionException(
            'OCR cell mapping is stale or references geometry from another coordinate space.',
          );
        }
      }
    } else if (ocrCellMappings.isNotEmpty) {
      throw const GridRosterCanonicalConversionException(
        'OCR cell mappings cannot be applied to a non-image import or excluded assignment.',
      );
    }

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
        reasonCodes: section.reasonCodes,
        ocrObservationIds: ids,
      );
    }

    final resultSchedule = targetSchedule.copyWith(
      months: months.values.toList()
        ..sort((left, right) => left.month.compareTo(right.month)),
    );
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

  static String _sectionId(String fingerprint, MonthlyRosterSection section) =>
      '$fingerprint|section|${section.sourceSpreadsheetId ?? ''}|'
      '${section.sourceSheetId ?? ''}|${section.sourceSheetTitle ?? ''}|'
      '${section.headerRowIndex}|${section.title}';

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

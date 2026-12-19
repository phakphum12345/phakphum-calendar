import '../../../domain/entities/employee.dart';
import '../../../domain/entities/shift_template.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/roster_region_candidate.dart';
import '../domain/grid_roster_section_context.dart';
import '../domain/roster_source_location.dart';
import '../../excel_import/domain/xlsx_embedded_media_asset.dart';
import 'grid_roster_employee_identity_resolver.dart';
import 'monthly_roster_section_parser.dart';
import 'monthly_roster_section_safety.dart';

/// Read-only review data for one source assignment.
class GridRosterAssignmentReview {
  const GridRosterAssignmentReview({
    required this.source,
    required this.identity,
    required this.shiftRule,
    required this.sectionBlocked,
    this.contextId,
    this.context,
  });

  final MonthlyRosterAssignment source;
  final EmployeeIdentityResolution identity;
  final MonthlyRosterShiftRuleResolution shiftRule;
  final bool sectionBlocked;
  final String? contextId;
  final GridRosterSectionContext? context;

  /// A review item is never directly committable.
  bool get canCommit => false;
}

/// Section review preserves the original assessment and every source row.
class GridRosterSectionReview {
  GridRosterSectionReview({
    required this.assessment,
    required List<GridRosterAssignmentReview> assignments,
    this.context,
    this.contextConfigured = false,
  }) : assignments = List.unmodifiable(assignments);

  final MonthlyRosterSectionAssessment assessment;
  final List<GridRosterAssignmentReview> assignments;
  final GridRosterSectionContext? context;
  final bool contextConfigured;
}

/// Immutable, source- and target-bound Grid review snapshot.
///
/// This is not an approval or persistence record. It must be rebuilt when the
/// source fingerprint or target schedule revision changes.
class GridRosterReviewSession {
  GridRosterReviewSession({
    required this.sourceFingerprint,
    required this.targetScheduleId,
    required this.targetScheduleRevision,
    required List<GridRosterSectionReview> sections,
    this.sourceSheetCount = 0,
    List<String> warnings = const [],
    List<MonthlyRosterSheetScanSummary> sheetSummaries = const [],
    List<RosterSourceObservation> sourceObservations = const [],
    List<RosterRegionCandidate> regionCandidates = const [],
    this.imageProvenance,
    List<XlsxEmbeddedMediaAsset> embeddedMediaAssets = const [],
    List<XlsxEmbeddedMediaEvidence> embeddedMediaEvidence = const [],
    this.contextIsolationEnabled = false,
  }) : embeddedMediaAssets = List.unmodifiable(embeddedMediaAssets),
       embeddedMediaEvidence = List.unmodifiable(embeddedMediaEvidence),
       sections = List.unmodifiable(sections),
       warnings = List.unmodifiable(warnings),
       sheetSummaries = List.unmodifiable(sheetSummaries),
       sourceObservations = List.unmodifiable(sourceObservations),
       regionCandidates = List.unmodifiable(regionCandidates);

  final String sourceFingerprint;
  final String targetScheduleId;
  final String targetScheduleRevision;
  final List<GridRosterSectionReview> sections;
  final int sourceSheetCount;
  final List<String> warnings;
  /// Per-worksheet source metadata, including merged-range coordinates.
  final List<MonthlyRosterSheetScanSummary> sheetSummaries;
  /// Provider geometry retained as evidence, not promoted to assignment cells.
  final List<RosterSourceObservation> sourceObservations;
  /// Source-coordinate region hypotheses; none is accepted as a context here.
  final List<RosterRegionCandidate> regionCandidates;
  final RosterImageProvenance? imageProvenance;
  /// Transient media bytes for reviewer inspection; never serialized.
  final List<XlsxEmbeddedMediaAsset> embeddedMediaAssets;
  /// Byte-free media/hash and OCR observation lineage for durable review.
  final List<XlsxEmbeddedMediaEvidence> embeddedMediaEvidence;
  /// True when strict per-section isolation is active, even if none are configured yet.
  final bool contextIsolationEnabled;

  List<GridRosterAssignmentReview> get assignments => [
    for (final section in sections) ...section.assignments,
  ];

  bool get requiresHumanReview => true;

  /// A preview snapshot cannot authorize writes.
  bool get canCommit => false;
}

/// Composes section safety, identity candidates and shift-rule evidence.
///
/// Fingerprints and target revision are supplied by their owning repositories;
/// this builder does not invent them or access persistence.
class GridRosterReviewSessionBuilder {
  const GridRosterReviewSessionBuilder({
    this.sectionClassifier = const MonthlyRosterSectionSafetyClassifier(),
    this.identityResolver = const GridRosterEmployeeIdentityResolver(),
    this.shiftAdapter = const MonthlyRosterShiftAdapter(),
  });

  final MonthlyRosterSectionSafetyClassifier sectionClassifier;
  final GridRosterEmployeeIdentityResolver identityResolver;
  final MonthlyRosterShiftAdapter shiftAdapter;

  GridRosterReviewSession build({
    required MonthlyRosterParseReport report,
    required Iterable<Employee> employees,
    required Iterable<ShiftTemplate> shiftTemplates,
    required String sourceFingerprint,
    required String targetScheduleId,
    required String targetScheduleRevision,
    Map<String, GridRosterSectionContext> sectionContexts = const {},
    bool? contextIsolationEnabled,
  }) {
    _requireValue(sourceFingerprint, 'sourceFingerprint');
    _requireValue(targetScheduleId, 'targetScheduleId');
    _requireValue(targetScheduleRevision, 'targetScheduleRevision');

    final isolateSections = contextIsolationEnabled ?? sectionContexts.isNotEmpty;
    final employeeSnapshot = employees.toList(growable: false);
    final templateSnapshot = shiftTemplates.toList(growable: false);
    final sections = <GridRosterSectionReview>[];

    for (final section in report.sections) {
      final assessment = sectionClassifier.assess(section);
      final contextId = GridRosterSectionContext.idFor(section);
      final context = sectionContexts[contextId];
      if (context != null && context.id != contextId) {
        throw ArgumentError.value(
          context.id,
          'sectionContexts[$contextId].id',
          'Context id must match the source section identity.',
        );
      }
      // A context is usable only when it still describes this exact
      // workbook revision, sheet/page/region, date range and selected rule
      // definitions. A stale context is treated as unconfigured, not as a
      // fallback to global employee or shift records.
      final reportRevisionMatches =
          report.sourceFingerprint == null ||
          report.sourceFingerprint == sourceFingerprint;
      final contextMatches = context != null &&
          reportRevisionMatches &&
          context.matchesSection(
            section: section,
            sourceRevisionFingerprint: sourceFingerprint,
            availableShiftTemplates: templateSnapshot,
          );
      final activeContext = contextMatches ? context : null;

      final scopedEmployees = !isolateSections
          ? employeeSnapshot
          : activeContext == null
              ? const <Employee>[]
              : employeeSnapshot
                  .where(
                    (employee) =>
                        activeContext.employeeIds.contains(employee.id) &&
                        (activeContext.departmentId == null ||
                            (activeContext.usesOrganizationDepartmentIds
                                ? employee.organizationDepartmentId ==
                                    activeContext.departmentId
                                : employee.department.id ==
                                    activeContext.departmentId)),
                  )
                  .toList(growable: false);
      final scopedTemplates = !isolateSections
          ? templateSnapshot
          : activeContext == null
              ? const <ShiftTemplate>[]
              : templateSnapshot
                  .where(
                    (template) =>
                        activeContext.shiftTemplateIds.contains(template.id),
                  )
                  .toList(growable: false);
      final blocked =
          assessment.readiness == MonthlyRosterSectionReadiness.blockedDate ||
          assessment.readiness == MonthlyRosterSectionReadiness.unsupported;
      final assignments = section.assignments.map((assignment) {
        final outsideContextDate =
            activeContext != null && !activeContext.containsDate(assignment.date);
        return GridRosterAssignmentReview(
          source: assignment,
          identity: identityResolver.resolve(
            sourceName: assignment.workerName,
            employees: scopedEmployees,
          ),
          shiftRule: shiftAdapter.resolveRuleForLabel(
            assignment.rowLabel,
            shiftTemplates: scopedTemplates,
          ),
          sectionBlocked: blocked || (isolateSections && activeContext == null) ||
              outsideContextDate,
          contextId: contextId,
          context: activeContext,
        );
      }).toList(growable: false);

      sections.add(
        GridRosterSectionReview(
          assessment: assessment,
          assignments: assignments,
          context: activeContext,
          contextConfigured: !isolateSections || activeContext != null,
        ),
      );
    }

    return GridRosterReviewSession(
      sourceFingerprint: sourceFingerprint,
      targetScheduleId: targetScheduleId,
      targetScheduleRevision: targetScheduleRevision,
      sections: sections,
      sourceSheetCount: report.sourceSheetCount,
      warnings: report.warnings,
      sheetSummaries: report.sheetSummaries,
      sourceObservations: report.sourceObservations,
      regionCandidates: report.regionCandidates,
      imageProvenance: report.imageProvenance,
      embeddedMediaAssets: report.embeddedMediaAssets,
      embeddedMediaEvidence: report.embeddedMediaEvidence,
      contextIsolationEnabled: isolateSections,
    );
  }

  void _requireValue(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
  }
}

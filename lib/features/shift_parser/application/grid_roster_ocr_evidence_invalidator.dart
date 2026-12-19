import '../domain/monthly_roster_section.dart';

/// Pure state transitions for reviewer-selected OCR evidence.
///
/// Date edits preserve evidence that still refers to unchanged source cells;
/// replacing a Section clears every assignment-scoped mapping and bound.
class GridRosterOcrEvidenceInvalidator {
  const GridRosterOcrEvidenceInvalidator();

  static void clearDateEvidenceForAxis<TBounds>({
    required Iterable<MonthlyRosterAssignment> assignments,
    required String Function(MonthlyRosterAssignment assignment) assignmentId,
    required int axisIndex,
    required bool isVertical,
    required Map<String, List<String>> dateObservationIdsByAssignment,
    required Map<String, Map<String, TBounds>> cellBoundsByAssignment,
    required String sectionId,
    required String? selectedGeometryAssignmentId,
    required Map<String, String> selectedGeometryRoleBySection,
  }) {
    for (final assignment in assignments) {
      final belongsToCorrectedAxis = isVertical
          ? assignment.rowIndex == axisIndex
          : assignment.columnIndex == axisIndex;
      if (!belongsToCorrectedAxis) continue;

      final sourceId = assignmentId(assignment);
      dateObservationIdsByAssignment.remove(sourceId);

      final bounds = cellBoundsByAssignment[sourceId];
      if (bounds != null) {
        bounds.remove('date');
        if (bounds.isEmpty) {
          cellBoundsByAssignment.remove(sourceId);
        }
      }

      if (selectedGeometryAssignmentId == sourceId &&
          selectedGeometryRoleBySection[sectionId] == 'date') {
        // The date bound was cleared; move the editor to a still-valid role.
        selectedGeometryRoleBySection[sectionId] = 'shift';
      }
    }
  }

  static void clearSectionEvidence<TBounds>({
    required Iterable<MonthlyRosterAssignment> assignments,
    required String Function(MonthlyRosterAssignment assignment) assignmentId,
    required Map<String, List<String>> dateObservationIdsByAssignment,
    required Map<String, List<String>> employeeObservationIdsByAssignment,
    required Map<String, List<String>> shiftObservationIdsByAssignment,
    required Map<String, Map<String, TBounds>> cellBoundsByAssignment,
    required String sectionId,
    required Map<String, String> selectedGeometryAssignmentBySection,
    required Map<String, String> selectedGeometryRoleBySection,
  }) {
    selectedGeometryAssignmentBySection.remove(sectionId);
    selectedGeometryRoleBySection.remove(sectionId);

    for (final assignment in assignments) {
      final sourceId = assignmentId(assignment);
      dateObservationIdsByAssignment.remove(sourceId);
      employeeObservationIdsByAssignment.remove(sourceId);
      shiftObservationIdsByAssignment.remove(sourceId);
      cellBoundsByAssignment.remove(sourceId);
    }
  }
}

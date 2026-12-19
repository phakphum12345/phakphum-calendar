import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_ocr_evidence_invalidator.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';

void main() {
  const sourceFingerprint = 'sha256:ocr-evidence-invalidator-test';

  MonthlyRosterAssignment assignment({
    String sectionTitle = 'Roster',
    required String cell,
    required int row,
    required int column,
  }) {
    return MonthlyRosterAssignment(
      sectionTitle: sectionTitle,
      rowLabel: 'GEN',
      rowIndex: row,
      columnIndex: column,
      workerName: 'Somchai',
      date: DateTime(2026, 11, 1),
      sourceCell: cell,
      spreadsheetId: 'source-1',
      sheetId: 7,
      sheetTitle: 'November',
    );
  }

  String id(MonthlyRosterAssignment value) =>
      GridRosterCanonicalConverter.assignmentId(sourceFingerprint, value);

  test('date correction clears only date evidence on the corrected axis', () {
    final affected = assignment(cell: 'F3', row: 2, column: 5);
    final unaffected = assignment(cell: 'G3', row: 2, column: 6);
    final dateObservations = <String, List<String>>{
      id(affected): ['date-affected'],
      id(unaffected): ['date-unaffected'],
    };
    final employeeObservations = <String, List<String>>{
      id(affected): ['employee-affected'],
      id(unaffected): ['employee-unaffected'],
    };
    final shiftObservations = <String, List<String>>{
      id(affected): ['shift-affected'],
      id(unaffected): ['shift-unaffected'],
    };
    final bounds = <String, Map<String, String>>{
      id(affected): {
        'date': 'date-bounds',
        'employee': 'employee-bounds',
        'shift': 'shift-bounds',
      },
      id(unaffected): {'date': 'other-date-bounds'},
    };
    final selectedAssignmentBySection = <String, String>{
      'section-1': id(affected),
    };
    final selectedRoleBySection = <String, String>{'section-1': 'date'};

    GridRosterOcrEvidenceInvalidator.clearDateEvidenceForAxis(
      assignments: [affected, unaffected],
      assignmentId: id,
      axisIndex: 5,
      isVertical: false,
      dateObservationIdsByAssignment: dateObservations,
      cellBoundsByAssignment: bounds,
      sectionId: 'section-1',
      selectedGeometryAssignmentId: selectedAssignmentBySection['section-1'],
      selectedGeometryRoleBySection: selectedRoleBySection,
    );

    expect(dateObservations, containsPair(id(unaffected), ['date-unaffected']));
    expect(dateObservations.containsKey(id(affected)), isFalse);
    expect(employeeObservations[id(affected)], ['employee-affected']);
    expect(shiftObservations[id(affected)], ['shift-affected']);
    expect(bounds[id(affected)], {
      'employee': 'employee-bounds',
      'shift': 'shift-bounds',
    });
    expect(bounds[id(unaffected)], {'date': 'other-date-bounds'});
    expect(selectedAssignmentBySection['section-1'], id(affected));
    expect(selectedRoleBySection['section-1'], 'shift');
  });

  test('vertical date correction targets source rows, not columns', () {
    final sameRow = assignment(cell: 'B4', row: 3, column: 1);
    final otherRow = assignment(cell: 'B5', row: 4, column: 1);
    final dateObservations = <String, List<String>>{
      id(sameRow): ['date-row-3'],
      id(otherRow): ['date-row-4'],
    };
    final bounds = <String, Map<String, String>>{
      id(sameRow): {'date': 'date-bounds', 'shift': 'shift-bounds'},
      id(otherRow): {'date': 'other-date-bounds'},
    };
    final roles = <String, String>{'section-2': 'date'};

    GridRosterOcrEvidenceInvalidator.clearDateEvidenceForAxis(
      assignments: [sameRow, otherRow],
      assignmentId: id,
      axisIndex: 3,
      isVertical: true,
      dateObservationIdsByAssignment: dateObservations,
      cellBoundsByAssignment: bounds,
      sectionId: 'section-2',
      selectedGeometryAssignmentId: id(sameRow),
      selectedGeometryRoleBySection: roles,
    );

    expect(dateObservations, {id(otherRow): ['date-row-4']});
    expect(bounds[id(sameRow)], {'shift': 'shift-bounds'});
    expect(bounds[id(otherRow)], {'date': 'other-date-bounds'});
    expect(roles['section-2'], 'shift');
  });

  test('section replacement clears every OCR role and bound for that section', () {
    final first = assignment(cell: 'B2', row: 1, column: 1);
    final second = assignment(cell: 'C2', row: 1, column: 2);
    final unrelated = assignment(
      sectionTitle: 'Other section',
      cell: 'D9',
      row: 8,
      column: 3,
    );
    final dateObservations = <String, List<String>>{
      id(first): ['date-1'],
      id(second): ['date-2'],
      id(unrelated): ['date-other'],
    };
    final employeeObservations = <String, List<String>>{
      id(first): ['employee-1'],
      id(unrelated): ['employee-other'],
    };
    final shiftObservations = <String, List<String>>{
      id(second): ['shift-2'],
      id(unrelated): ['shift-other'],
    };
    final bounds = <String, Map<String, String>>{
      id(first): {'date': 'date-1', 'shift': 'shift-1'},
      id(second): {'employee': 'employee-2'},
      id(unrelated): {'date': 'date-other'},
    };
    final selectedAssignments = <String, String>{
      'section-replaced': id(first),
      'section-kept': id(unrelated),
    };
    final selectedRoles = <String, String>{
      'section-replaced': 'shift',
      'section-kept': 'date',
    };

    GridRosterOcrEvidenceInvalidator.clearSectionEvidence(
      assignments: [first, second],
      assignmentId: id,
      dateObservationIdsByAssignment: dateObservations,
      employeeObservationIdsByAssignment: employeeObservations,
      shiftObservationIdsByAssignment: shiftObservations,
      cellBoundsByAssignment: bounds,
      sectionId: 'section-replaced',
      selectedGeometryAssignmentBySection: selectedAssignments,
      selectedGeometryRoleBySection: selectedRoles,
    );

    expect(dateObservations, {id(unrelated): ['date-other']});
    expect(employeeObservations, {id(unrelated): ['employee-other']});
    expect(shiftObservations, {id(unrelated): ['shift-other']});
    expect(bounds, {id(unrelated): {'date': 'date-other'}});
    expect(selectedAssignments, {'section-kept': id(unrelated)});
    expect(selectedRoles, {'section-kept': 'date'});
  });
}
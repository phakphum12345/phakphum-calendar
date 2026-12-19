import 'dart:convert';

import 'monthly_roster_section.dart';

/// Calendar convention is local to one independently reviewed roster context.
enum GridRosterCalendarSystem {
  gregorian,
  thaiBuddhist,
}

/// Explicitly scopes calendar, staff identity and shift definitions to one
/// discovered source section. Employee and template IDs reference local records.
/// [departmentId] is a separate department boundary key: a server UUID resolved
/// from an authorized organization membership snapshot, or a local department
/// ID for a personal directory. No code/name-based inference is performed.
class GridRosterSectionContext {
  const GridRosterSectionContext({
    required this.id,
    required this.employeeIds,
    required this.shiftTemplateIds,
    required this.calendarSystem,
    required this.timeZone,
    this.calendarId,
    this.departmentId,
    this.usesOrganizationDepartmentIds = false,
  });

  final String id;
  final Set<String> employeeIds;
  final Set<String> shiftTemplateIds;
  final GridRosterCalendarSystem calendarSystem;
  final String timeZone;
  final String? calendarId;
  final String? departmentId;

  /// True when [departmentId] is a server-owned organization UUID. This keeps
  /// local department keys in a separate identity namespace.
  final bool usesOrganizationDepartmentIds;

  static String idFor(MonthlyRosterSection section) {
    // JSON array encoding is unambiguous even when source titles or region
    // identifiers contain delimiter characters. Page identity and source
    // fingerprint also prevent review settings leaking across PDF revisions.
    return jsonEncode([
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
      section.headerRowIndex,
      section.title,
    ]);
  }

  bool get hasValidTimeZone => timeZone.trim().isNotEmpty;
}

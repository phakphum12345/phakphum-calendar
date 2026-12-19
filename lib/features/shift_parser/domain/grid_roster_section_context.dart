import 'monthly_roster_section.dart';

/// Calendar convention is local to one independently reviewed roster context.
enum GridRosterCalendarSystem {
  gregorian,
  thaiBuddhist,
}

/// Explicitly scopes calendar, staff identity and shift definitions to one
/// discovered source section. IDs are references to the user's local records;
/// no values are inferred from another section.
class GridRosterSectionContext {
  const GridRosterSectionContext({
    required this.id,
    required this.employeeIds,
    required this.shiftTemplateIds,
    required this.calendarSystem,
    required this.timeZone,
    this.calendarId,
    this.departmentId,
  });

  final String id;
  final Set<String> employeeIds;
  final Set<String> shiftTemplateIds;
  final GridRosterCalendarSystem calendarSystem;
  final String timeZone;
  final String? calendarId;
  /// Optional department boundary; when set, employee matches must belong to it.
  final String? departmentId;

  static String idFor(MonthlyRosterSection section) {
    return [
      section.sourceSpreadsheetId ?? '',
      section.sourceSheetId?.toString() ?? '',
      section.sourceSheetTitle ?? '',
      section.sourceRegionId ?? '',
      section.headerRowIndex.toString(),
      section.title,
    ].join('|');
  }

  bool get hasValidTimeZone => timeZone.trim().isNotEmpty;
}

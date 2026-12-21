import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../domain/entities/shift_template.dart';
import 'monthly_roster_section.dart';

/// Calendar convention is local to one independently reviewed roster context.
enum GridRosterCalendarSystem {
  gregorian,
  thaiBuddhist,
}

/// Exact, date-only scope for one independently reviewed source section.
typedef GridRosterDateScope = ({DateTime start, DateTime end});

/// Explicitly scopes calendar, staff identity and shift definitions to one
/// discovered source section and one immutable source/rule snapshot.
///
/// [sourceRevisionFingerprint] binds reviewer choices to the complete source
/// revision. [sourceRegionIdentity] binds them to the sheet/page/region. The
/// date scope prevents entries outside that section's calendar range from
/// borrowing its employee or shift context. [shiftRuleFingerprint] is a
/// content fingerprint of the selected ShiftTemplate values, not an audit
/// revision number; immutable rule history remains owned by RI-07.
///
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
    required this.sourceRevisionFingerprint,
    required this.sourceRegionIdentity,
    required this.dateScopeStart,
    required this.dateScopeEnd,
    required this.shiftRuleFingerprint,
    this.calendarId,
    this.departmentId,
    this.usesOrganizationDepartmentIds = false,
  });

  final String id;
  final Set<String> employeeIds;
  final Set<String> shiftTemplateIds;
  final GridRosterCalendarSystem calendarSystem;
  final String timeZone;
  final String sourceRevisionFingerprint;
  final String sourceRegionIdentity;
  final DateTime? dateScopeStart;
  final DateTime? dateScopeEnd;
  final String shiftRuleFingerprint;
  final String? calendarId;
  final String? departmentId;

  /// True when [departmentId] is a server-owned organization UUID. This keeps
  /// local department keys in a separate identity namespace.
  final bool usesOrganizationDepartmentIds;

  /// Creates a context from the exact section and selected rule definitions.
  factory GridRosterSectionContext.forSection({
    required MonthlyRosterSection section,
    required String sourceRevisionFingerprint,
    required Set<String> employeeIds,
    required Iterable<ShiftTemplate> shiftTemplates,
    required GridRosterCalendarSystem calendarSystem,
    required String timeZone,
    String? calendarId,
    String? departmentId,
    bool usesOrganizationDepartmentIds = false,
  }) {
    final selectedTemplates = shiftTemplates.toList(growable: false);
    final dateScope = dateScopeFor(section);
    return GridRosterSectionContext(
      id: idFor(section),
      employeeIds: Set.unmodifiable(employeeIds),
      shiftTemplateIds: Set.unmodifiable(
        selectedTemplates.map((template) => template.id),
      ),
      calendarSystem: calendarSystem,
      timeZone: timeZone,
      sourceRevisionFingerprint: sourceRevisionFingerprint,
      sourceRegionIdentity: sourceRegionIdentityFor(section),
      dateScopeStart: dateScope?.start,
      dateScopeEnd: dateScope?.end,
      shiftRuleFingerprint: fingerprintShiftRules(selectedTemplates),
      calendarId: calendarId,
      departmentId: departmentId,
      usesOrganizationDepartmentIds: usesOrganizationDepartmentIds,
    );
  }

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

  /// Stable identity for the exact workbook sheet/page/accepted source region.
  static String sourceRegionIdentityFor(MonthlyRosterSection section) =>
      jsonEncode([
        _sourceSpreadsheetIdForSection(section),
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

  static String? _sourceSpreadsheetIdForSection(
    MonthlyRosterSection section,
  ) {
    final ids = section.assignments
        .map((assignment) => assignment.spreadsheetId?.trim())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final declaredId = section.sourceSpreadsheetId?.trim();
    if (ids.length > 1 ||
        (declaredId != null &&
            declaredId.isNotEmpty &&
            ids.isNotEmpty &&
            ids.single != declaredId)) {
      throw ArgumentError(
        'A source section cannot contain conflicting spreadsheet identities.',
      );
    }
    if (declaredId != null && declaredId.isNotEmpty) return declaredId;
    return ids.isEmpty ? null : ids.single;
  }

  /// Resolves a safe section date range and rejects assignments outside it.
  ///
  /// Parsers may supply an explicit range even when some dates are missing;
  /// observed dates are used only when a bound is absent. Sections with no
  /// date evidence or reversed/out-of-range assignments cannot be configured.
  static GridRosterDateScope? dateScopeFor(MonthlyRosterSection section) {
    final observed = [
      ...section.dateColumns.map((column) => _dateOnly(column.date)),
      ...section.assignments.map((assignment) => _dateOnly(assignment.date)),
    ];
    if (observed.isEmpty) return null;

    final observedStart = observed.reduce(
      (left, right) => left.isBefore(right) ? left : right,
    );
    final observedEnd = observed.reduce(
      (left, right) => left.isAfter(right) ? left : right,
    );
    final start = _dateOnly(section.startDate ?? observedStart);
    final end = _dateOnly(section.endDate ?? observedEnd);
    if (start.isAfter(end) ||
        observed.any((date) => date.isBefore(start) || date.isAfter(end))) {
      return null;
    }
    return (start: start, end: end);
  }

  /// Hashes every persisted value that can alter a selected shift rule.
  ///
  /// The canonical ordering makes the token independent of collection order.
  /// It is deliberately content-addressed, not represented as a mutable
  /// database revision or a substitute for the RI-07 append-only audit.
  static String fingerprintShiftRules(Iterable<ShiftTemplate> templates) {
    final ordered = templates.toList()
      ..sort((left, right) => left.id.compareTo(right.id));
    final canonical = [
      for (final template in ordered)
        {
          'id': template.id,
          'code': template.code,
          'name': template.name,
          'shortName': template.shortName,
          'description': template.description,
          'startMinutes': template.startTime.inMinutes,
          'endMinutes': template.endTime.inMinutes,
          'color': template.color,
          'workingHours': template.workingHours,
          'location': template.location,
          'defaultCalendarId': template.defaultCalendarId,
          'reminderMinutes': template.reminderMinutes,
          'rate': template.rate,
          'active': template.active,
          'sortOrder': template.sortOrder,
        },
    ];
    return sha256.convert(utf8.encode(jsonEncode(canonical))).toString();
  }

  bool matchesSection({
    required MonthlyRosterSection section,
    required String sourceRevisionFingerprint,
    required Iterable<ShiftTemplate> availableShiftTemplates,
  }) {
    final dateScope = dateScopeFor(section);
    if (dateScope == null ||
        sourceRevisionFingerprint.trim().isEmpty ||
        this.sourceRevisionFingerprint != sourceRevisionFingerprint ||
        id != idFor(section) ||
        sourceRegionIdentity != sourceRegionIdentityFor(section) ||
        dateScopeStart == null ||
        dateScopeEnd == null ||
        !_sameDate(dateScopeStart!, dateScope.start) ||
        !_sameDate(dateScopeEnd!, dateScope.end) ||
        !hasValidTimeZone) {
      return false;
    }

    final selected = availableShiftTemplates
        .where((template) => shiftTemplateIds.contains(template.id));
    return shiftRuleFingerprint == fingerprintShiftRules(selected);
  }

  bool containsDate(DateTime value) {
    final start = dateScopeStart;
    final end = dateScopeEnd;
    if (start == null || end == null) return false;
    final date = _dateOnly(value);
    return !date.isBefore(_dateOnly(start)) && !date.isAfter(_dateOnly(end));
  }

  bool get hasValidTimeZone => timeZone.trim().isNotEmpty;

  static bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}

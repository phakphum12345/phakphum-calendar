import 'dart:math' as math;

/// Configurable work-day classification and additional shift-pay calculation.
///
/// This engine calculates additional shift pay only. It does not calculate base
/// salary, statutory overtime, tax, or payroll deductions. Rates must be supplied
/// by the organization; no jurisdiction-specific amounts are assumed.
enum WorkDayCategory {
  regularWeekday,
  officialHoliday,
  weeklyDayOff,
  festival,
}

enum EmploymentType {
  salaried,
  dailyPaid,
}

/// Describes why a shift does or does not create additional cash pay.
enum ShiftPayTreatment {
  additionalPay,
  includedInSalary,
  compensatoryTime,
}

/// Why a person is assigned to a shift; policies may differ by purpose.
enum ShiftAssignmentPurpose {
  regularCoverage,
  breakRelief,
  premiumDuty,
  replacement,
  other,
}

/// Labels the configured extra-pay component without assuming a legal rate.
enum ShiftPayComponent {
  shiftAllowance,
  premium,
  differential,
  breakRelief,
  other,
}

/// Configurable shift definition. IDs are organization-defined; there is no
/// required list of shift periods. Examples include morning, 12-hour, on-call,
/// split, relief, or department-specific shifts.
class ShiftTypeDefinition {
  const ShiftTypeDefinition({
    required this.id,
    required this.name,
    required this.startMinutes,
    required this.endMinutes,
    this.endsNextDay = false,
    this.active = true,
  }) : assert(startMinutes >= 0 && startMinutes < 1440),
       assert(endMinutes >= 0 && endMinutes < 1440);

  final String id;
  final String name;
  final int startMinutes;
  final int endMinutes;
  final bool endsNextDay;
  final bool active;

  int get durationMinutes {
    final raw = endMinutes - startMinutes;
    return endsNextDay || raw < 0 ? raw + 1440 : raw;
  }
}

class WorkDayPolicy {
  const WorkDayPolicy({this.weeklyDaysOff = const <int>{}});

  /// DateTime weekday numbers: Monday = 1 ... Sunday = 7.
  final Set<int> weeklyDaysOff;

  /// Explicit date overrides win over recurring weekly days off.
  /// Keys must be ISO calendar dates: YYYY-MM-DD.
  WorkDayCategory classify(
    DateTime date, {
    Map<String, WorkDayCategory> dateOverrides = const {},
  }) {
    final key = calendarDateKey(date);
    final override = dateOverrides[key];
    if (override != null) return override;
    if (weeklyDaysOff.contains(date.weekday)) {
      return WorkDayCategory.weeklyDayOff;
    }
    return WorkDayCategory.regularWeekday;
  }
}

String calendarDateKey(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// A rule for the additional amount payable for one assigned shift.
///
/// A null department/location acts as a wildcard. More specific rules take
/// precedence over broad rules. Configure separate rules for each employee
/// type, day category and shift period as needed.
class ShiftPayRule {
  const ShiftPayRule({
    required this.id,
    required this.employmentType,
    required this.dayCategory,
    required this.shiftTypeId,
    this.department,
    this.location,
    this.workPoint,
    this.assignmentPurpose = ShiftAssignmentPurpose.regularCoverage,
    this.payComponent = ShiftPayComponent.shiftAllowance,
    this.salaryIncluded = false,
    this.treatment = ShiftPayTreatment.additionalPay,
    this.compensatesShiftTypeId,
    this.compensatoryWeekdays = const <int>{},
    this.fixedAmount,
    this.hourlyRate,
    this.multiplier = 1,
    this.active = true,
  }) : assert(fixedAmount == null || fixedAmount >= 0),
       assert(hourlyRate == null || hourlyRate >= 0),
       assert(multiplier >= 0),
       assert(salaryIncluded || treatment != ShiftPayTreatment.additionalPay || fixedAmount != null || hourlyRate != null);

  final String id;
  final EmploymentType employmentType;
  final WorkDayCategory dayCategory;
  final String shiftTypeId;
  final String? department;
  final String? location;

  /// Optional site-specific work point, e.g. a ward, desk, or relief station.
  final String? workPoint;
  final ShiftAssignmentPurpose assignmentPurpose;
  final ShiftPayComponent payComponent;

  /// True when the shift is covered by normal salary and earns no additional
  /// shift-pay under this rule.
  final bool salaryIncluded;

  /// Explicit treatment for salary-covered or time-compensated shifts.
  /// `salaryIncluded` remains supported for backwards compatibility.
  final ShiftPayTreatment treatment;

  /// Optional shift type this shift compensates, e.g. a night shift replacing
  /// a normal morning shift on configured weekdays.
  final String? compensatesShiftTypeId;

  /// DateTime weekday numbers: Monday = 1 ... Sunday = 7. Empty means no
  /// weekday-specific substitution has been configured.
  final Set<int> compensatoryWeekdays;
  final double? fixedAmount;
  final double? hourlyRate;
  final double multiplier;
  final bool active;
}

class ShiftPayInput {
  const ShiftPayInput({
    required this.date,
    required this.employmentType,
    required this.shiftTypeId,
    required this.hours,
    this.department,
    this.location,
    this.workPoint,
    this.assignmentPurpose = ShiftAssignmentPurpose.regularCoverage,
  }) : assert(hours >= 0);

  final DateTime date;
  final EmploymentType employmentType;
  final String shiftTypeId;
  final double hours;
  final String? department;
  final String? location;
  final String? workPoint;
  final ShiftAssignmentPurpose assignmentPurpose;
}

class ShiftPayCalculation {
  const ShiftPayCalculation({
    required this.dayCategory,
    required this.rule,
    required this.amount,
    required this.isCoveredBySalary,
    this.isCompensatoryTime = false,
    this.compensatesShiftTypeId,
    this.conflictingRuleIds = const [],
  });

  final WorkDayCategory dayCategory;

  /// Null means no matching rule exists; the amount is intentionally null
  /// rather than silently treating an unconfigured shift as unpaid.
  final ShiftPayRule? rule;
  final double? amount;
  final bool isCoveredBySalary;
  final bool isCompensatoryTime;
  final String? compensatesShiftTypeId;
  final List<String> conflictingRuleIds;

  bool get hasRule => rule != null;
  bool get hasRuleConflict => conflictingRuleIds.isNotEmpty;
}

class ShiftPayCalculator {
  const ShiftPayCalculator({this.workDayPolicy = const WorkDayPolicy()});

  final WorkDayPolicy workDayPolicy;

  ShiftPayCalculation calculate({
    required ShiftPayInput input,
    required Iterable<ShiftPayRule> rules,
    Map<String, WorkDayCategory> dateOverrides = const {},
    int? decimalPlaces,
  }) {
    if (decimalPlaces != null && (decimalPlaces < 0 || decimalPlaces > 4)) {
      throw ArgumentError.value(decimalPlaces, 'decimalPlaces');
    }
    final dayCategory = workDayPolicy.classify(
      input.date,
      dateOverrides: dateOverrides,
    );
    final candidates = rules.where((rule) {
      if (!rule.active ||
          rule.employmentType != input.employmentType ||
          rule.dayCategory != dayCategory ||
          rule.shiftTypeId != input.shiftTypeId ||
          rule.assignmentPurpose != input.assignmentPurpose ||
          (rule.treatment == ShiftPayTreatment.compensatoryTime &&
              !rule.compensatoryWeekdays.contains(input.date.weekday))) {
        return false;
      }
      if (rule.department != null &&
          _normalize(rule.department) != _normalize(input.department)) {
        return false;
      }
      if (rule.location != null &&
          _normalize(rule.location) != _normalize(input.location)) {
        return false;
      }
      if (rule.workPoint != null &&
          _normalize(rule.workPoint) != _normalize(input.workPoint)) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => _specificity(b).compareTo(_specificity(a)));

    if (candidates.isEmpty) {
      return ShiftPayCalculation(
        dayCategory: dayCategory,
        rule: null,
        amount: null,
        isCoveredBySalary: false,
      );
    }

    final highestSpecificity = _specificity(candidates.first);
    final equallySpecific = candidates
        .where((candidate) => _specificity(candidate) == highestSpecificity)
        .toList(growable: false);
    if (equallySpecific.length > 1) {
      final conflictingRuleIds = equallySpecific
          .map((candidate) => candidate.id)
          .toList()
        ..sort();
      return ShiftPayCalculation(
        dayCategory: dayCategory,
        rule: null,
        amount: null,
        isCoveredBySalary: false,
        conflictingRuleIds: List.unmodifiable(conflictingRuleIds),
      );
    }

    final rule = candidates.first;
    if (rule.treatment == ShiftPayTreatment.compensatoryTime) {
      return ShiftPayCalculation(
        dayCategory: dayCategory,
        rule: rule,
        amount: 0,
        isCoveredBySalary: false,
        isCompensatoryTime: true,
        compensatesShiftTypeId: rule.compensatesShiftTypeId,
      );
    }
    if (rule.salaryIncluded ||
        rule.treatment == ShiftPayTreatment.includedInSalary) {
      return ShiftPayCalculation(
        dayCategory: dayCategory,
        rule: rule,
        amount: 0,
        isCoveredBySalary: true,
        isCompensatoryTime: false,
        compensatesShiftTypeId: null,
      );
    }

    final base = rule.fixedAmount ??
        (rule.hourlyRate == null ? null : input.hours * rule.hourlyRate!);
    return ShiftPayCalculation(
      dayCategory: dayCategory,
      rule: rule,
      amount: base == null
          ? null
          : decimalPlaces == null
          ? base * rule.multiplier
          : _roundAmount(base * rule.multiplier, decimalPlaces),
      isCoveredBySalary: false,
      isCompensatoryTime: false,
      compensatesShiftTypeId: null,
    );
  }

  double _roundAmount(double amount, int decimalPlaces) {
    final factor = math.pow(10, decimalPlaces).toDouble();
    final scaled = amount * factor;
    // Match PHP_ROUND_HALF_UP for non-negative currency amounts. A decimal
    // half such as 1.005 can be represented just below the binary midpoint,
    // so compensate by two ULPs at the scaled magnitude before rounding.
    const machineEpsilon = 2.220446049250313e-16;
    final epsilon = scaled.abs() * machineEpsilon * 2;
    final adjusted = scaled + (scaled.isNegative ? -epsilon : epsilon);
    return adjusted.roundToDouble() / factor;
  }

  int _specificity(ShiftPayRule rule) =>
      (rule.department == null ? 0 : 4) +
      (rule.location == null ? 0 : 2) +
      (rule.workPoint == null ? 0 : 1);

  String? _normalize(String? value) {
    final normalized = value?.trim().toLowerCase();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}

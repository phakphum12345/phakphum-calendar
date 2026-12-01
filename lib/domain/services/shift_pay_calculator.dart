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
    if (!amount.isFinite) return amount;

    // Round the shortest decimal representation, not the scaled binary
    // double. This matches PHP_ROUND_HALF_UP for 1.005 while keeping values
    // such as 987.0249999999999 below the next cent.
    final parts = amount.abs().toString().toLowerCase().split('e');
    final mantissa = parts.first;
    final exponent = parts.length > 1 ? int.parse(parts.last) : 0;
    final decimalIndex = mantissa.indexOf('.');
    final fractionalDigits =
        decimalIndex < 0 ? 0 : mantissa.length - decimalIndex - 1;
    var digits = mantissa.replaceAll('.', '');
    final scale = fractionalDigits - exponent;
    if (scale > 0 && digits.length <= scale) {
      digits = digits.padLeft(scale + 1, '0');
    }

    var coefficient = BigInt.parse(digits);
    if (scale > decimalPlaces) {
      final retainedLength = digits.length - (scale - decimalPlaces);
      final firstDiscarded = digits.codeUnitAt(retainedLength) - 48;
      coefficient = BigInt.parse(digits.substring(0, retainedLength));
      if (firstDiscarded >= 5) coefficient += BigInt.one;
    } else {
      coefficient *= BigInt.from(10).pow(decimalPlaces - scale);
    }

    final roundedDigits = coefficient.toString();
    if (decimalPlaces == 0) {
      return double.parse(
        amount.isNegative ? '-$roundedDigits' : roundedDigits,
      );
    }
    final padded = roundedDigits.padLeft(decimalPlaces + 1, '0');
    final split = padded.length - decimalPlaces;
    final rounded = '${padded.substring(0, split)}.'
        '${padded.substring(split)}';
    return double.parse(amount.isNegative ? '-$rounded' : rounded);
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

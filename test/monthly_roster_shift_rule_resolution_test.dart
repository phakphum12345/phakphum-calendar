import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';

void main() {
  const adapter = MonthlyRosterShiftAdapter();

  test('identifies an exact active template and exposes its canonical ID', () {
    final result = adapter.resolveRuleForLabel(
      'NIGHT',
      shiftTemplates: [_template(id: 'night-template', code: 'NIGHT')],
    );

    expect(result.status, MonthlyRosterShiftRuleStatus.configuredTemplate);
    expect(result.isResolved, isTrue);
    expect(result.templateId, 'night-template');
    expect(result.code, 'NIGHT');
    expect(result.startTime, const Duration(hours: 20));
    expect(result.endTime, const Duration(hours: 8));
    expect(result.requiresHumanConfirmation, isTrue);
    expect(result.canCommit, isFalse);
  });

  test('does not choose between active templates sharing an alias', () {
    final result = adapter.resolveRuleForLabel(
      'NIGHT',
      shiftTemplates: [
        _template(id: 'night-a', code: 'NIGHT', name: 'Night A'),
        _template(id: 'night-b', code: 'NIGHT', name: 'Night B'),
      ],
    );

    expect(result.status, MonthlyRosterShiftRuleStatus.ambiguousTemplate);
    expect(result.isResolved, isFalse);
    expect(result.templateId, isNull);
    expect(result.canCommit, isFalse);
  });

  test('does not translate source labels through hard-coded global aliases', () {
    for (final sourceLabel in ['P1 เช้า', 'GEN', 'ER', 'CTIPDบ่าย']) {
      final result = adapter.resolveRuleForLabel(sourceLabel);
      expect(result.status, MonthlyRosterShiftRuleStatus.unsupportedLabel);
      expect(result.isResolved, isFalse);
      expect(result.code, isNull);
      expect(result.startTime, isNull);
      expect(result.endTime, isNull);
    }
  });

  test('resolves an exact template alias inside a compound source label', () {
    final result = adapter.resolveRuleForLabel(
      'P4 เข้า · AD8',
      shiftTemplates: [
        _template(id: 'ad8', code: 'AD8', name: 'AD8',),
      ],
    );

    expect(result.status, MonthlyRosterShiftRuleStatus.configuredTemplate);
    expect(result.templateId, 'ad8');
    expect(result.code, 'AD8');
    expect(result.startTime, const Duration(hours: 20));
    expect(result.endTime, const Duration(hours: 8));
  });

  test('does not guess when compound label components map to different templates', () {
    final result = adapter.resolveRuleForLabel(
      'P4 เข้า · AD8',
      shiftTemplates: [
        _template(id: 'p4', code: 'P4 เข้า', name: 'P4 เข้า'),
        _template(id: 'ad8', code: 'AD8'),
      ],
    );

    expect(result.status, MonthlyRosterShiftRuleStatus.ambiguousTemplate);
    expect(result.templateId, isNull);
    expect(result.canCommit, isFalse);
  });

  test('matches compound labels only by exact components, not substrings', () {
    final result = adapter.resolveRuleForLabel(
      'NOTAD8',
      shiftTemplates: [_template(id: 'ad8', code: 'AD8')],
    );

    expect(result.status, MonthlyRosterShiftRuleStatus.unsupportedLabel);
  });

  test('keeps unsupported labels visible', () {
    final result = adapter.resolveRuleForLabel('เวรพิเศษที่ไม่รู้จัก');

    expect(result.status, MonthlyRosterShiftRuleStatus.unsupportedLabel);
    expect(result.isResolved, isFalse);
    expect(result.code, isNull);
  });

  test('reports an empty label explicitly', () {
    final result = adapter.resolveRuleForLabel('   ');

    expect(result.status, MonthlyRosterShiftRuleStatus.emptyLabel);
    expect(result.isResolved, isFalse);
  });

  test('does not use inactive templates as configured mappings', () {
    final result = adapter.resolveRuleForLabel(
      'NIGHT',
      shiftTemplates: [
        _template(id: 'night-template', code: 'NIGHT', active: false),
      ],
    );

    expect(result.status, MonthlyRosterShiftRuleStatus.unsupportedLabel);
  });
}

ShiftTemplate _template({
  required String id,
  required String code,
  String? name,
  bool active = true,
}) {
  return ShiftTemplate(
    id: id,
    code: code,
    name: name ?? code,
    shortName: code,
    startTime: const Duration(hours: 20),
    endTime: const Duration(hours: 8),
    color: 0xFF123456,
    workingHours: 12,
    active: active,
  );
}

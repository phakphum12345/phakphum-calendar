import 'package:flutter/material.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';

class ShiftPayShiftTypeOption {
  const ShiftPayShiftTypeOption({required this.id, required this.label});

  final String id;
  final String label;
}

/// Configures the existing Personal / Organization / Hybrid rule engine.
///
/// Monthly statement issuance remains a separate evidence-gated workflow;
/// these rules are not silently substituted for an employee's effective
/// compensation profile until the statement calculator resolves them too.
class ShiftPayRulesCard extends StatefulWidget {
  const ShiftPayRulesCard({
    super.key,
    required this.apiClient,
    this.shiftTypes = const [],
  });

  final ShiftTransactionApiClient apiClient;
  final List<ShiftPayShiftTypeOption> shiftTypes;

  @override
  State<ShiftPayRulesCard> createState() => _ShiftPayRulesCardState();
}

class _ShiftPayRulesCardState extends State<ShiftPayRulesCard> {
  static const _modes = <String, String>{
    'personal': 'ใช้กฎส่วนตัว',
    'organization': 'ใช้กฎหน่วยงาน',
    'hybrid': 'ใช้กฎแบบผสม',
  };
  static const _priorities = <String, String>{
    'requireSelection': 'ให้เลือกแหล่งกฎเมื่อพบทั้งสองฝั่ง',
    'personalFirst': 'ให้กฎส่วนตัวมาก่อน',
    'organizationFirst': 'ให้กฎหน่วยงานมาก่อน',
  };
  static const _employmentTypes = <String, String>{
    'salaried': 'เงินเดือน',
    'dailyPaid': 'รายวัน / รายเวร',
  };
  static const _dayCategories = <String, String>{
    'regularWeekday': 'วันทำงานปกติ',
    'officialHoliday': 'วันหยุดตามประกาศ',
    'weeklyDayOff': 'วันหยุดประจำสัปดาห์',
    'festival': 'วันเทศกาล',
  };
  static const _purposes = <String, String>{
    'regularCoverage': 'ปฏิบัติงานปกติ',
    'breakRelief': 'ขึ้นแทนช่วงพัก',
    'premiumDuty': 'หน้าที่พิเศษ',
    'replacement': 'ปฏิบัติงานแทน',
    'other': 'อื่น ๆ',
  };
  static const _components = <String, String>{
    'shiftAllowance': 'ค่าตอบแทนเวร',
    'premium': 'ค่าตอบแทนพิเศษ',
    'differential': 'ส่วนต่างค่าตอบแทน',
    'breakRelief': 'ขึ้นแทนช่วงพัก',
    'other': 'อื่น ๆ',
  };
  static const _treatments = <String, String>{
    'additionalPay': 'จ่ายเงินเพิ่ม',
    'includedInSalary': 'รวมอยู่ในเงินเดือน',
    'compensatoryTime': 'ชดเชยเป็นวัน / เวลาพัก',
  };

  List<ShiftTransactionOrganizationSnapshot> _organizations = const [];
  List<Map<String, dynamic>> _personalRules = [];
  List<Map<String, dynamic>> _organizationRules = [];
  String _mode = 'personal';
  String _priority = 'requireSelection';
  String? _organizationId;
  String _currency = 'THB';
  int _decimalPlaces = 2;
  int _profileVersion = 0;
  int _organizationVersion = 0;
  String _organizationCurrency = 'THB';
  int _organizationDecimalPlaces = 2;
  List<int> _organizationWeeklyDaysOff = [];
  Map<String, String> _organizationDateOverrides = {};
  bool _loading = false;
  bool _savingProfile = false;
  bool _savingOrganization = false;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!widget.apiClient.isConfigured) return;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final values = await Future.wait([
        widget.apiClient.getShiftPayProfile(),
        widget.apiClient.listOrganizations(),
      ]);
      final profile = values[0] as Map<String, dynamic>;
      final organizations =
          values[1] as List<ShiftTransactionOrganizationSnapshot>;
      final organizationId = profile['organization_id']?.toString();
      var organizationRules = _records(profile['organization_rules']);
      var organizationVersion = 0;
      var organizationCurrency = 'THB';
      var organizationDecimalPlaces = 2;
      var organizationWeeklyDaysOff = <int>[];
      var organizationDateOverrides = <String, String>{};
      if (organizationId != null && organizationId.isNotEmpty) {
        final organization = await widget.apiClient
            .getOrganizationShiftPayRules(organizationId);
        organizationRules = _records(organization['rules']);
        organizationVersion =
            (organization['version'] as num?)?.toInt() ?? 0;
        organizationCurrency =
            organization['currency_code']?.toString() ?? 'THB';
        organizationDecimalPlaces =
            (organization['decimal_places'] as num?)?.toInt() ?? 2;
        organizationWeeklyDaysOff = (organization['weekly_days_off'] as List?)
                ?.whereType<num>()
                .map((day) => day.toInt())
                .toList() ??
            [];
        organizationDateOverrides = Map<String, String>.from(
          (organization['date_overrides'] as Map? ?? {}).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _organizations = organizations;
        _personalRules = _records(profile['personal_rules']);
        _organizationRules = organizationRules;
        _mode = _modes.containsKey(profile['mode']?.toString())
            ? profile['mode'].toString()
            : 'personal';
        _priority = _priorities.containsKey(
          profile['hybrid_priority']?.toString(),
        )
            ? profile['hybrid_priority'].toString()
            : 'requireSelection';
        _organizationId = organizationId;
        _currency = profile['currency_code']?.toString() ?? 'THB';
        _decimalPlaces =
            (profile['decimal_places'] as num?)?.toInt() ?? 2;
        _profileVersion = (profile['version'] as num?)?.toInt() ?? 0;
        _organizationVersion = organizationVersion;
        _organizationCurrency = organizationCurrency;
        _organizationDecimalPlaces = organizationDecimalPlaces;
        _organizationWeeklyDaysOff = organizationWeeklyDaysOff;
        _organizationDateOverrides = organizationDateOverrides;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _records(Object? value) {
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ))
        .toList();
  }

  bool get _needsOrganization => _mode != 'personal';

  ShiftTransactionOrganizationSnapshot? get _selectedOrganization {
    for (final organization in _organizations) {
      if (organization.id == _organizationId) return organization;
    }
    return null;
  }

  bool get _canManageOrganization =>
      const {'owner', 'admin'}.contains(_selectedOrganization?.role);

  Future<void> _saveProfile() async {
    if (_needsOrganization &&
        (_organizationId == null || _organizationId!.isEmpty)) {
      setState(() => _error = 'กรุณาเลือกหน่วยงานก่อนบันทึก');
      return;
    }
    setState(() {
      _savingProfile = true;
      _error = null;
      _message = null;
    });
    try {
      final result = await widget.apiClient.updateShiftPayProfile(
        expectedVersion: _profileVersion,
        mode: _mode,
        organizationId: _needsOrganization ? _organizationId : null,
        hybridPriority: _priority,
        currencyCode: _currency,
        decimalPlaces: _decimalPlaces,
        personalRules: _personalRules,
      );
      if (!mounted) return;
      setState(() {
        _profileVersion = (result['version'] as num?)?.toInt() ?? _profileVersion + 1;
        _message = 'บันทึกโหมดและกฎส่วนตัวแล้ว';
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _saveOrganizationRules() async {
    final organizationId = _organizationId;
    if (organizationId == null || !_canManageOrganization) return;
    setState(() {
      _savingOrganization = true;
      _error = null;
      _message = null;
    });
    try {
      final result = await widget.apiClient.updateOrganizationShiftPayRules(
        organizationId: organizationId,
        expectedVersion: _organizationVersion,
        rules: _organizationRules,
        weeklyDaysOff: _organizationWeeklyDaysOff,
        dateOverrides: _organizationDateOverrides,
        currencyCode: _organizationCurrency,
        decimalPlaces: _organizationDecimalPlaces,
      );
      if (!mounted) return;
      setState(() {
        _organizationRules = _records(result['rules']);
        _organizationVersion =
            (result['version'] as num?)?.toInt() ?? _organizationVersion + 1;
        _message = 'บันทึกกฎของหน่วยงานแล้ว';
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _savingOrganization = false);
    }
  }

  void _addRule({required bool organization}) {
    if (widget.shiftTypes.isEmpty) {
      setState(() => _error = 'เพิ่มกฎไม่ได้: ยังไม่มีประเภทเวรในตารางปัจจุบัน');
      return;
    }
    final rule = <String, dynamic>{
      'id': 'rule-${DateTime.now().microsecondsSinceEpoch}',
      'employment_type': 'dailyPaid',
      'day_category': 'regularWeekday',
      'shift_type_id': widget.shiftTypes.first.id,
      'assignment_purpose': 'regularCoverage',
      'treatment': 'additionalPay',
      'fixed_amount': 0,
      'multiplier': 1,
      'active': true,
    };
    setState(() {
      (organization ? _organizationRules : _personalRules).add(rule);
      _error = null;
    });
  }

  void _updateRule(
    bool organization,
    int index,
    String key,
    Object? value,
  ) {
    final rules = organization ? _organizationRules : _personalRules;
    final updated = Map<String, dynamic>.from(rules[index]);
    if (value == null || value == '') {
      updated.remove(key);
    } else {
      updated[key] = value;
    }
    setState(() => rules[index] = updated);
  }

  void _removeRule(bool organization, int index) {
    setState(() {
      (organization ? _organizationRules : _personalRules).removeAt(index);
    });
  }

  Widget _ruleEditor({
    required bool organization,
    required int index,
    required Map<String, dynamic> rule,
    required bool editable,
  }) {
    final shiftId = rule['shift_type_id']?.toString() ?? '';
    final shiftOptions = <DropdownMenuItem<String>>[
      for (final shift in widget.shiftTypes)
        DropdownMenuItem(value: shift.id, child: Text(shift.label)),
      if (shiftId.isNotEmpty &&
          !widget.shiftTypes.any((shift) => shift.id == shiftId))
        DropdownMenuItem(value: shiftId, child: Text(shiftId)),
    ];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ExpansionTile(
        key: ValueKey('${organization ? 'org' : 'personal'}-${rule['id']}'),
        title: Text(
          '${rule['shift_type_id'] ?? 'ยังไม่เลือกประเภทเวร'} • ${rule['id']}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${_employmentTypes[rule['employment_type']] ?? rule['employment_type']} • ${_dayCategories[rule['day_category']] ?? rule['day_category']}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          _dropdown(
            label: 'กลุ่มการจ้างสำหรับกฎเงินเวร',
            value: rule['employment_type']?.toString() ?? 'dailyPaid',
            options: _employmentTypes,
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'employment_type', value,
            ),
          ),
          const SizedBox(height: 8),
          _dropdown(
            label: 'ประเภทวัน',
            value: rule['day_category']?.toString() ?? 'regularWeekday',
            options: _dayCategories,
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'day_category', value,
            ),
          ),
          const SizedBox(height: 8),
          if (shiftOptions.isNotEmpty)
            DropdownButtonFormField<String>(
              key: ValueKey('shift-$organization-$index-$shiftId'),
              initialValue: shiftId.isEmpty ? null : shiftId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'ประเภทเวร',
                border: OutlineInputBorder(),
              ),
              items: shiftOptions,
              onChanged: editable
                  ? (value) => _updateRule(
                        organization, index, 'shift_type_id', value,
                      )
                  : null,
            )
          else
            TextFormField(
              initialValue: shiftId,
              enabled: editable,
              decoration: const InputDecoration(
                labelText: 'รหัสประเภทเวร',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => _updateRule(
                organization, index, 'shift_type_id', value.trim(),
              ),
            ),
          const SizedBox(height: 8),
          _textField(
            'วันที่เริ่มใช้กฎ (YYYY-MM-DD; ว่าง = ไม่จำกัด)',
            rule['effective_from']?.toString() ?? '',
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'effective_from', value.trim(),
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'วันที่สิ้นสุดการใช้กฎ (YYYY-MM-DD; ว่าง = ไม่จำกัด)',
            rule['effective_to']?.toString() ?? '',
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'effective_to', value.trim(),
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'จำนวนเงินคงที่',
            rule['fixed_amount']?.toString() ?? '',
            enabled: editable,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => _updateRule(
              organization, index, 'fixed_amount', _numberOrNull(value),
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'อัตราต่อชั่วโมง (ใช้เมื่อมีหลักฐานชั่วโมงจริง)',
            rule['hourly_rate']?.toString() ?? '',
            enabled: editable,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => _updateRule(
              organization, index, 'hourly_rate', _numberOrNull(value),
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'ตัวคูณ',
            rule['multiplier']?.toString() ?? '1',
            enabled: editable,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => _updateRule(
              organization, index, 'multiplier', _numberOrNull(value),
            ),
          ),
          const SizedBox(height: 8),
          _dropdown(
            label: 'ลักษณะการจ่าย',
            value: rule['treatment']?.toString() ?? 'additionalPay',
            options: _treatments,
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'treatment', value,
            ),
          ),
          const SizedBox(height: 8),
          _dropdown(
            label: 'องค์ประกอบค่าตอบแทน',
            value: rule['pay_component']?.toString() ?? 'shiftAllowance',
            options: _components,
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'pay_component', value,
            ),
          ),
          if (rule['treatment'] == 'compensatoryTime') ...[
            const SizedBox(height: 8),
            _textField(
              'ประเภทเวรที่ได้รับการชดเชย (รหัส)',
              rule['compensates_shift_type_id']?.toString() ?? '',
              enabled: editable,
              onChanged: (value) => _updateRule(
                organization, index, 'compensates_shift_type_id', value.trim(),
              ),
            ),
            const SizedBox(height: 8),
            _textField(
              'วันในสัปดาห์ที่ใช้ชดเชย (1=จันทร์ ถึง 7=อาทิตย์)',
              (rule['compensatory_weekdays'] as List?)?.join(', ') ?? '',
              enabled: editable,
              onChanged: (value) => _updateRule(
                organization,
                index,
                'compensatory_weekdays',
                _weekdaysOrNull(value),
              ),
            ),
          ],
          const SizedBox(height: 8),
          _dropdown(
            label: 'วัตถุประสงค์ของการขึ้นเวร',
            value: rule['assignment_purpose']?.toString() ?? 'regularCoverage',
            options: _purposes,
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'assignment_purpose', value,
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'แผนก (เว้นว่าง = ทุกแผนก)',
            rule['department']?.toString() ?? '',
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'department', value.trim(),
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'สถานที่ (เว้นว่าง = ทุกสถานที่)',
            rule['location']?.toString() ?? '',
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'location', value.trim(),
            ),
          ),
          const SizedBox(height: 8),
          _textField(
            'จุดปฏิบัติงาน (เว้นว่าง = ทุกจุด)',
            rule['work_point']?.toString() ?? '',
            enabled: editable,
            onChanged: (value) => _updateRule(
              organization, index, 'work_point', value.trim(),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: rule['active'] != false,
            title: const Text('เปิดใช้งานกฎนี้'),
            onChanged: editable
                ? (value) => _updateRule(
                      organization, index, 'active', value ?? true,
                    )
                : null,
          ),
          if (editable)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _removeRule(organization, index),
                icon: const Icon(Icons.delete_outline),
                label: const Text('ลบกฎนี้'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required Map<String, String> options,
    required bool enabled,
    required ValueChanged<String?> onChanged,
  }) {
    final safeValue = options.containsKey(value) ? value : options.keys.first;
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$safeValue'),
      initialValue: safeValue,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final entry in options.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }

  Widget _textField(
    String label,
    String initialValue, {
    required bool enabled,
    TextInputType? keyboardType,
    required ValueChanged<String> onChanged,
  }) => TextFormField(
    key: ValueKey(label),
    initialValue: initialValue,
    enabled: enabled,
    keyboardType: keyboardType,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: onChanged,
  );

  List<int>? _weekdaysOrNull(String value) {
    final parsed = value
        .split(',')
        .map((part) => int.tryParse(part.trim()))
        .whereType<int>()
        .toSet()
        .toList()
      ..sort();
    if (parsed.isEmpty || parsed.any((day) => day < 1 || day > 7)) {
      return null;
    }
    return parsed;
  }

  Map<String, String>? _parseDateOverrides(String value) {
    final result = <String, String>{};
    for (final rawLine in value.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final parts = line.split('=');
      if (parts.length != 2 ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}    if (value.trim().isEmpty) return null;
    return double.tryParse(value.trim());
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) {
      if (error.statusCode == 409) {
        return 'กฎถูกแก้ไขจากอีกอุปกรณ์แล้ว กรุณากดโหลดใหม่ก่อนบันทึก';
      }
      return error.message;
    }
    return 'ไม่สามารถอ่านหรือบันทึกกฎเงินเวรได้ กรุณาลองใหม่';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.rule_folder_outlined)),
          title: Text('กฎเงินเวรตามประเภทเวร'),
          subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะตั้งค่ากฎได้'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Icon(Icons.rule_folder_outlined)),
              title: Text(
                'กฎเงินเวรตามประเภทเวร',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'กำหนดวัน ประเภทเวร แผนก สถานที่ และแหล่งกฎที่ใช้คำนวณ',
              ),
            ),
            if (_loading) const LinearProgressIndicator(),
            DropdownButtonFormField<String>(
              initialValue: _mode,
              decoration: const InputDecoration(
                labelText: 'โหมดการใช้กฎ',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final entry in _modes.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
              ],
              onChanged: _loading || _savingProfile
                  ? null
                  : (value) => setState(() => _mode = value ?? 'personal'),
            ),
            if (_needsOrganization) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _organizations.any(
                  (item) => item.id == _organizationId,
                )
                    ? _organizationId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'หน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final organization in _organizations)
                    DropdownMenuItem(
                      value: organization.id,
                      child: Text(
                        '${organization.name} • ${organization.role}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _loading || _savingProfile
                    ? null
                    : (value) async {
                        setState(() {
                          _organizationId = value;
                          _organizationRules = [];
                          _organizationVersion = 0;
                        });
                        if (value == null) return;
                        try {
                          final rules = await widget.apiClient
                              .getOrganizationShiftPayRules(value);
                          if (!mounted) return;
                          setState(() {
                            _organizationRules = _records(rules['rules']);
                            _organizationVersion =
                                (rules['version'] as num?)?.toInt() ?? 0;
                            _organizationCurrency = rules['currency_code']?.toString() ?? 'THB';
                            _organizationDecimalPlaces =
                                (rules['decimal_places'] as num?)?.toInt() ?? 2;
                            _organizationWeeklyDaysOff =
                                (rules['weekly_days_off'] as List?)
                                    ?.whereType<num>()
                                    .map((day) => day.toInt())
                                    .toList() ??
                                [];
                            _organizationDateOverrides = Map<String, String>.from(
                              (rules['date_overrides'] as Map? ?? {}).map(
                                (key, value) => MapEntry(key.toString(), value.toString()),
                              ),
                            );
                          });
                        } catch (error) {
                          if (mounted) {
                            setState(() => _error = _friendlyError(error));
                          }
                        }
                      },
              ),
            ],
            if (_mode == 'hybrid') ...[
              const SizedBox(height: 12),
              _dropdown(
                label: 'ลำดับความสำคัญของกฎ',
                value: _priority,
                options: _priorities,
                enabled: !_savingProfile,
                onChanged: (value) =>
                    setState(() => _priority = value ?? 'requireSelection'),
              ),
            ],
            const SizedBox(height: 12),
            _dropdown(
              label: 'สกุลเงิน',
              value: _currency,
              options: const {'THB': 'THB', 'USD': 'USD', 'EUR': 'EUR', 'GBP': 'GBP'},
              enabled: !_savingProfile,
              onChanged: (value) => setState(() => _currency = value ?? 'THB'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _decimalPlaces,
              decoration: const InputDecoration(
                labelText: 'จำนวนตำแหน่งทศนิยม',
                border: OutlineInputBorder(),
              ),
              items: [
                for (var value = 0; value <= 4; value++)
                  DropdownMenuItem(value: value, child: Text('$value')),
              ],
              onChanged: _savingProfile || _savingOrganization
                  ? null
                  : (value) => setState(() => _decimalPlaces = value ?? 2),
            ),
            const SizedBox(height: 16),
            Text('กฎส่วนตัว', style: Theme.of(context).textTheme.titleMedium),
            if (_personalRules.isEmpty)
              const Text('ยังไม่มีกฎส่วนตัว')
            else
              for (var index = 0; index < _personalRules.length; index++)
                _ruleEditor(
                  organization: false,
                  index: index,
                  rule: _personalRules[index],
                  editable: !_savingProfile,
                ),
            TextButton.icon(
              onPressed: _savingProfile ? null : () => _addRule(organization: false),
              icon: const Icon(Icons.add),
              label: const Text('เพิ่มกฎส่วนตัว'),
            ),
            FilledButton.icon(
              onPressed: _savingProfile || _loading ? null : _saveProfile,
              icon: const Icon(Icons.save_outlined),
              label: Text(_savingProfile ? 'กำลังบันทึก…' : 'บันทึกโหมดและกฎส่วนตัว'),
            ),
            if (_needsOrganization) ...[
              const Divider(height: 28),
              Text(
                'กฎของหน่วยงาน',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                _canManageOrganization
                    ? 'คุณมีสิทธิ์แก้ไขกฎของหน่วยงาน'
                    : 'ดูได้อย่างเดียว ต้องเป็นเจ้าของหรือผู้ดูแลจึงจะแก้ไขได้',
              ),
              _dropdown(
                label: 'สกุลเงินของหน่วยงาน',
                value: _organizationCurrency,
                options: const {'THB': 'THB', 'USD': 'USD', 'EUR': 'EUR', 'GBP': 'GBP'},
                enabled: _canManageOrganization && !_savingOrganization,
                onChanged: (value) => setState(() => _organizationCurrency = value ?? 'THB'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: ValueKey('organization-decimals-$_organizationDecimalPlaces'),
                initialValue: _organizationDecimalPlaces,
                decoration: const InputDecoration(
                  labelText: 'ทศนิยมของหน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (var value = 0; value <= 4; value++)
                    DropdownMenuItem(value: value, child: Text('$value')),
                ],
                onChanged: _canManageOrganization && !_savingOrganization
                    ? (value) => setState(() => _organizationDecimalPlaces = value ?? 2)
                    : null,
              ),
              const SizedBox(height: 16),
              Text(
                'นโยบายวันทำงานของหน่วยงาน',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              const Text('วันหยุดประจำสัปดาห์'),
              Wrap(
                spacing: 8,
                children: [
                  for (final day in const [1, 2, 3, 4, 5, 6, 7])
                    FilterChip(
                      label: Text(['จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.', 'อา.'][day - 1]),
                      selected: _organizationWeeklyDaysOff.contains(day),
                      onSelected: _canManageOrganization && !_savingOrganization
                          ? (selected) => setState(() {
                                if (selected) {
                                  _organizationWeeklyDaysOff = [
                                    ..._organizationWeeklyDaysOff,
                                    day,
                                  ]..sort();
                                } else {
                                  _organizationWeeklyDaysOff.remove(day);
                                }
                              })
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('organization-date-overrides'),
                initialValue: _dateOverridesText(),
                enabled: _canManageOrganization && !_savingOrganization,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'วันพิเศษ (YYYY-MM-DD=officialHoliday)',
                  helperText: 'หนึ่งรายการต่อบรรทัด; ประเภท: regularWeekday, officialHoliday, weeklyDayOff, festival',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  final parsed = _parseDateOverrides(value);
                  setState(() {
                    if (parsed == null) {
                      _error = 'รูปแบบวันพิเศษไม่ถูกต้อง กรุณาใช้ YYYY-MM-DD=ประเภทวัน';
                    } else {
                      _organizationDateOverrides = parsed;
                      _error = null;
                    }
                  });
                },
              ),
              const SizedBox(height: 8),
              if (_organizationRules.isEmpty)
                const Text('หน่วยงานยังไม่มีกฎเงินเวร')
              else
                for (var index = 0; index < _organizationRules.length; index++)
                  _ruleEditor(
                    organization: true,
                    index: index,
                    rule: _organizationRules[index],
                    editable: _canManageOrganization && !_savingOrganization,
                  ),
              if (_canManageOrganization) ...[
                TextButton.icon(
                  onPressed: _savingOrganization
                      ? null
                      : () => _addRule(organization: true),
                  icon: const Icon(Icons.add),
                  label: const Text('เพิ่มกฎของหน่วยงาน'),
                ),
                FilledButton.icon(
                  onPressed: _savingOrganization || _loading
                      ? null
                      : _saveOrganizationRules,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _savingOrganization
                        ? 'กำลังบันทึก…'
                        : 'บันทึกกฎของหน่วยงาน',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 8),
            const Text(
              'หมายเหตุ: กฎรายชั่วโมงยังต้องมีหลักฐานชั่วโมงทำงานจริงก่อนนำไปออกใบสรุป ส่วนใบสรุปรายเดือนปัจจุบันยังใช้โปรไฟล์ค่าตอบแทนที่ตั้งแยกไว้ ไม่ถือว่ากฎในหน้าคำนวณถูกนำไปจ่ายแล้ว',
              style: TextStyle(fontSize: 12),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _message!,
                  style: TextStyle(color: Theme.of(context).colorScheme.primary),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _loading || _savingProfile || _savingOrganization
                    ? null
                    : _load,
                icon: const Icon(Icons.refresh),
                label: const Text('โหลดข้อมูลใหม่'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
).hasMatch(parts[0].trim()) ||
          !_dayCategories.containsKey(parts[1].trim())) {
        return null;
      }
      result[parts[0].trim()] = parts[1].trim();
    }
    return result;
  }

  String _dateOverridesText() => _organizationDateOverrides.entries
      .map((entry) => '${entry.key}=${entry.value}')
      .join('\n');

  double? _numberOrNull(String value) {
    if (value.trim().isEmpty) return null;
    return double.tryParse(value.trim());
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) {
      if (error.statusCode == 409) {
        return 'กฎถูกแก้ไขจากอีกอุปกรณ์แล้ว กรุณากดโหลดใหม่ก่อนบันทึก';
      }
      return error.message;
    }
    return 'ไม่สามารถอ่านหรือบันทึกกฎเงินเวรได้ กรุณาลองใหม่';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.rule_folder_outlined)),
          title: Text('กฎเงินเวรตามประเภทเวร'),
          subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะตั้งค่ากฎได้'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Icon(Icons.rule_folder_outlined)),
              title: Text(
                'กฎเงินเวรตามประเภทเวร',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'กำหนดวัน ประเภทเวร แผนก สถานที่ และแหล่งกฎที่ใช้คำนวณ',
              ),
            ),
            if (_loading) const LinearProgressIndicator(),
            DropdownButtonFormField<String>(
              initialValue: _mode,
              decoration: const InputDecoration(
                labelText: 'โหมดการใช้กฎ',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final entry in _modes.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
              ],
              onChanged: _loading || _savingProfile
                  ? null
                  : (value) => setState(() => _mode = value ?? 'personal'),
            ),
            if (_needsOrganization) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _organizations.any(
                  (item) => item.id == _organizationId,
                )
                    ? _organizationId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'หน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final organization in _organizations)
                    DropdownMenuItem(
                      value: organization.id,
                      child: Text(
                        '${organization.name} • ${organization.role}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _loading || _savingProfile
                    ? null
                    : (value) async {
                        setState(() {
                          _organizationId = value;
                          _organizationRules = [];
                          _organizationVersion = 0;
                        });
                        if (value == null) return;
                        try {
                          final rules = await widget.apiClient
                              .getOrganizationShiftPayRules(value);
                          if (!mounted) return;
                          setState(() {
                            _organizationRules = _records(rules['rules']);
                            _organizationVersion =
                                (rules['version'] as num?)?.toInt() ?? 0;
                            _organizationCurrency = rules['currency_code']?.toString() ?? 'THB';
                            _organizationDecimalPlaces =
                                (rules['decimal_places'] as num?)?.toInt() ?? 2;
                            _organizationWeeklyDaysOff =
                                (rules['weekly_days_off'] as List?)
                                    ?.whereType<num>()
                                    .map((day) => day.toInt())
                                    .toList() ??
                                [];
                            _organizationDateOverrides = Map<String, String>.from(
                              (rules['date_overrides'] as Map? ?? {}).map(
                                (key, value) => MapEntry(key.toString(), value.toString()),
                              ),
                            );
                          });
                        } catch (error) {
                          if (mounted) {
                            setState(() => _error = _friendlyError(error));
                          }
                        }
                      },
              ),
            ],
            if (_mode == 'hybrid') ...[
              const SizedBox(height: 12),
              _dropdown(
                label: 'ลำดับความสำคัญของกฎ',
                value: _priority,
                options: _priorities,
                enabled: !_savingProfile,
                onChanged: (value) =>
                    setState(() => _priority = value ?? 'requireSelection'),
              ),
            ],
            const SizedBox(height: 12),
            _dropdown(
              label: 'สกุลเงิน',
              value: _currency,
              options: const {'THB': 'THB', 'USD': 'USD', 'EUR': 'EUR', 'GBP': 'GBP'},
              enabled: !_savingProfile,
              onChanged: (value) => setState(() => _currency = value ?? 'THB'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _decimalPlaces,
              decoration: const InputDecoration(
                labelText: 'จำนวนตำแหน่งทศนิยม',
                border: OutlineInputBorder(),
              ),
              items: [
                for (var value = 0; value <= 4; value++)
                  DropdownMenuItem(value: value, child: Text('$value')),
              ],
              onChanged: _savingProfile || _savingOrganization
                  ? null
                  : (value) => setState(() => _decimalPlaces = value ?? 2),
            ),
            const SizedBox(height: 16),
            Text('กฎส่วนตัว', style: Theme.of(context).textTheme.titleMedium),
            if (_personalRules.isEmpty)
              const Text('ยังไม่มีกฎส่วนตัว')
            else
              for (var index = 0; index < _personalRules.length; index++)
                _ruleEditor(
                  organization: false,
                  index: index,
                  rule: _personalRules[index],
                  editable: !_savingProfile,
                ),
            TextButton.icon(
              onPressed: _savingProfile ? null : () => _addRule(organization: false),
              icon: const Icon(Icons.add),
              label: const Text('เพิ่มกฎส่วนตัว'),
            ),
            FilledButton.icon(
              onPressed: _savingProfile || _loading ? null : _saveProfile,
              icon: const Icon(Icons.save_outlined),
              label: Text(_savingProfile ? 'กำลังบันทึก…' : 'บันทึกโหมดและกฎส่วนตัว'),
            ),
            if (_needsOrganization) ...[
              const Divider(height: 28),
              Text(
                'กฎของหน่วยงาน',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                _canManageOrganization
                    ? 'คุณมีสิทธิ์แก้ไขกฎของหน่วยงาน'
                    : 'ดูได้อย่างเดียว ต้องเป็นเจ้าของหรือผู้ดูแลจึงจะแก้ไขได้',
              ),
              _dropdown(
                label: 'สกุลเงินของหน่วยงาน',
                value: _organizationCurrency,
                options: const {'THB': 'THB', 'USD': 'USD', 'EUR': 'EUR', 'GBP': 'GBP'},
                enabled: _canManageOrganization && !_savingOrganization,
                onChanged: (value) => setState(() => _organizationCurrency = value ?? 'THB'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: ValueKey('organization-decimals-$_organizationDecimalPlaces'),
                initialValue: _organizationDecimalPlaces,
                decoration: const InputDecoration(
                  labelText: 'ทศนิยมของหน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (var value = 0; value <= 4; value++)
                    DropdownMenuItem(value: value, child: Text('$value')),
                ],
                onChanged: _canManageOrganization && !_savingOrganization
                    ? (value) => setState(() => _organizationDecimalPlaces = value ?? 2)
                    : null,
              ),
              const SizedBox(height: 8),
              if (_organizationRules.isEmpty)
                const Text('หน่วยงานยังไม่มีกฎเงินเวร')
              else
                for (var index = 0; index < _organizationRules.length; index++)
                  _ruleEditor(
                    organization: true,
                    index: index,
                    rule: _organizationRules[index],
                    editable: _canManageOrganization && !_savingOrganization,
                  ),
              if (_canManageOrganization) ...[
                TextButton.icon(
                  onPressed: _savingOrganization
                      ? null
                      : () => _addRule(organization: true),
                  icon: const Icon(Icons.add),
                  label: const Text('เพิ่มกฎของหน่วยงาน'),
                ),
                FilledButton.icon(
                  onPressed: _savingOrganization || _loading
                      ? null
                      : _saveOrganizationRules,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _savingOrganization
                        ? 'กำลังบันทึก…'
                        : 'บันทึกกฎของหน่วยงาน',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 8),
            const Text(
              'หมายเหตุ: กฎรายชั่วโมงยังต้องมีหลักฐานชั่วโมงทำงานจริงก่อนนำไปออกใบสรุป ส่วนใบสรุปรายเดือนปัจจุบันยังใช้โปรไฟล์ค่าตอบแทนที่ตั้งแยกไว้ ไม่ถือว่ากฎในหน้าคำนวณถูกนำไปจ่ายแล้ว',
              style: TextStyle(fontSize: 12),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _message!,
                  style: TextStyle(color: Theme.of(context).colorScheme.primary),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _loading || _savingProfile || _savingOrganization
                    ? null
                    : _load,
                icon: const Icon(Icons.refresh),
                label: const Text('โหลดข้อมูลใหม่'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

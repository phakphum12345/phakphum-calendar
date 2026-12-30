import 'package:flutter/material.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';

/// Personal and manager-authorized organization setup for versioned
/// employment and compensation terms.
class ShiftPayEmploymentProfileCard extends StatefulWidget {
  const ShiftPayEmploymentProfileCard({
    super.key,
    required this.apiClient,
    this.employeeOptions = const [],
  });

  final ShiftTransactionApiClient apiClient;
  final List<ShiftPayEmployeeOption> employeeOptions;

  @override
  State<ShiftPayEmploymentProfileCard> createState() =>
      _ShiftPayEmploymentProfileCardState();
}

class ShiftPayEmployeeOption {
  const ShiftPayEmployeeOption({
    required this.id,
    required this.label,
    this.employeeCode = '',
  });

  final String id;
  final String label;
  final String employeeCode;
}

class _ShiftPayEmploymentProfileCardState
    extends State<ShiftPayEmploymentProfileCard> {
  final _formKey = GlobalKey<FormState>();
  final _employeeIdController = TextEditingController();
  final _amountController = TextEditingController();
  final _payNameController = TextEditingController();
  String? _selectedEmployeeId;
  bool _organizationScope = false;
  String? _organizationId;
  String? _organizationEmployeeId;
  List<ShiftTransactionOrganizationSnapshot> _organizations = const [];
  List<ShiftTransactionOrganizationMemberSnapshot> _organizationMembers = const [];
  String _relationship = 'employee';
  String _term = 'permanent';
  String _basis = 'per_shift';
  String _ruleClassification = 'dailyPaid';
  String _frequency = 'monthly';
  String _currency = 'THB';
  DateTime _effectiveFrom = DateTime.now();
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _pendingSubmissionSignature;
  String? _pendingIdempotencyKey;
  List<Map<String, dynamic>> _profiles = const [];

  static const _relationships = <String, String>{
    'employee': 'พนักงาน',
    'independent_contractor': 'ผู้รับจ้างอิสระ',
    'dependent_contractor': 'ผู้รับจ้างที่พึ่งพาผู้ว่าจ้าง',
    'agency_worker': 'พนักงานผ่านบริษัทจัดหา',
    'apprentice': 'ผู้ฝึกงาน / นักศึกษา',
    'self_employed': 'ประกอบอาชีพอิสระ',
  };

  static const _terms = <String, String>{
    'permanent': 'ประจำ',
    'fixed_term': 'มีกำหนดระยะเวลา',
    'temporary': 'ชั่วคราว / รายครั้ง',
    'part_time': 'ไม่เต็มเวลา',
    'seasonal': 'ตามฤดูกาล',
    'project': 'ตามโครงการ',
  };

  static const _bases = <String, String>{
    'monthly_salary': 'เงินเดือนรายเดือน',
    'hourly': 'รายชั่วโมง',
    'daily': 'รายวัน',
    'per_shift': 'รายเวร',
    'per_task': 'รายงาน / ชิ้นงาน',
  };

  static const _ruleClassifications = <String, String>{
    'salaried': 'กฎเงินเวรกลุ่มเงินเดือน',
    'dailyPaid': 'กฎเงินเวรกลุ่มรายวัน / รายเวร',
  };

  static const _frequencies = <String, String>{
    'weekly': 'รายสัปดาห์',
    'biweekly': 'ทุก 2 สัปดาห์',
    'twice_monthly': 'เดือนละ 2 ครั้ง',
    'monthly': 'รายเดือน',
    'per_milestone': 'เมื่อส่งมอบงาน',
    'custom': 'กำหนดเอง',
  };

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  @override
  void dispose() {
    _employeeIdController.dispose();
    _amountController.dispose();
    _payNameController.dispose();
    super.dispose();
  }

  Future<void> _loadProfiles() async {
    if (!widget.apiClient.isConfigured) return;
    if (_organizationScope && _organizationId == null) {
      if (mounted) {
        setState(() {
          _profiles = const [];
          _loading = false;
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profiles = await widget.apiClient.listEmploymentProfiles(
        organizationId: _organizationScope ? _organizationId : null,
        employeeId: _organizationScope
            ? _organizationEmployeeId
            : _selectedEmployeeId,
      );
      if (!mounted) return;
      setState(() => _profiles = profiles);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setOrganizationScope(bool enabled) async {
    if (_saving || _organizationScope == enabled) return;
    setState(() {
      _organizationScope = enabled;
      _error = null;
      _profiles = const [];
      _organizationId = null;
      _organizationEmployeeId = null;
      _organizationMembers = const [];
    });
    if (!enabled) {
      await _loadProfiles();
      return;
    }

    setState(() => _loading = true);
    try {
      final organizations = (await widget.apiClient.listOrganizations())
          .where((item) => const {'owner', 'admin'}.contains(item.role))
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _organizations = organizations;
        _organizationId = organizations.isEmpty ? null : organizations.first.id;
      });
      if (_organizationId != null) {
        await _loadOrganizationMembers();
      } else {
        setState(() => _error = 'ไม่พบหน่วยงานที่คุณมีสิทธิ์เจ้าของหรือผู้ดูแล');
      }
      await _loadProfiles();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOrganizationMembers() async {
    final organizationId = _organizationId;
    if (organizationId == null) return;
    final members = await widget.apiClient.listOrganizationMembers(
      organizationId,
    );
    if (!mounted) return;
    final activeMembers = members
        .where((member) =>
            member.status == 'active' && member.employeeId.trim().isNotEmpty)
        .toList(growable: false);
    setState(() {
      _organizationMembers = activeMembers;
      if (!activeMembers.any(
        (member) => member.employeeId == _organizationEmployeeId,
      )) {
        _organizationEmployeeId =
            activeMembers.isEmpty ? null : activeMembers.first.employeeId;
      }
    });
  }

  Future<void> _selectOrganization(String? value) async {
    if (value == null || _saving) return;
    setState(() {
      _organizationId = value;
      _organizationEmployeeId = null;
      _organizationMembers = const [];
      _profiles = const [];
      _loading = true;
      _error = null;
    });
    try {
      await _loadOrganizationMembers();
      await _loadProfiles();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final date = _effectiveFrom;
      final effectiveFrom = '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';
      final employeeId = _organizationScope
          ? (_organizationEmployeeId ?? '')
          : widget.employeeOptions.isEmpty
              ? _employeeIdController.text.trim()
              : (_selectedEmployeeId ?? '');
      if (employeeId.isEmpty) {
        throw const FormatException('กรุณาเลือกบุคลากรที่มีสิทธิ์ในขอบเขตนี้');
      }
      final submissionSignature = [
        _organizationScope ? _organizationId : 'personal',
        employeeId,
        _relationship,
        _term,
        _basis,
        _ruleClassification,
        _frequency,
        _currency,
        _payNameController.text.trim(),
        _amountController.text.trim(),
        effectiveFrom,
      ].map((value) => '${value.toString().length}:$value').join();
      if (_pendingSubmissionSignature != submissionSignature ||
          _pendingIdempotencyKey == null) {
        _pendingSubmissionSignature = submissionSignature;
        _pendingIdempotencyKey =
            'employment-profile-${DateTime.now().toUtc().microsecondsSinceEpoch}';
      }
      await widget.apiClient.createEmploymentProfile(
        organizationId: _organizationScope ? _organizationId : null,
        employeeId: employeeId,
        employmentRelationship: _relationship,
        employmentTerm: _term,
        compensationBasis: _basis,
        shiftPayRuleClassification: _ruleClassification,
        paymentFrequency: _frequency,
        currencyCode: _currency,
        baseAmount: _amountController.text.trim(),
        payName: _payNameController.text.trim(),
        effectiveFrom: effectiveFrom,
        idempotencyKey: _pendingIdempotencyKey!,
      );
      _pendingSubmissionSignature = null;
      _pendingIdempotencyKey = null;
      await _loadProfiles();
      if (!mounted) return;
      _amountController.clear();
      _payNameController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('บันทึกเงื่อนไขค่าตอบแทนแล้ว')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) {
      return error.message;
    }
    return 'ไม่สามารถเชื่อมต่อข้อมูลค่าตอบแทนได้ กรุณาลองอีกครั้ง';
  }

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  String _profileTitle(Map<String, dynamic> profile) {
    final payName = profile['pay_name']?.toString().trim() ?? '';
    final employeeId = profile['employee_id']?.toString() ?? '';
    final basis = _bases[profile['compensation_basis']] ??
        profile['compensation_basis']?.toString() ??
        '';
    final details = [employeeId, basis]
        .where((value) => value.isNotEmpty)
        .join(' • ');
    return payName.isEmpty ? details : '$payName • $details';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.payments_outlined)),
          title: const Text('เงื่อนไขการจ้างและเงินเวร'),
          subtitle: const Text(
            'ตั้งค่าในเครื่องนี้จึงจะจัดเก็บข้อมูลค่าตอบแทนได้',
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                CircleAvatar(child: Icon(Icons.payments_outlined)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'เงื่อนไขการจ้างและเงินเวร',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      SizedBox(height: 4),
                      Text('กำหนดรูปแบบการจ้าง วิธีคิดเงิน และรอบจ่าย'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('ส่วนบุคคล'),
                  selected: !_organizationScope,
                  onSelected: _saving || _loading ? null : (_) => _setOrganizationScope(false),
                ),
                ChoiceChip(
                  label: const Text('หน่วยงาน'),
                  selected: _organizationScope,
                  onSelected: _saving || _loading ? null : (_) => _setOrganizationScope(true),
                ),
              ],
            ),
            if (_organizationScope) ...[
              const SizedBox(height: 12),
              if (_organizations.isEmpty && !_loading)
                const Text('ต้องเป็นเจ้าของหรือผู้ดูแลหน่วยงานจึงจะตั้งค่าอัตราขององค์กรได้')
              else if (_organizations.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('profile-org-$_organizationId'),
                  initialValue: _organizationId,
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
                          organization.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving || _loading ? null : _selectOrganization,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('profile-member-$_organizationEmployeeId'),
                  initialValue: _organizationEmployeeId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'บุคลากรในหน่วยงาน',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final member in _organizationMembers)
                      DropdownMenuItem(
                        value: member.employeeId,
                        child: Text(
                          '${member.name ?? member.employeeId} • ${member.employeeId}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving || _loading
                      ? null
                      : (value) {
                          setState(() => _organizationEmployeeId = value);
                          _loadProfiles();
                        },
                ),
              ],
            ],
            if (_error != null) ...[
              Material(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_organizationScope)
                    const SizedBox.shrink()
                  else if (widget.employeeOptions.isEmpty)
                    TextFormField(
                      controller: _employeeIdController,
                      decoration: const InputDecoration(
                        labelText: 'รหัสพนักงานในตารางเวร',
                        helperText:
                            'ใช้รหัสเดียวกับ employee ID ที่บันทึกในตารางเวร',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                              ? 'กรุณาระบุรหัสพนักงาน'
                              : null,
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: _selectedEmployeeId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'เลือกพนักงานจากตารางเวร',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final employee in widget.employeeOptions)
                          DropdownMenuItem(
                            value: employee.id,
                            child: Text(
                              employee.employeeCode.trim().isEmpty
                                  ? employee.label
                                  : '${employee.label} • ${employee.employeeCode}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) =>
                              setState(() => _selectedEmployeeId = value),
                      validator: (value) =>
                          value == null || value.isEmpty
                              ? 'กรุณาเลือกพนักงาน'
                              : null,
                    ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'ความสัมพันธ์การจ้าง',
                    value: _relationship,
                    options: _relationships,
                    onChanged: (value) =>
                        setState(() => _relationship = value!),
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'ระยะเวลาการจ้าง',
                    value: _term,
                    options: _terms,
                    onChanged: (value) => setState(() => _term = value!),
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'วิธีคิดค่าตอบแทน',
                    value: _basis,
                    options: _bases,
                    onChanged: (value) => setState(() => _basis = value!),
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'กลุ่มกฎคำนวณเงินเวร',
                    value: _ruleClassification,
                    options: _ruleClassifications,
                    onChanged: (value) =>
                        setState(() => _ruleClassification = value!),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'ใช้จับคู่กับกฎเงินเวรเดิมเท่านั้น ไม่ใช่ประเภทความสัมพันธ์การจ้าง',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _dropdown(
                    label: 'รอบการจ่ายเงิน',
                    value: _frequency,
                    options: _frequencies,
                    onChanged: (value) =>
                        setState(() => _frequency = value!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _payNameController,
                    decoration: const InputDecoration(
                      labelText: 'ชื่อเงินเวร (เช่น เวรเช้า เวรบ่าย เวรดึก OT)',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value == null || value.trim().isEmpty) ? 'กรุณาระบุชื่อเงินเวร' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'อัตราค่าตอบแทน',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final amount = num.tryParse(value?.trim() ?? '');
                            if (amount == null || amount <= 0) {
                              return 'ระบุจำนวนเงินมากกว่า 0';
                            }
                            if (amount > 9999999999.9999) {
                              return 'จำนวนเงินสูงเกินกำหนด';
                            }
                            final decimals =
                                (value!.trim().contains('.') ? value.trim().split('.').last : '')
                                    .length;
                            if (decimals > 4) return 'ทศนิยมได้ไม่เกิน 4 ตำแหน่ง';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _currency,
                          decoration: const InputDecoration(
                            labelText: 'สกุลเงิน',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'THB', child: Text('THB')),
                            DropdownMenuItem(value: 'USD', child: Text('USD')),
                            DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                          ],
                          onChanged: (value) =>
                              setState(() => _currency = value!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final selected = await showDatePicker(
                              context: context,
                              initialDate: _effectiveFrom,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (selected != null && mounted) {
                              setState(() => _effectiveFrom = selected);
                            }
                          },
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('วันที่เริ่มมีผล: ${_dateLabel(_effectiveFrom)}'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: const Text('บันทึกเงื่อนไขการจ้าง'),
                  ),
                ],
              ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'ประวัติเงื่อนไขค่าตอบแทน',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'โหลดข้อมูลใหม่',
                  onPressed: _loading ? null : _loadProfiles,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_profiles.isEmpty)
              const Text('ยังไม่มีข้อมูลเงื่อนไขค่าตอบแทน')
            else
              for (final profile in _profiles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history),
                  title: Text(_profileTitle(profile)),
                  subtitle: Text(
                    '${profile['base_amount']} ${profile['currency_code']}'
                    ' • ${_ruleClassifications[profile['shift_pay_rule_classification']] ?? profile['shift_pay_rule_classification']}'
                    ' • ${_frequencies[profile['payment_frequency']] ?? profile['payment_frequency']}'
                    ' • เริ่ม ${profile['effective_from']}'
                    ' • v${profile['version']}',
                  ),
                  isThreeLine: true,
                  trailing: profile['id'] == 'local-profile'
                      ? null
                      : IconButton(
                          tooltip: 'ลบรายการนี้',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await ShiftTransactionApiClient.deleteLocalEmploymentProfile(profile['id'].toString());
                            await _loadProfiles();
                          },
                        ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required Map<String, String> options,
    required ValueChanged<String?> onChanged,
  }) =>
      DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final entry in options.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: _saving ? null : onChanged,
      );
}

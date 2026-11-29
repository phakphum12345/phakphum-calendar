import 'package:flutter/material.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';

class ShiftWorkAssignmentOption {
  const ShiftWorkAssignmentOption({
    required this.key,
    required this.employeeId,
    required this.employeeCode,
    required this.employeeLabel,
    required this.date,
    required this.shiftTypeId,
    required this.shiftLabel,
    this.location,
  });

  final String key;
  final String employeeId;
  final String employeeCode;
  final String employeeLabel;
  final DateTime date;
  final String shiftTypeId;
  final String shiftLabel;
  final String? location;

  String get isoDate =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String get label =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.year} • $shiftLabel • $employeeLabel'
      '${location == null || location!.trim().isEmpty ? '' : ' • $location'}';

  bool belongsTo(String memberEmployeeId) =>
      memberEmployeeId == employeeId ||
      memberEmployeeId == employeeCode ||
      memberEmployeeId == employeeLabel;
}

/// Organization-scoped employee attestation and independent manager review.
///
/// The backend remains authoritative for employee identity, canonical roster
/// matching, shift-end validation, authorization and approval state.
class ShiftWorkConfirmationCard extends StatefulWidget {
  const ShiftWorkConfirmationCard({
    super.key,
    required this.apiClient,
    required this.scheduleId,
    required this.scheduleName,
    required this.assignments,
  });

  final ShiftTransactionApiClient apiClient;
  final String scheduleId;
  final String scheduleName;
  final List<ShiftWorkAssignmentOption> assignments;

  @override
  State<ShiftWorkConfirmationCard> createState() =>
      _ShiftWorkConfirmationCardState();
}

class _ShiftWorkConfirmationCardState extends State<ShiftWorkConfirmationCard> {
  List<ShiftTransactionOrganizationSnapshot> _organizations = const [];
  List<Map<String, dynamic>> _queue = const [];
  String? _selectedOrganizationId;
  String? _selectedAssignmentKey;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _message;
  final TextEditingController _actualHoursController = TextEditingController();
  final TextEditingController _workdayUnitsController = TextEditingController();
  final TextEditingController _taskDescriptionController = TextEditingController();
  final TextEditingController _taskUnitsController = TextEditingController();

  @override
  void dispose() {
    _actualHoursController.dispose();
    _workdayUnitsController.dispose();
    _taskDescriptionController.dispose();
    _taskUnitsController.dispose();
    super.dispose();
  }

  ShiftTransactionOrganizationSnapshot? get _selectedOrganization {
    for (final organization in _organizations) {
      if (organization.id == _selectedOrganizationId) return organization;
    }
    return null;
  }

  bool get _isManager =>
      _selectedOrganization != null &&
      const {'owner', 'admin'}.contains(_selectedOrganization!.role);

  List<ShiftWorkAssignmentOption> get _availableAssignments {
    final organization = _selectedOrganization;
    if (organization == null) return const [];
    return widget.assignments
        .where((option) => option.belongsTo(organization.employeeId))
        .toList(growable: false);
  }

  ShiftWorkAssignmentOption? get _selectedAssignment {
    for (final assignment in _availableAssignments) {
      if (assignment.key == _selectedAssignmentKey) return assignment;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadOrganizations();
  }

  Future<void> _loadOrganizations() async {
    if (!widget.apiClient.isConfigured) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final organizations = await widget.apiClient.listOrganizations();
      if (!mounted) return;
      setState(() {
        _organizations = organizations;
        if (!organizations.any((item) => item.id == _selectedOrganizationId)) {
          _selectedOrganizationId =
              organizations.isEmpty ? null : organizations.first.id;
        }
      });
      await _loadQueue();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadQueue() async {
    final organization = _selectedOrganization;
    if (organization == null ||
        !const {'owner', 'admin'}.contains(organization.role)) {
      if (mounted) setState(() => _queue = const []);
      return;
    }
    try {
      final queue = await widget.apiClient.listWorkConfirmations(
        organizationId: organization.id,
        status: 'pending',
      );
      if (mounted) setState(() => _queue = queue);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    }
  }

  Future<void> _linkSchedule() async {
    final organization = _selectedOrganization;
    if (organization == null || !_isManager || widget.scheduleId.trim().isEmpty) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.apiClient.linkOrganizationSchedule(
        organizationId: organization.id,
        scheduleId: widget.scheduleId,
      );
      if (!mounted) return;
      setState(() => _message = 'ผูกตารางเวรกับหน่วยงานแล้ว');
      await _loadQueue();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submit() async {
    final organization = _selectedOrganization;
    final assignment = _selectedAssignment;
    if (organization == null || assignment == null) return;
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.apiClient.submitWorkConfirmation(
        organizationId: organization.id,
        scheduleId: widget.scheduleId,
        date: assignment.isoDate,
        shiftTypeId: assignment.shiftTypeId,
        location: assignment.location,
        actualHours: _actualHoursController.text.trim().isEmpty
            ? null
            : _actualHoursController.text.trim(),
        workdayUnits: _workdayUnitsController.text.trim().isEmpty
            ? null
            : _workdayUnitsController.text.trim(),
        taskDescription: _taskDescriptionController.text.trim().isEmpty
            ? null
            : _taskDescriptionController.text.trim(),
        taskUnits: _taskUnitsController.text.trim().isEmpty
            ? null
            : _taskUnitsController.text.trim(),
        idempotencyKey:
            'work-confirmation-${DateTime.now().toUtc().microsecondsSinceEpoch}',
      );
      if (!mounted) return;
      setState(() {
        _message = 'ส่งยืนยันเวรแล้ว รอผู้ดูแลหน่วยงานตรวจสอบ';
        _selectedAssignmentKey = null;
        _actualHoursController.clear();
        _workdayUnitsController.clear();
        _taskDescriptionController.clear();
        _taskUnitsController.clear();
      });
      await _loadQueue();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _review(Map<String, dynamic> item, {required bool approve}) async {
    final organization = _selectedOrganization;
    if (organization == null || !_isManager) return;
    String? reason;
    String? acceptedTaskUnits;
    if (approve && item['task_units'] != null) {
      acceptedTaskUnits = await _askAcceptedTaskUnits(item['task_units'].toString());
      if (acceptedTaskUnits == null) return;
    }
    if (!approve) {
      reason = await _askRejectionReason();
      if (reason == null) return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      if (approve) {
        await widget.apiClient.approveWorkConfirmation(
          organizationId: organization.id,
          confirmationId: item['id'].toString(),
          acceptedTaskUnits: acceptedTaskUnits,
        );
      } else {
        await widget.apiClient.rejectWorkConfirmation(
          organizationId: organization.id,
          confirmationId: item['id'].toString(),
          reason: reason!,
        );
      }
      if (!mounted) return;
      setState(() => _message = approve ? 'อนุมัติการยืนยันเวรแล้ว' : 'ส่งกลับรายการยืนยันเวรแล้ว');
      await _loadQueue();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _askAcceptedTaskUnits(String reportedUnits) async {
    final controller = TextEditingController(text: reportedUnits);
    final accepted = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ยืนยันจำนวนงานที่รับรอง'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'จำนวนหน่วยงานที่อนุมัติ',
            helperText: 'ต้องไม่เกินจำนวนที่ผู้ปฏิบัติงานรายงาน',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.of(dialogContext).pop(value);
            },
            child: const Text('ยืนยันจำนวน'),
          ),
        ],
      ),
    );
    controller.dispose();
    return accepted;
  }

  Future<String?> _askRejectionReason() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('เหตุผลที่ไม่อนุมัติ'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'ระบุเหตุผลเพื่อให้ผู้ยืนยันแก้ไข',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.of(dialogContext).pop(value);
            },
            child: const Text('ส่งกลับ'),
          ),
        ],
      ),
    );
    controller.dispose();
    return reason;
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) return error.message;
    return 'ไม่สามารถบันทึกการยืนยันเวรได้ กรุณาลองอีกครั้ง';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.fact_check_outlined)),
          title: Text('ยืนยันการปฏิบัติงาน'),
          subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะยืนยันและอนุมัติเวรได้'),
        ),
      );
    }

    final organization = _selectedOrganization;
    final assignments = _availableAssignments;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                CircleAvatar(child: Icon(Icons.fact_check_outlined)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ยืนยันการปฏิบัติงาน'),
                      Text('ยืนยันหลังจบเวร และรอผู้ดูแลตรวจสอบ'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            if (_organizations.isEmpty && !_loading)
              const Text('บัญชีนี้ยังไม่ได้เป็นสมาชิกของหน่วยงาน')
            else
              DropdownButtonFormField<String>(
                key: ValueKey(_selectedOrganizationId),
                initialValue: _selectedOrganizationId,
                decoration: const InputDecoration(
                  labelText: 'หน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final item in _organizations)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text('${item.name} • ${item.role}'),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) async {
                        setState(() {
                          _selectedOrganizationId = value;
                          _selectedAssignmentKey = null;
                          _queue = const [];
                          _error = null;
                        });
                        await _loadQueue();
                      },
              ),
            if (organization != null) ...[
              const SizedBox(height: 8),
              Text('ตารางเวร: ${widget.scheduleName}'),
              if (_isManager)
                OutlinedButton.icon(
                  onPressed: _saving ? null : _linkSchedule,
                  icon: const Icon(Icons.link),
                  label: const Text('ผูกตารางเวรนี้กับหน่วยงาน'),
                ),
              if (assignments.isEmpty)
                const Text('ไม่พบเวรที่ตรงกับรหัสบุคลากรของสมาชิกหน่วยงาน')
              else ...[
                DropdownButtonFormField<String>(
                  key: ValueKey(_selectedAssignmentKey),
                  initialValue: _selectedAssignmentKey,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'เลือกเวรที่ปฏิบัติงานแล้ว',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final item in assignments)
                      DropdownMenuItem(
                        value: item.key,
                        child: Text(item.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _selectedAssignmentKey = value),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('actual-hours-input'),
                  controller: _actualHoursController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'ชั่วโมงทำงานจริง (กรณีคิดรายชั่วโมง)',
                    hintText: 'เช่น 8.00',
                    helperText: 'ระบุเมื่อใช้ค่าตอบแทนรายชั่วโมง ระบบจะให้ผู้ดูแลตรวจสอบก่อนนำไปคำนวณ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('workday-units-input'),
                  controller: _workdayUnitsController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'หน่วยวันทำงานจริง (กรณีคิดรายวัน)',
                    hintText: 'เช่น 1.00 หรือ 0.50',
                    helperText: 'ระบุสัดส่วนวันทำงานจริง ผู้ดูแลต้องอนุมัติก่อนนำไปคำนวณ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('task-description-input'),
                  controller: _taskDescriptionController,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'รายละเอียดงานที่ทำ (กรณีคิดรายชิ้น/รายงาน)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const ValueKey('task-units-input'),
                  controller: _taskUnitsController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'จำนวนงานที่ส่งให้ตรวจสอบ',
                    hintText: 'เช่น 5.00',
                    helperText: 'ผู้ดูแลต้องระบุจำนวนที่รับรองก่อนนำไปคิดค่าตอบแทนรายชิ้น',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _saving || _selectedAssignment == null ? null : _submit,
                  icon: const Icon(Icons.send),
                  label: const Text('ส่งยืนยันการปฏิบัติงาน'),
                ),
              ],
            ],
            if (_isManager) ...[
              const Divider(height: 24),
              Row(
                children: [
                  const Expanded(child: Text('รายการรอตรวจสอบ')),
                  IconButton(
                    tooltip: 'รีเฟรช',
                    onPressed: _saving ? null : _loadQueue,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (_queue.isEmpty)
                const Text('ไม่มีรายการรออนุมัติ')
              else
                for (final item in _queue)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${item['employee_id']} • ${item['date']} • ${item['shift_code']}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (item['location'] != null)
                            Text(item['location'].toString()),
                          if (item['actual_hours'] != null)
                            Text('ชั่วโมงจริง: ${item['actual_hours']} ชม.'),
                          if (item['workday_units'] != null)
                            Text('หน่วยวันจริง: ${item['workday_units']}'),
                          if (item['task_description'] != null)
                            Text('งาน: ${item['task_description']}'),
                          if (item['task_units'] != null)
                            Text('จำนวนที่รายงาน: ${item['task_units']} หน่วย'),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: _saving
                                    ? null
                                    : () => _review(item, approve: false),
                                child: const Text('ส่งกลับ'),
                              ),
                              FilledButton(
                                onPressed: _saving
                                    ? null
                                    : () => _review(item, approve: true),
                                child: const Text('อนุมัติ'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            ],
          ],
        ),
      ),
    );
  }
}

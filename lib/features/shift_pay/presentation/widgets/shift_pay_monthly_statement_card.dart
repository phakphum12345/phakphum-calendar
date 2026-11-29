import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';

/// Manager-only issuance and read-back of immutable monthly statements.
class ShiftPayMonthlyStatementCard extends StatefulWidget {
  const ShiftPayMonthlyStatementCard({
    super.key,
    required this.apiClient,
  });

  final ShiftTransactionApiClient apiClient;

  @override
  State<ShiftPayMonthlyStatementCard> createState() =>
      _ShiftPayMonthlyStatementCardState();
}

class _ShiftPayMonthlyStatementCardState
    extends State<ShiftPayMonthlyStatementCard> {
  final _periodController = TextEditingController();
  List<ShiftTransactionOrganizationSnapshot> _organizations = const [];
  List<ShiftTransactionOrganizationMemberSnapshot> _members = const [];
  List<Map<String, dynamic>> _statements = const [];
  String? _organizationId;
  String? _employeeId;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _message;

  ShiftTransactionOrganizationSnapshot? get _organization {
    for (final item in _organizations) {
      if (item.id == _organizationId) return item;
    }
    return null;
  }

  bool get _isManager =>
      _organization != null &&
      const {'owner', 'admin'}.contains(_organization!.role);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _periodController.text =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
    _loadOrganizations();
  }

  @override
  void dispose() {
    _periodController.dispose();
    super.dispose();
  }

  Future<void> _loadOrganizations() async {
    if (!widget.apiClient.isConfigured) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final organizations = await widget.apiClient.listOrganizations();
      final managers = organizations
          .where((item) => const {'owner', 'admin'}.contains(item.role))
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _organizations = managers;
        if (!managers.any((item) => item.id == _organizationId)) {
          _organizationId = managers.isEmpty ? null : managers.first.id;
        }
      });
      await _loadOrganizationData();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOrganizationData() async {
    final organization = _organization;
    if (organization == null) {
      if (mounted) {
        setState(() {
          _members = const [];
          _statements = const [];
          _employeeId = null;
        });
      }
      return;
    }
    try {
      final members = await widget.apiClient.listOrganizationMembers(
        organization.id,
      );
      final statements = await widget.apiClient.listMonthlyStatements(
        organizationId: organization.id,
        period: _periodController.text.trim(),
      );
      if (!mounted) return;
      final activeMembers = members
          .where((item) => item.status == 'active' && item.employeeId.isNotEmpty)
          .toList(growable: false);
      setState(() {
        _members = activeMembers;
        if (!activeMembers.any((item) => item.employeeId == _employeeId)) {
          _employeeId =
              activeMembers.isEmpty ? null : activeMembers.first.employeeId;
        }
        _statements = statements;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    }
  }

  Future<void> _loadStatements() async {
    final organization = _organization;
    if (organization == null || !_isManager) return;
    final period = _periodController.text.trim();
    if (!_validPeriod(period)) {
      setState(() => _error = 'กรุณาระบุเดือนในรูปแบบ YYYY-MM');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final statements = await widget.apiClient.listMonthlyStatements(
        organizationId: organization.id,
        period: period,
      );
      if (mounted) setState(() => _statements = statements);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _issue() async {
    final organization = _organization;
    final employeeId = _employeeId;
    final period = _periodController.text.trim();
    if (organization == null || employeeId == null || !_isManager) return;
    if (!_validPeriod(period)) {
      setState(() => _error = 'กรุณาระบุเดือนในรูปแบบ YYYY-MM');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.apiClient.issueMonthlyStatement(
        organizationId: organization.id,
        employeeId: employeeId,
        period: period,
        idempotencyKey:
            'monthly-statement-$employeeId-$period',
      );
      await _loadStatements();
      if (!mounted) return;
      setState(() => _message = 'ออกใบสรุปค่าตอบแทนประจำเดือนแล้ว (ฉบับนี้แก้ไขทับไม่ได้)');
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _correct(Map<String, dynamic> statement) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ออกใบสรุปฉบับแก้ไข'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'เหตุผลการแก้ไข',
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
            child: const Text('ออกฉบับแก้ไข'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || reason.trim().isEmpty) return;
    final organization = _organization;
    if (organization == null || !_isManager) return;

    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.apiClient.correctMonthlyStatement(
        organizationId: organization.id,
        statementId: statement['id'].toString(),
        reason: reason,
        idempotencyKey:
            "monthly-statement-correction-${statement['id']}",
      );
      await _loadStatements();
      if (mounted) setState(() => _message = 'ออกใบสรุปฉบับแก้ไขแล้ว โดยเก็บฉบับเดิมไว้เป็นประวัติ');
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _csvCell(Object? value) {
    var text = value?.toString() ?? '';
    if (RegExp(r'^[\\s]*[=+@]').hasMatch(text) ||
        RegExp(r'^[\\s]*-').hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  String _statementCsv(Map<String, dynamic> statement) {
    final snapshot = statement['snapshot'];
    final lines = snapshot is Map && snapshot['lines'] is List
        ? snapshot['lines'] as List
        : const <dynamic>[];
    final rows = <List<Object?>>[
      [
        'statement_id',
        'version',
        'employee_id',
        'period_start',
        'period_end',
        'status',
        'currency_code',
        'line_type',
        'date',
        'shift_type_id',
        'shift_code',
        'evidence_type',
        'evidence_id',
        'amount',
      ],
      for (final item in lines)
        if (item is Map)
          [
            statement['id'],
            statement['version'],
            statement['employee_id'],
            statement['period_start'],
            statement['period_end'],
            statement['status'],
            statement['currency_code'],
            item['line_type'],
            item['date'],
            item['shift_type_id'],
            item['shift_code'],
            item['evidence_type'],
            item['evidence_id'],
            item['amount'],
          ],
    ];
    return '\\uFEFF${rows.map((row) => row.map(_csvCell).join(',')).join('\\r\\n')}';
  }

  Future<void> _copyStatementCsv(Map<String, dynamic> statement) async {
    await Clipboard.setData(ClipboardData(text: _statementCsv(statement)));
    if (mounted) {
      setState(() => _message = 'คัดลอก CSV จากใบสรุปฉบับที่ออกไว้แล้ว');
    }
  }

  bool _isLatestVersion(Map<String, dynamic> statement) {
    final employeeId = statement['employee_id']?.toString();
    final periodStart = statement['period_start']?.toString();
    final version = (statement['version'] as num?)?.toInt() ?? 0;
    return !_statements.any((candidate) {
      return candidate['employee_id']?.toString() == employeeId &&
          candidate['period_start']?.toString() == periodStart &&
          ((candidate['version'] as num?)?.toInt() ?? 0) > version;
    });
  }

  bool _validPeriod(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
    if (match == null) return false;
    final month = int.tryParse(match.group(2)!);
    return month != null && month >= 1 && month <= 12;
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) return error.message;
    return 'ไม่สามารถอ่านหรือออกใบสรุปค่าตอบแทนได้ กรุณาลองอีกครั้ง';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
          title: Text('ใบสรุปค่าตอบแทนรายเดือน'),
          subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะออกใบสรุปได้'),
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
                CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ใบสรุปค่าตอบแทนรายเดือน',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      SizedBox(height: 4),
                      Text('ออกจากรายการปฏิบัติงานที่อนุมัติแล้วเท่านั้น'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            if (_organizations.isEmpty && !_loading)
              const Text('ต้องเป็นเจ้าของหรือผู้ดูแลหน่วยงานจึงจะออกใบสรุปได้')
            else ...[
              DropdownButtonFormField<String>(
                key: ValueKey(_organizationId),
                initialValue: _organizationId,
                decoration: const InputDecoration(
                  labelText: 'หน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final item in _organizations)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text(item.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) async {
                        setState(() {
                          _organizationId = value;
                          _members = const [];
                          _statements = const [];
                          _employeeId = null;
                          _error = null;
                        });
                        await _loadOrganizationData();
                      },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('employee-$_employeeId'),
                initialValue: _employeeId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'บุคลากร',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final member in _members)
                    DropdownMenuItem(
                      value: member.employeeId,
                      child: Text(
                        '${member.name ?? member.employeeId} • ${member.employeeId}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _employeeId = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _periodController,
                decoration: const InputDecoration(
                  labelText: 'เดือนของใบสรุป (YYYY-MM)',
                  helperText: 'เช่น 2026-11',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _loadStatements(),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loading || _saving ? null : _loadStatements,
                    icon: const Icon(Icons.refresh),
                    label: const Text('โหลดใบสรุป'),
                  ),
                  FilledButton.icon(
                    onPressed: _saving || _employeeId == null ? null : _issue,
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('ออกใบสรุปฉบับจริง'),
                  ),
                ],
              ),
              const Divider(height: 24),
              if (_statements.isEmpty)
                const Text('ยังไม่มีใบสรุปสำหรับเดือนนี้')
              else
                for (final statement in _statements)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ExpansionTile(
                      title: Text(
                        '${statement['employee_id']} • ${statement['period_start']}',
                      ),
                      subtitle: Text(
                        '${statement['total_amount']} ${statement['currency_code']} • ${statement['status']}',
                      ),
                      children: [
                        for (final line in
                            (statement['snapshot'] is Map
                                ? ((statement['snapshot'] as Map)['lines'] as List? ?? const [])
                                : const <dynamic>[]))
                          ListTile(
                            dense: true,
                            title: Text(
                              '${line is Map ? line['line_type'] ?? line['shift_type_id'] ?? 'รายการ' : 'รายการ'}',
                            ),
                            subtitle: Text(
                              '${line is Map ? line['date'] ?? line['evidence_type'] ?? '' : ''}',
                            ),
                            trailing: Text(
                              '${line is Map ? line['amount'] ?? '' : ''} ${statement['currency_code']}',
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: OutlinedButton.icon(
                              onPressed: () => _copyStatementCsv(statement),
                              icon: const Icon(Icons.content_copy),
                              label: const Text('คัดลอก CSV'),
                            ),
                          ),
                        ),
                        if (_isLatestVersion(statement))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton.icon(
                                onPressed: _saving ? null : () => _correct(statement),
                                icon: const Icon(Icons.edit_note),
                                label: const Text('ออกฉบับแก้ไข'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

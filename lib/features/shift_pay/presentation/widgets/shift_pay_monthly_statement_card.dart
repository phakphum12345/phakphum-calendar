import 'dart:convert';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';
import '../../infrastructure/shift_pay_statement_export_service.dart';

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
  final _exportService = ShiftPayStatementExportService();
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

  String _lineSubtitle(dynamic line) {
    if (line is! Map) return '';
    final parts = <String>[];
    final date = line['date']?.toString();
    final hours = line['actual_hours']?.toString();
    final workdayUnits = line['workday_units']?.toString();
    final acceptedTaskUnits = line['accepted_task_units']?.toString();
    final taskDescription = line['task_description']?.toString();
    final rate = (line['base_task_rate'] ?? line['base_daily_rate'] ?? line['base_hourly_rate'])?.toString();
    final basis = line['compensation_basis']?.toString();
    final evidence = line['evidence_type']?.toString();
    if (date != null && date.isNotEmpty) parts.add(date);
    if (hours != null && hours.isNotEmpty) parts.add('$hours ชม.');
    if (workdayUnits != null && workdayUnits.isNotEmpty) parts.add('$workdayUnits วัน');
    if (taskDescription != null && taskDescription.isNotEmpty) parts.add(taskDescription);
    if (acceptedTaskUnits != null && acceptedTaskUnits.isNotEmpty) parts.add('รับรอง $acceptedTaskUnits หน่วย');
    if (rate != null && rate.isNotEmpty) {
      final rateUnit = basis == 'daily' ? 'วัน' : (basis == 'per_task' ? 'งาน' : 'ชม.');
      parts.add('$rate / $rateUnit');
    }
    if (evidence != null && evidence.isNotEmpty) parts.add(evidence);
    return parts.join(' • ');
  }

  String _statementCsv(Map<String, dynamic> statement) =>
      _exportService.csv(statement);

  String _statementFileName(Map<String, dynamic> statement) {
    final employee = statement['employee_id']?.toString() ?? 'employee';
    final period = statement['period_start']?.toString() ?? 'period';
    final version = statement['version']?.toString() ?? '1';
    final safeName = '${employee}_${period}_v$version'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    return 'shift_pay_statement_$safeName';
  }

  Future<void> _downloadStatementCsv(
    Map<String, dynamic> statement,
  ) async {
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _statementFileName(statement),
        bytes: Uint8List.fromList(utf8.encode(_statementCsv(statement))),
        fileExtension: 'csv',
        mimeType: MimeType.custom,
        customMimeType: 'text/csv;charset=utf-8',
      );
      if (mounted) setState(() => _message = 'บันทึกไฟล์ CSV จาก snapshot แล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถบันทึกไฟล์ CSV ได้');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadStatementPdf(
    Map<String, dynamic> statement,
  ) async {
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      final bytes = await _exportService.pdf(statement);
      await FileSaver.instance.saveFile(
        name: _statementFileName(statement),
        bytes: bytes,
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) setState(() => _message = 'บันทึกไฟล์ PDF จาก snapshot แล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถสร้างหรือบันทึกไฟล์ PDF ได้ ตรวจสอบการเชื่อมต่อแล้วลองอีกครั้ง');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
                            subtitle: Text(_lineSubtitle(line)),
                            trailing: Text(
                              '${line is Map ? line['amount'] ?? '' : ''} ${statement['currency_code']}',
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () => _copyStatementCsv(statement),
                                  icon: const Icon(Icons.content_copy),
                                  label: const Text('คัดลอก CSV'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () => _downloadStatementCsv(statement),
                                  icon: const Icon(Icons.download_outlined),
                                  label: const Text('ดาวน์โหลด CSV'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () => _downloadStatementPdf(statement),
                                  icon: const Icon(Icons.picture_as_pdf_outlined),
                                  label: const Text('ดาวน์โหลด PDF'),
                                ),
                              ],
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

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';
import '../../infrastructure/shift_pay_statement_export_service.dart';

/// Read-only self-service access to statements issued for the signed-in member.
class ShiftPayEmployeeStatementCard extends StatefulWidget {
  const ShiftPayEmployeeStatementCard({super.key, required this.apiClient});

  final ShiftTransactionApiClient apiClient;

  @override
  State<ShiftPayEmployeeStatementCard> createState() =>
      _ShiftPayEmployeeStatementCardState();
}

class _ShiftPayEmployeeStatementCardState
    extends State<ShiftPayEmployeeStatementCard> {
  final _periodController = TextEditingController();
  final _exportService = ShiftPayStatementExportService();
  List<ShiftTransactionOrganizationSnapshot> _organizations = const [];
  List<Map<String, dynamic>> _statements = const [];
  String? _organizationId;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _message;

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
      final all = await widget.apiClient.listOrganizations();
      final eligible = all
          .where((item) => item.employeeId.trim().isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _organizations = eligible;
        if (!eligible.any((item) => item.id == _organizationId)) {
          _organizationId = eligible.isEmpty ? null : eligible.first.id;
        }
      });
      await _loadStatements();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadStatements() async {
    final organizationId = _organizationId;
    if (organizationId == null) {
      if (mounted) setState(() => _statements = const []);
      return;
    }
    final period = _periodController.text.trim();
    if (!_validPeriod(period)) {
      if (mounted) setState(() => _error = 'กรุณาระบุเดือนในรูปแบบ YYYY-MM');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final statements = await widget.apiClient.listMyMonthlyStatements(
        organizationId: organizationId,
        period: period,
      );
      if (mounted) setState(() => _statements = statements);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _validPeriod(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2}).firstMatch(value);
    if (match == null) return false;
    final month = int.tryParse(match.group(2)!);
    return month != null && month >= 1 && month <= 12;
  }

  String _fileName(Map<String, dynamic> statement, String extension) {
    final employee = statement['employee_id']?.toString() ?? 'employee';
    final period = statement['period_start']?.toString() ?? 'period';
    final version = statement['version']?.toString() ?? '1';
    final safe = '${employee}_${period}_v$version'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    return 'my_shift_pay_statement_$safe.$extension';
  }

  Future<void> _copyCsv(Map<String, dynamic> statement) async {
    await Clipboard.setData(ClipboardData(text: _exportService.csv(statement)));
    if (mounted) setState(() => _message = 'คัดลอก CSV จากใบสรุปของคุณแล้ว');
  }

  Future<void> _downloadCsv(Map<String, dynamic> statement) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _fileName(statement, 'csv').replaceAll('.csv', ''),
        bytes: Uint8List.fromList(utf8.encode(_exportService.csv(statement))),
        fileExtension: 'csv',
        mimeType: MimeType.custom,
        customMimeType: 'text/csv;charset=utf-8',
      );
      if (mounted) setState(() => _message = 'บันทึกไฟล์ CSV แล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถบันทึกไฟล์ CSV ได้');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadPdf(Map<String, dynamic> statement) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _fileName(statement, 'pdf').replaceAll('.pdf', ''),
        bytes: await _exportService.pdf(statement),
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) setState(() => _message = 'บันทึกไฟล์ PDF แล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถสร้างหรือบันทึก PDF ได้');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) return error.message;
    return 'ไม่สามารถอ่านใบสรุปค่าตอบแทนของคุณได้ กรุณาลองอีกครั้ง';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
          title: Text('ใบสรุปค่าตอบแทนของฉัน'),
          subtitle: Text('เชื่อมต่อ Backend เพื่ออ่านใบสรุปที่ออกแล้ว'),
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
              leading: CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
              title: Text('ใบสรุปค่าตอบแทนของฉัน'),
              subtitle: Text('อ่านได้เฉพาะใบสรุปที่ออกให้รหัสพนักงานของบัญชีนี้'),
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_organizations.isEmpty && !_loading)
              const Text('บัญชีนี้ยังไม่มีหน่วยงานหรือรหัสพนักงานที่ใช้งานได้')
            else if (_organizations.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey(_organizationId),
                initialValue: _organizationId,
                decoration: const InputDecoration(
                  labelText: 'หน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final organization in _organizations)
                    DropdownMenuItem(
                      value: organization.id,
                      child: Text(organization.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        setState(() {
                          _organizationId = value;
                          _statements = const [];
                        });
                        _loadStatements();
                      },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _periodController,
                      decoration: const InputDecoration(
                        labelText: 'เดือน (YYYY-MM)',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _loadStatements(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'โหลดใบสรุป',
                    onPressed: _loading || _saving ? null : _loadStatements,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_statements.isEmpty && !_loading)
                const Text('ยังไม่มีใบสรุปที่ออกให้คุณในเดือนนี้')
              else
                for (final statement in _statements)
                  ExpansionTile(
                    key: ValueKey(statement['id']),
                    title: Text('${statement['period_start']} • ฉบับที่ ${statement['version']}'),
                    subtitle: Text('${statement['total_amount']} ${statement['currency_code']}'),
                    children: [
                      for (final line in ((statement['snapshot'] is Map)
                              ? ((statement['snapshot'] as Map)['lines'] as List? ?? const [])
                              : const <dynamic>[]))
                        ListTile(
                          dense: true,
                          title: Text(line is Map
                              ? (line['line_type'] ?? line['shift_type_id'] ?? 'รายการ').toString()
                              : 'รายการ'),
                          subtitle: Text(line is Map
                              ? [line['date'], line['shift_code'], line['actual_hours']]
                                  .where((value) => value != null && value.toString().isNotEmpty)
                                  .join(' • ')
                              : ''),
                          trailing: Text('${line is Map ? line['amount'] ?? '' : ''} ${statement['currency_code']}'),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _copyCsv(statement),
                              icon: const Icon(Icons.content_copy),
                              label: const Text('คัดลอก CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _downloadCsv(statement),
                              icon: const Icon(Icons.download_outlined),
                              label: const Text('ดาวน์โหลด CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _downloadPdf(statement),
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              label: const Text('ดาวน์โหลด PDF'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
              ),
          ],
        ),
      ),
    );
  }
}
).firstMatch(value);
    if (match == null) return false;
    final month = int.tryParse(match.group(2)!);
    return month != null && month >= 1 && month <= 12;
  }

  String _fileName(Map<String, dynamic> statement, String extension) {
    final employee = statement['employee_id']?.toString() ?? 'employee';
    final period = statement['period_start']?.toString() ?? 'period';
    final version = statement['version']?.toString() ?? '1';
    final safe = '${employee}_${period}_v$version'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    return 'my_shift_pay_statement_$safe.$extension';
  }

  Future<void> _copyCsv(Map<String, dynamic> statement) async {
    await Clipboard.setData(ClipboardData(text: _exportService.csv(statement)));
    if (mounted) setState(() => _message = 'คัดลอก CSV จากใบสรุปของคุณแล้ว');
  }

  Future<void> _downloadCsv(Map<String, dynamic> statement) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _fileName(statement, 'csv').replaceAll('.csv', ''),
        bytes: Uint8List.fromList(utf8.encode(_exportService.csv(statement))),
        fileExtension: 'csv',
        mimeType: MimeType.custom,
        customMimeType: 'text/csv;charset=utf-8',
      );
      if (mounted) setState(() => _message = 'บันทึกไฟล์ CSV แล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถบันทึกไฟล์ CSV ได้');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadPdf(Map<String, dynamic> statement) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _fileName(statement, 'pdf').replaceAll('.pdf', ''),
        bytes: await _exportService.pdf(statement),
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) setState(() => _message = 'บันทึกไฟล์ PDF แล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถสร้างหรือบันทึก PDF ได้');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) return error.message;
    return 'ไม่สามารถอ่านใบสรุปค่าตอบแทนของคุณได้ กรุณาลองอีกครั้ง';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
          title: Text('ใบสรุปค่าตอบแทนของฉัน'),
          subtitle: Text('เชื่อมต่อ Backend เพื่ออ่านใบสรุปที่ออกแล้ว'),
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
              leading: CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
              title: Text('ใบสรุปค่าตอบแทนของฉัน'),
              subtitle: Text('อ่านได้เฉพาะใบสรุปที่ออกให้รหัสพนักงานของบัญชีนี้'),
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_organizations.isEmpty && !_loading)
              const Text('บัญชีนี้ยังไม่มีหน่วยงานหรือรหัสพนักงานที่ใช้งานได้')
            else if (_organizations.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey(_organizationId),
                initialValue: _organizationId,
                decoration: const InputDecoration(
                  labelText: 'หน่วยงาน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final organization in _organizations)
                    DropdownMenuItem(
                      value: organization.id,
                      child: Text(organization.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        setState(() {
                          _organizationId = value;
                          _statements = const [];
                        });
                        _loadStatements();
                      },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _periodController,
                      decoration: const InputDecoration(
                        labelText: 'เดือน (YYYY-MM)',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _loadStatements(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'โหลดใบสรุป',
                    onPressed: _loading || _saving ? null : _loadStatements,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_statements.isEmpty && !_loading)
                const Text('ยังไม่มีใบสรุปที่ออกให้คุณในเดือนนี้')
              else
                for (final statement in _statements)
                  ExpansionTile(
                    key: ValueKey(statement['id']),
                    title: Text('${statement['period_start']} • ฉบับที่ ${statement['version']}'),
                    subtitle: Text('${statement['total_amount']} ${statement['currency_code']}'),
                    children: [
                      for (final line in ((statement['snapshot'] is Map)
                              ? ((statement['snapshot'] as Map)['lines'] as List? ?? const [])
                              : const <dynamic>[]))
                        ListTile(
                          dense: true,
                          title: Text(line is Map
                              ? (line['line_type'] ?? line['shift_type_id'] ?? 'รายการ').toString()
                              : 'รายการ'),
                          subtitle: Text(line is Map
                              ? [line['date'], line['shift_code'], line['actual_hours']]
                                  .where((value) => value != null && value.toString().isNotEmpty)
                                  .join(' • ')
                              : ''),
                          trailing: Text('${line is Map ? line['amount'] ?? '' : ''} ${statement['currency_code']}'),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _copyCsv(statement),
                              icon: const Icon(Icons.content_copy),
                              label: const Text('คัดลอก CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _downloadCsv(statement),
                              icon: const Icon(Icons.download_outlined),
                              label: const Text('ดาวน์โหลด CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _downloadPdf(statement),
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              label: const Text('ดาวน์โหลด PDF'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
              ),
          ],
        ),
      ),
    );
  }
}

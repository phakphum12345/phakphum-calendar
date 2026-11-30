import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';
import '../../infrastructure/shift_pay_statement_export_service.dart';

/// Personal-only estimate history and entry capture.
///
/// Every value submitted by this card is user-entered. The resulting record is
/// deliberately labeled as an estimate, never as approved organization payroll.
class ShiftPayPersonalEstimateCard extends StatefulWidget {
  const ShiftPayPersonalEstimateCard({
    super.key,
    required this.apiClient,
  });

  final ShiftTransactionApiClient apiClient;

  @override
  State<ShiftPayPersonalEstimateCard> createState() =>
      _ShiftPayPersonalEstimateCardState();
}

class _ShiftPayPersonalEstimateCardState
    extends State<ShiftPayPersonalEstimateCard> {
  final _periodController = TextEditingController();
  final _dateController = TextEditingController();
  final _shiftTypeController = TextEditingController();
  final _unitsController = TextEditingController(text: '1.0000');
  final _hoursController = TextEditingController();
  final _taskController = TextEditingController();
  final _statementExportService = ShiftPayStatementExportService();
  List<Map<String, dynamic>> _profiles = const [];
  List<Map<String, dynamic>> _estimates = const [];
  List<Map<String, dynamic>> _statements = const [];
  final List<Map<String, dynamic>> _workItems = [];
  String? _profileId;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _message;

  Map<String, dynamic>? get _profile {
    for (final profile in _profiles) {
      if (profile['id']?.toString() == _profileId) return profile;
    }
    return null;
  }

  String get _basis => _profile?['compensation_basis']?.toString() ?? '';

  bool get _isMonthlySalary => _basis == 'monthly_salary';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _periodController.text = _monthText(now);
    _dateController.text = _dateText(now);
    _load();
  }

  @override
  void dispose() {
    _periodController.dispose();
    _dateController.dispose();
    _shiftTypeController.dispose();
    _unitsController.dispose();
    _hoursController.dispose();
    _taskController.dispose();
    super.dispose();
  }

  String _monthText(DateTime value) =>
      '${value.year.toString().padLeft(4, "0")}-${value.month.toString().padLeft(2, "0")}';

  String _dateText(DateTime value) =>
      '${_monthText(value)}-${value.day.toString().padLeft(2, "0")}';

  bool _validPeriod(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
    if (match == null) return false;
    final month = int.tryParse(match.group(2)!);
    return month != null && month >= 1 && month <= 12;
  }

  bool _validDateInPeriod(String value, String period) {
    final date = DateTime.tryParse(value);
    return date != null &&
        _dateText(date) == value &&
        value.startsWith('$period-');
  }

  Future<void> _load() async {
    if (!widget.apiClient.isConfigured) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profiles = await widget.apiClient.listEmploymentProfiles();
      final personalProfiles = profiles
          .where((profile) => profile['organization_id'] == null)
          .toList(growable: false);
      final estimates = await widget.apiClient.listPersonalShiftPayEstimates(
        period: _periodController.text.trim(),
      );
      final statements = await widget.apiClient.listPersonalShiftPayStatements(
        period: _periodController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _profiles = personalProfiles;
        if (!personalProfiles.any(
          (profile) => profile['id']?.toString() == _profileId,
        )) {
          _profileId = personalProfiles.isEmpty
              ? null
              : personalProfiles.first['id']?.toString();
        }
        _estimates = estimates;
        _statements = statements;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadEstimates() async {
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
      final estimates = await widget.apiClient.listPersonalShiftPayEstimates(
        period: period,
      );
      final statements = await widget.apiClient.listPersonalShiftPayStatements(
        period: period,
      );
      if (mounted) {
        setState(() {
          _estimates = estimates;
          _statements = statements;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _addWorkItem() {
    final period = _periodController.text.trim();
    final date = _dateController.text.trim();
    if (!_validPeriod(period) || !_validDateInPeriod(date, period)) {
      setState(() => _error = 'วันที่ของรายการต้องอยู่ในเดือน YYYY-MM ที่เลือก');
      return;
    }
    final item = <String, dynamic>{'date': date};
    final shiftType = _shiftTypeController.text.trim();
    if (shiftType.isNotEmpty) item['shift_type_id'] = shiftType;

    if (_basis == 'hourly') {
      final hours = _hoursController.text.trim();
      final parsedHours = double.tryParse(hours);
      if (parsedHours == null ||
          !parsedHours.isFinite ||
          parsedHours <= 0 ||
          parsedHours > 24) {
        setState(() => _error = 'กรุณาระบุชั่วโมงทำงานจริงระหว่าง 0 ถึง 24');
        return;
      }
      item['actual_hours'] = hours;
    } else if (_basis == 'per_shift' ||
        _basis == 'daily' ||
        _basis == 'per_task') {
      final units = _unitsController.text.trim();
      final parsedUnits = double.tryParse(units);
      final unitsRequired = _basis != 'per_shift';
      if ((unitsRequired && units.isEmpty) ||
          (units.isNotEmpty &&
              (parsedUnits == null ||
                  !parsedUnits.isFinite ||
                  parsedUnits <= 0 ||
                  parsedUnits > 1000))) {
        setState(() => _error = 'กรุณาระบุจำนวนหน่วยให้มากกว่า 0 และไม่เกิน 1000');
        return;
      }
      if (units.isNotEmpty) item['units'] = units;
      if (_basis == 'per_task') {
        final task = _taskController.text.trim();
        if (task.isEmpty) {
          setState(() => _error = 'กรุณาระบุรายละเอียดงานสำหรับค่าตอบแทนต่อชิ้นงาน');
          return;
        }
        item['task_description'] = task;
      }
    } else {
      setState(() => _error = 'ประเภทค่าตอบแทนนี้ยังไม่รองรับในหน้าประมาณการ');
      return;
    }

    setState(() {
      _workItems.add(Map<String, dynamic>.unmodifiable(item));
      _error = null;
      _message = 'เพิ่มรายการประมาณการแล้ว';
    });
  }

  Future<void> _createEstimate() async {
    final profile = _profile;
    final period = _periodController.text.trim();
    if (profile == null) {
      setState(() => _error = 'กรุณาเลือกโปรไฟล์ค่าตอบแทนส่วนตัว');
      return;
    }
    if (!_validPeriod(period)) {
      setState(() => _error = 'กรุณาระบุเดือนในรูปแบบ YYYY-MM');
      return;
    }
    if (!_isMonthlySalary && _workItems.isEmpty) {
      setState(() => _error = 'กรุณาเพิ่มรายการทำงานที่ต้องการประมาณการ');
      return;
    }
    if (_isMonthlySalary && _workItems.isNotEmpty) {
      setState(() => _error = 'เงินเดือนใช้ยอดเต็มเดือนจากโปรไฟล์โดยไม่เพิ่มรายการเวร');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      final profileId = profile['id'].toString();
      final key =
          'personal-estimate-$profileId-$period-${DateTime.now().microsecondsSinceEpoch}';
      await widget.apiClient.createPersonalShiftPayEstimate(
        profileId: profileId,
        period: period,
        workItems: List<Map<String, dynamic>>.unmodifiable(_workItems),
        idempotencyKey: key,
      );
      await _loadEstimates();
      if (!mounted) return;
      setState(() {
        _workItems.clear();
        _message = 'บันทึกประมาณการส่วนตัวแล้ว (ไม่ใช่ใบรับรองเงินเดือนจากหน่วยงาน)';
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _issuePersonalStatement(Map<String, dynamic> estimate) async {
    final estimateId = estimate['id']?.toString();
    if (estimateId == null || estimateId.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.apiClient.issuePersonalShiftPayStatement(
        estimateId: estimateId,
        idempotencyKey: 'personal-statement-$estimateId',
      );
      await _loadEstimates();
      if (mounted) {
        setState(() => _message = 'ออกเอกสารสรุปส่วนตัวแล้ว (ไม่ใช่ payroll ที่องค์กรอนุมัติ)');
      }
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Map<String, dynamic>> _correctionEstimates(
    Map<String, dynamic> statement,
  ) {
    final profileId = statement['profile_id']?.toString();
    final periodStart = statement['period_start']?.toString();
    return _estimates.where((estimate) {
      if (estimate['profile_id']?.toString() != profileId ||
          estimate['period_start']?.toString() != periodStart) {
        return false;
      }
      final estimateId = estimate['id']?.toString();
      return estimateId != null &&
          !_statements.any(
            (item) => item['estimate_id']?.toString() == estimateId,
          );
    }).toList(growable: false);
  }

  bool _isLatestPersonalStatement(Map<String, dynamic> statement) {
    final profileId = statement['profile_id']?.toString();
    final periodStart = statement['period_start']?.toString();
    final version = int.tryParse(statement['version']?.toString() ?? '') ?? 0;
    return !_statements.any((item) {
      if (item['profile_id']?.toString() != profileId ||
          item['period_start']?.toString() != periodStart) {
        return false;
      }
      final otherVersion =
          int.tryParse(item['version']?.toString() ?? '') ?? 0;
      return otherVersion > version;
    });
  }

  Future<void> _correctPersonalStatement(
    Map<String, dynamic> statement,
  ) async {
    final options = _correctionEstimates(statement);
    if (options.isEmpty || !_isLatestPersonalStatement(statement)) return;
    final correction = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _PersonalStatementCorrectionDialog(estimates: options),
    );
    if (correction == null) return;

    final statementId = statement['id']?.toString();
    final estimateId = correction['estimate_id'];
    if (statementId == null || estimateId == null) return;
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      final correctedStatement =
          await widget.apiClient.correctPersonalShiftPayStatement(
        statementId: statementId,
        estimateId: estimateId,
        reason: correction['reason']!,
        idempotencyKey:
            'personal-statement-correction-$statementId-$estimateId',
      );
      await _loadEstimates();
      if (mounted) {
        setState(() {
          // The correction response is the authoritative newly-issued version.
          // Keep it visible even when the list endpoint is briefly stale after
          // the write; retain all earlier immutable versions in history.
          final correctedId = correctedStatement['id']?.toString();
          if (correctedId != null &&
              !_statements.any(
                (item) => item['id']?.toString() == correctedId,
              )) {
            _statements = List<Map<String, dynamic>>.unmodifiable([
              ..._statements,
              correctedStatement,
            ]);
          }
          _message = 'สร้างเอกสารส่วนตัวฉบับแก้ไขแล้ว โดยยังเก็บฉบับเดิมไว้';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _personalStatementFileName(
    Map<String, dynamic> statement,
    String extension,
  ) {
    final id = statement['id']?.toString() ?? 'statement';
    final period = statement['period_start']?.toString() ?? 'period';
    final version = statement['version']?.toString() ?? '1';
    final safe = '${period}_v${version}_$id'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    return 'personal_shift_pay_statement_$safe.$extension';
  }

  Future<void> _downloadPersonalStatementCsv(
    Map<String, dynamic> statement,
  ) async {
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _personalStatementFileName(statement, 'csv').replaceAll('.csv', ''),
        bytes: Uint8List.fromList(
          utf8.encode(_statementExportService.csv(statement)),
        ),
        fileExtension: 'csv',
        mimeType: MimeType.custom,
        customMimeType: 'text/csv;charset=utf-8',
      );
      if (mounted) setState(() => _message = 'บันทึก CSV ของเอกสารส่วนตัวแล้ว');
    } catch (_) {
      if (mounted) setState(() => _error = 'ไม่สามารถบันทึก CSV ของเอกสารส่วนตัวได้');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadPersonalStatementPdf(
    Map<String, dynamic> statement,
  ) async {
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await FileSaver.instance.saveFile(
        name: _personalStatementFileName(statement, 'pdf').replaceAll('.pdf', ''),
        bytes: await _statementExportService.pdf(statement),
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) setState(() => _message = 'บันทึก PDF ของเอกสารส่วนตัวแล้ว');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'ไม่สามารถสร้างหรือบันทึก PDF ได้ กรุณาตรวจสอบการเชื่อมต่อเพื่อโหลดฟอนต์ภาษาไทย');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _isEstimateIssued(Map<String, dynamic> estimate) {
    final estimateId = estimate['id']?.toString();
    return _statements.any(
      (statement) => statement['estimate_id']?.toString() == estimateId,
    );
  }

  bool _hasStatementForEstimate(Map<String, dynamic> estimate) {
    final estimateId = estimate['id']?.toString();
    final profileId = estimate['profile_id']?.toString();
    final periodStart = estimate['period_start']?.toString();
    return _statements.any((statement) {
      if (statement['estimate_id']?.toString() == estimateId) return true;
      return statement['profile_id']?.toString() == profileId &&
          statement['period_start']?.toString() == periodStart;
    });
  }

  String _statementTitle(Map<String, dynamic> statement) {
    final period = statement['period_start']?.toString() ?? '';
    final total = statement['total_amount']?.toString() ?? '0.0000';
    final currency = statement['currency_code']?.toString() ?? '';
    final version = statement['version']?.toString() ?? '1';
    return '$period • $total $currency • v$version';
  }

  String _statementSubtitle(Map<String, dynamic> statement) {
    const label = 'เอกสารส่วนตัวเท่านั้น • ไม่ใช่ payroll ที่องค์กรอนุมัติ';
    final reason = statement['correction_reason']?.toString();
    if (reason == null || reason.isEmpty) return label;
    return '$label • $reason';
  }

  String _friendlyError(Object error) {
    if (error is ShiftTransactionApiException) return error.message;
    return 'ไม่สามารถอ่านหรือบันทึกประมาณการส่วนตัวได้ กรุณาลองอีกครั้ง';
  }

  String _profileLabel(Map<String, dynamic> profile) {
    final employee = profile['employee_id']?.toString() ?? 'Personal';
    final basis = profile['compensation_basis']?.toString() ?? '';
    final rate = profile['base_amount']?.toString() ?? '';
    final currency = profile['currency_code']?.toString() ?? '';
    return '$employee • $basis • $rate $currency';
  }

  String _workItemLabel(Map<String, dynamic> item) {
    final date = item['date']?.toString() ?? '';
    final shiftType = item['shift_type_id']?.toString() ?? _basis;
    return '$date • $shiftType';
  }

  String _estimateTitle(Map<String, dynamic> estimate) {
    final period = estimate['period_start']?.toString() ?? '';
    final total = estimate['total_amount']?.toString() ?? '0.0000';
    final currency = estimate['currency_code']?.toString() ?? '';
    return '$period • $total $currency';
  }

  String _estimateSubtitle(Map<String, dynamic> estimate) {
    final lineCount = estimate['line_count']?.toString() ?? '0';
    return 'ประมาณการเท่านั้น • $lineCount รายการ • ไม่ใช่ payroll ที่องค์กรอนุมัติ';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.calculate_outlined)),
          title: Text('ประมาณการค่าตอบแทนส่วนตัว'),
          subtitle: Text('ตั้งค่า Backend API ก่อนใช้การบันทึกประมาณการส่วนตัว'),
        ),
      );
    }

    final profile = _profile;
    final basis = _basis;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.calculate_outlined)),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'ประมาณการค่าตอบแทนส่วนตัว',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'โหลดใหม่',
                  onPressed: _loading || _saving ? null : _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'ข้อมูลที่กรอกเองเพื่อประเมินเท่านั้น ไม่ใช่ใบสรุปเงินเดือนที่องค์กรอนุมัติ และไม่ใช่หลักฐานการจ่ายเงิน',
            ),
            const SizedBox(height: 12),
            if (_profiles.isEmpty && !_loading)
              const Text('ยังไม่มีโปรไฟล์ค่าตอบแทนส่วนตัว กรุณาสร้างโปรไฟล์ในส่วน Employment Profile ก่อน')
            else if (_profiles.isNotEmpty)
              DropdownButtonFormField<String>(
                key: ValueKey(_profileId),
                initialValue: _profileId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'โปรไฟล์ค่าตอบแทนส่วนตัว',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final item in _profiles)
                    DropdownMenuItem<String>(
                      value: item['id'].toString(),
                      child: Text(
                        _profileLabel(item),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        _profileId = value;
                        _workItems.clear();
                        _message = null;
                        _error = null;
                      }),
              ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('personal-estimate-period'),
              controller: _periodController,
              decoration: const InputDecoration(
                labelText: 'เดือน (YYYY-MM)',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _loadEstimates(),
            ),
            if (profile != null && _isMonthlySalary) ...[
              const SizedBox(height: 8),
              const Text(
                'ใช้ยอดเงินเดือนเต็มเดือนจากโปรไฟล์เท่านั้น ยังไม่มีการเฉลี่ยเงินเดือนสำหรับเดือนที่เริ่มหรือสิ้นสุดระหว่างเดือน',
              ),
            ],
            if (profile != null && !_isMonthlySalary) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('personal-estimate-date'),
                controller: _dateController,
                decoration: const InputDecoration(
                  labelText: 'วันที่ทำงาน (YYYY-MM-DD)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('personal-estimate-shift-type'),
                controller: _shiftTypeController,
                decoration: const InputDecoration(
                  labelText: 'รหัสประเภทเวร (ไม่บังคับ)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              if (basis == 'hourly')
                TextField(
                  key: const ValueKey('personal-estimate-hours'),
                  controller: _hoursController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'ชั่วโมงทำงานจริงที่กรอกเอง',
                    border: OutlineInputBorder(),
                  ),
                )
              else ...[
                TextField(
                  key: const ValueKey('personal-estimate-units'),
                  controller: _unitsController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: basis == 'per_shift'
                        ? 'จำนวนเวร (เว้นว่าง = 1 เวร)'
                        : basis == 'daily'
                        ? 'จำนวนหน่วยวันทำงาน'
                        : 'จำนวนหน่วยงาน',
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (basis == 'per_task') ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('personal-estimate-task'),
                    controller: _taskController,
                    decoration: const InputDecoration(
                      labelText: 'รายละเอียดงานที่ผู้ใช้รายงาน',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _saving ? null : _addWorkItem,
                icon: const Icon(Icons.add),
                label: const Text('เพิ่มรายการ'),
              ),
              for (var index = 0; index < _workItems.length; index++)
                ListTile(
                  dense: true,
                  title: Text(_workItemLabel(_workItems[index])),
                  subtitle: Text(
                    _workItems[index]['actual_hours']?.toString() ??
                        _workItems[index]['units']?.toString() ??
                        '1.0000',
                  ),
                  trailing: IconButton(
                    tooltip: 'ลบรายการประมาณการ',
                    onPressed: _saving
                        ? null
                        : () => setState(() => _workItems.removeAt(index)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _saving || _loading || profile == null
                  ? null
                  : _createEstimate,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('บันทึกประมาณการ'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _loading || _saving ? null : _loadEstimates,
              child: const Text('โหลดประวัติประมาณการ'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            ],
            const Divider(height: 24),
            const Text(
              'ประวัติประมาณการส่วนตัว',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            if (_estimates.isEmpty && !_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('ยังไม่มีประมาณการในเดือนที่เลือก'),
              ),
            for (final estimate in _estimates)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(_estimateTitle(estimate)),
                subtitle: Text(_estimateSubtitle(estimate)),
                trailing: TextButton(
                  onPressed: _saving || _hasStatementForEstimate(estimate)
                      ? null
                      : () => _issuePersonalStatement(estimate),
                  child: Text(
                    _isEstimateIssued(estimate)
                        ? 'ออกเอกสารแล้ว'
                        : _hasStatementForEstimate(estimate)
                        ? 'ใช้แก้ไขได้'
                        : 'ออกเอกสารส่วนตัว',
                  ),
                ),
              ),
            const Divider(height: 24),
            const Text(
              'เอกสารสรุปส่วนตัว',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const Text(
              'เอกสารนี้เก็บจากประมาณการที่คุณกรอกเอง ไม่ใช่ใบรับรองเงินเดือนหรือยอดที่องค์กรอนุมัติ',
            ),
            if (_statements.isEmpty && !_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('ยังไม่มีเอกสารสรุปส่วนตัวในเดือนที่เลือก'),
              ),
            for (final statement in _statements)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.description_outlined),
                      title: Text(_statementTitle(statement)),
                      subtitle: Text(_statementSubtitle(statement)),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _downloadPersonalStatementCsv(statement),
                          icon: const Icon(Icons.table_view_outlined),
                          label: const Text('ดาวน์โหลด CSV'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _downloadPersonalStatementPdf(statement),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('ดาวน์โหลด PDF'),
                        ),
                        if (_isLatestPersonalStatement(statement) &&
                            _correctionEstimates(statement).isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _correctPersonalStatement(statement),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('แก้ไขเอกสาร'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            if (_loading) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}


/// Owns the correction form controller for the full dialog route lifecycle.
/// The route may animate out after [showDialog] completes, so the controller
/// must not be disposed by the caller immediately after Navigator.pop.
class _PersonalStatementCorrectionDialog extends StatefulWidget {
  const _PersonalStatementCorrectionDialog({required this.estimates});

  final List<Map<String, dynamic>> estimates;

  @override
  State<_PersonalStatementCorrectionDialog> createState() =>
      _PersonalStatementCorrectionDialogState();
}

class _PersonalStatementCorrectionDialogState
    extends State<_PersonalStatementCorrectionDialog> {
  late final TextEditingController _reasonController;
  late String _selectedEstimateId;

  @override
  void initState() {
    super.initState();
    _reasonController = TextEditingController();
    _selectedEstimateId = widget.estimates.first['id'].toString();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String _estimateLabel(Map<String, dynamic> estimate) {
    final period = estimate['period_start']?.toString() ?? '';
    final total = estimate['total_amount']?.toString() ?? '0.0000';
    final currency = estimate['currency_code']?.toString() ?? '';
    return '$period • $total $currency';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('แก้ไขเอกสารสรุปส่วนตัว'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'เลือกประมาณการใหม่ของโปรไฟล์และเดือนเดิม พร้อมระบุเหตุผล การแก้ไขจะสร้างฉบับใหม่และเก็บฉบับเดิมไว้',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedEstimateId,
              decoration: const InputDecoration(
                labelText: 'ประมาณการฉบับใหม่',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final estimate in widget.estimates)
                  DropdownMenuItem(
                    value: estimate['id'].toString(),
                    child: Text(
                      _estimateLabel(estimate),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedEstimateId = value);
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('personal-statement-correction-reason'),
              controller: _reasonController,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'เหตุผลในการแก้ไข',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('ยกเลิก'),
        ),
        FilledButton(
          onPressed: _reasonController.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop({
                    'estimate_id': _selectedEstimateId,
                    'reason': _reasonController.text.trim(),
                  }),
          child: const Text('สร้างฉบับแก้ไข'),
        ),
      ],
    );
  }
}

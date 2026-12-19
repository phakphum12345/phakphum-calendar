import 'dart:async';

import 'package:flutter/material.dart';

import '../../../domain/entities/shift_template.dart';
import '../../configuration/domain/configuration_sync_metadata.dart';
import '../../../l10n/l10n.dart';
import '../application/shift_template_controller.dart';

/// Material 3 editor for persistent shift templates.
class ShiftTemplatesPage extends StatefulWidget {
  const ShiftTemplatesPage({required this.controllerFactory, super.key});

  final ShiftTemplateController Function() controllerFactory;

  @override
  State<ShiftTemplatesPage> createState() => _ShiftTemplatesPageState();
}

class _ShiftTemplatesPageState extends State<ShiftTemplatesPage> {
  late final controller = widget.controllerFactory();

  @override
  void initState() {
    super.initState();
    unawaited(controller.load());
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(context.l10n.shiftTemplates)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: controller.loading ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(context.l10n.addShiftTemplate),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(context.l10n.shiftTemplatesDescription),
          if (controller.supportsRevisionHistory) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: controller.loading ? null : _viewRevisionHistory,
                icon: const Icon(Icons.history),
                label: const Text('ประวัติเวอร์ชันและกู้คืน'),
              ),
            ),
          ],
          if (controller.migrationCandidate.isNotEmpty) ...[
            const SizedBox(height: 12),
            MaterialBanner(
              content: Text(
                'พบข้อมูลเวรเดิมในอุปกรณ์ ${controller.migrationCandidate.length} รายการ '
                'ตรวจสอบรายละเอียดก่อนย้ายไปยังบัญชีที่ลงชื่อเข้าใช้',
              ),
              actions: [
                TextButton(
                  onPressed: controller.loading ? null : _reviewMigration,
                  child: const Text('ตรวจสอบและย้ายข้อมูล'),
                ),
              ],
            ),
          ],
          if (controller.syncMetadata?.state == ConfigurationSyncState.conflict ||
              controller.syncMetadata?.state == ConfigurationSyncState.ambiguousWrite) ...[
            const SizedBox(height: 12),
            MaterialBanner(
              content: Text(
                controller.syncMetadata?.state == ConfigurationSyncState.ambiguousWrite
                    ? 'ผลการบันทึกยังไม่แน่ชัด ระบบจะไม่ส่งข้อมูลซ้ำเอง กรุณาตรวจสอบสถานะกับเซิร์ฟเวอร์'
                    : 'ข้อมูลเวรในเครื่องและเซิร์ฟเวอร์ไม่ตรงกัน ข้อมูลยังไม่ถูกเขียนทับ กรุณาเลือกฝั่งที่ต้องการใช้',
              ),
              actions: [
                if (controller.syncMetadata?.state == ConfigurationSyncState.ambiguousWrite)
                  TextButton(
                    onPressed: controller.loading ? null : _recoverAmbiguousWrite,
                    child: const Text('ตรวจสอบผลการบันทึก'),
                  ),
                TextButton(
                  onPressed: controller.loading ? null : _reviewConflict,
                  child: const Text('เปรียบเทียบและเลือกข้อมูล'),
                ),
              ],
            ),
          ],
          if (controller.loading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (controller.error case final error?) ...[
            const SizedBox(height: 12),
            MaterialBanner(
              content: Text(error),
              actions: [
                TextButton(
                  onPressed: controller.load,
                  child: Text(context.l10n.retry),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          for (final template in controller.templates)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(template.color),
                    child: Text(template.code),
                  ),
                  title: Text(template.name),
                  subtitle: Text(
                    '${_time(template.startTime)}–${_time(template.endTime)}'
                    '${template.overnight ? ' • ${context.l10n.overnight}' : ''}'
                    ' • ${_hours(template.workingHours)} h'
                    '${template.location?.trim().isNotEmpty == true ? ' • ${template.location}' : ''}',
                  ),
                  trailing: PopupMenuButton<_TemplateAction>(
                    onSelected: (action) {
                      if (action == _TemplateAction.edit) {
                        unawaited(_edit(template));
                      } else {
                        unawaited(controller.deactivate(template));
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: _TemplateAction.edit,
                        child: Text(context.l10n.edit),
                      ),
                      if (template.active)
                        PopupMenuItem(
                          value: _TemplateAction.deactivate,
                          child: Text(context.l10n.deactivate),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _reviewMigration() async {
    final candidate = List<ShiftTemplate>.unmodifiable(
      controller.migrationCandidate,
    );
    if (candidate.isEmpty) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ตรวจสอบข้อมูลเวรเดิมก่อนย้าย'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('จะย้ายข้อมูล ${candidate.length} รายการไปยังบัญชีที่ลงชื่อเข้าใช้'),
              const SizedBox(height: 12),
              SizedBox(
                height: 260,
                child: ListView.builder(
                  itemCount: candidate.length,
                  itemBuilder: (context, index) {
                    final item = candidate[index];
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        backgroundColor: Color(item.color),
                        child: Text(item.code),
                      ),
                      title: Text(item.name),
                      subtitle: Text(
                        '${item.code} · ${_time(item.startTime)}–${_time(item.endTime)}'
                        ' · ${_hours(item.workingHours)} h · ${item.rate}',
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'ข้อมูลเดิมจะไม่ถูกลบ และจะไม่มีการย้ายจนกว่าจะยืนยัน',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ยืนยันการย้าย'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final succeeded = await controller.migrateLocalData(
      expectedTemplates: candidate,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          succeeded
              ? 'ย้ายข้อมูลเวรสำเร็จและตรวจสอบการบันทึกกับเซิร์ฟเวอร์แล้ว'
              : controller.error ?? 'ไม่สามารถย้ายข้อมูลได้',
        ),
      ),
    );
  }

  Future<void> _recoverAmbiguousWrite() async {
    final recovered = await controller.recoverAmbiguousWrite();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          recovered
              ? 'ยืนยันผลการบันทึกจากข้อมูลที่อ่านกลับจากเซิร์ฟเวอร์แล้ว'
              : controller.error ?? 'ยังยืนยันผลการบันทึกไม่ได้',
        ),
      ),
    );
  }

  Future<void> _reviewConflict() async {
    final loaded = await controller.loadRemoteConflictSnapshot();
    if (!mounted) return;
    if (!loaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(controller.error ?? 'อ่านข้อมูลจากเซิร์ฟเวอร์ไม่สำเร็จ')),
      );
      return;
    }
    final local = controller.templates;
    final remote = controller.remoteConflictSnapshot;
    final choice = await showDialog<_ShiftTemplateConflictChoice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('เปรียบเทียบการตั้งค่าเวร'),
        content: SizedBox(
          width: 560,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ในอุปกรณ์นี้: ${local.length} รายการ'),
              Text('บนเซิร์ฟเวอร์: ${remote.length} รายการ'),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  children: [
                    const Text('ข้อมูลในอุปกรณ์', style: TextStyle(fontWeight: FontWeight.w700)),
                    for (final item in local)
                      ListTile(
                        dense: true,
                        title: Text(item.name),
                        subtitle: Text('${item.code} · ${_time(item.startTime)}–${_time(item.endTime)}'),
                      ),
                    const Divider(),
                    const Text('ข้อมูลบนเซิร์ฟเวอร์', style: TextStyle(fontWeight: FontWeight.w700)),
                    for (final item in remote)
                      ListTile(
                        dense: true,
                        title: Text(item.name),
                        subtitle: Text('${item.code} · ${_time(item.startTime)}–${_time(item.endTime)}'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'เลือกข้อมูลเซิร์ฟเวอร์เพื่อแทนที่ Cache ในเครื่อง หรือเลือกข้อมูลในเครื่องเพื่อเขียนทับเวอร์ชันล่าสุดด้วย CAS',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              _ShiftTemplateConflictChoice.useRemote,
            ),
            child: const Text('ใช้ข้อมูลเซิร์ฟเวอร์'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              _ShiftTemplateConflictChoice.keepLocal,
            ),
            child: const Text('เก็บข้อมูลในเครื่อง'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final resolved = await controller.resolveSyncConflict(
      useRemote: choice == _ShiftTemplateConflictChoice.useRemote,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          resolved
              ? choice == _ShiftTemplateConflictChoice.useRemote
                  ? 'ใช้ข้อมูลจากเซิร์ฟเวอร์แล้ว'
                  : 'บันทึกข้อมูลในเครื่องเป็นเวอร์ชันใหม่แล้ว'
              : controller.error ?? 'แก้ไข Conflict ไม่สำเร็จ',
        ),
      ),
    );
  }

  Future<void> _viewRevisionHistory() async {
    final loaded = await controller.loadRevisionHistory();
    if (!mounted) return;
    if (!loaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(controller.error ?? 'โหลดประวัติเวอร์ชันไม่สำเร็จ')),
      );
      return;
    }
    final revisions = controller.revisionHistory;
    if (revisions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ยังไม่มีประวัติเวอร์ชันบนเซิร์ฟเวอร์')),
      );
      return;
    }
    final currentVersion = revisions
        .map((revision) => revision.version)
        .reduce((left, right) => left > right ? left : right);
    final selectedVersion = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ประวัติการตั้งค่าเวร'),
        content: SizedBox(
          width: 560,
          height: 380,
          child: ListView.builder(
            itemCount: revisions.length,
            itemBuilder: (context, index) {
              final revision = revisions[index];
              final isCurrent = revision.version == currentVersion;
              final templates = revision.payload['templates'];
              final count = templates is List ? templates.length : 0;
              return ListTile(
                leading: CircleAvatar(child: Text('v${revision.version}')),
                title: Text(isCurrent ? 'เวอร์ชัน ${revision.version} · ปัจจุบัน' : 'เวอร์ชัน ${revision.version}'),
                subtitle: Text('แก้ไขโดยบัญชี ${revision.actorUserId} · ${revision.createdAt} · $count รายการ'),
                trailing: isCurrent ? const Icon(Icons.check_circle_outline) : const Icon(Icons.restore),
                onTap: isCurrent ? null : () => Navigator.pop(dialogContext, revision.version),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.cancel),
          ),
        ],
      ),
    );
    if (selectedVersion == null || !mounted) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ยืนยันการกู้คืนเวอร์ชัน'),
        content: Text(
          'นำข้อมูลเวอร์ชัน $selectedVersion กลับมาใช้หรือไม่? ระบบจะบันทึกเป็นเวอร์ชันใหม่ด้วย CAS และเก็บประวัติเดิมไว้ทั้งหมด',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(context.l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ยืนยันกู้คืน')),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final restored = await controller.restoreRevision(
      version: selectedVersion,
      explicitlyApproved: true,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          restored
              ? 'กู้คืนเวอร์ชัน $selectedVersion แล้ว โดยสร้าง revision ใหม่และเก็บประวัติเดิมไว้'
              : controller.error ?? 'กู้คืนเวอร์ชันไม่สำเร็จ',
        ),
      ),
    );
  }

  Future<void> _edit([ShiftTemplate? template]) async {
    final value = await showDialog<ShiftTemplate>(
      context: context,
      builder: (context) => _ShiftTemplateDialog(
        template: template,
        nextOrder: controller.templates.length,
      ),
    );
    if (value != null) await controller.save(value);
  }

  String _time(Duration value) {
    final hours = value.inHours.remainder(24).toString().padLeft(2, '0');
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  String _hours(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';
}

enum _TemplateAction { edit, deactivate }

enum _ShiftTemplateConflictChoice { useRemote, keepLocal }

class _ShiftTemplateDialog extends StatefulWidget {
  const _ShiftTemplateDialog({this.template, required this.nextOrder});

  final ShiftTemplate? template;
  final int nextOrder;

  @override
  State<_ShiftTemplateDialog> createState() => _ShiftTemplateDialogState();
}

class _ShiftTemplateDialogState extends State<_ShiftTemplateDialog> {
  final formKey = GlobalKey<FormState>();
  late final code = TextEditingController(text: widget.template?.code ?? '');
  late final name = TextEditingController(text: widget.template?.name ?? '');
  late final shortName = TextEditingController(
    text: widget.template?.shortName ?? '',
  );
  late final location = TextEditingController(
    text: widget.template?.location ?? '',
  );
  late final workingHours = TextEditingController(
    text: '${widget.template?.workingHours ?? 8}',
  );
  late final rate = TextEditingController(
    text: '${widget.template?.rate ?? 0}',
  );
  late TimeOfDay start = _timeOfDay(
    widget.template?.startTime ?? const Duration(hours: 8),
  );
  late TimeOfDay end = _timeOfDay(
    widget.template?.endTime ?? const Duration(hours: 16),
  );
  late int color = widget.template?.color ?? 0xFF039BE5;

  @override
  void dispose() {
    code.dispose();
    name.dispose();
    shortName.dispose();
    location.dispose();
    workingHours.dispose();
    rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.template == null
          ? context.l10n.addShiftTemplate
          : context.l10n.editShiftTemplate,
    ),
    content: SizedBox(
      width: 520,
      child: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            children: [
              _requiredField(code, context.l10n.shiftCode),
              const SizedBox(height: 12),
              _requiredField(name, context.l10n.shiftName),
              const SizedBox(height: 12),
              _requiredField(shortName, context.l10n.shortName),
              const SizedBox(height: 12),
              TextFormField(
                controller: location,
                decoration: const InputDecoration(
                  labelText: 'สถานที่ / หน่วยงาน (ไม่บังคับ)',
                  helperText: 'ตั้งชื่อเวรและรหัสแยกตามสถานที่ได้',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickTime(true),
                      child: Text(
                        '${context.l10n.startTime}: ${start.format(context)}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickTime(false),
                      child: Text(
                        '${context.l10n.endTime}: ${end.format(context)}',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: workingHours,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.l10n.workingHours,
                ),
                validator: _nonNegativeNumber,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: rate,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: context.l10n.shiftRate),
                validator: _nonNegativeNumber,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(onPressed: _submit, child: Text(context.l10n.save)),
    ],
  );

  TextFormField _requiredField(TextEditingController controller, String label) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: '$label *',
        helperText: label == context.l10n.shiftCode
            ? 'ใช้รหัสไทย อังกฤษ หรือกำหนดเองได้'
            : null,
      ),
      validator: (value) => value == null || value.trim().isEmpty
          ? context.l10n.requiredField
          : null,
    );
  }

  String? _nonNegativeNumber(String? value) {
    final number = double.tryParse(value ?? '');
    return number == null || number < 0 ? context.l10n.invalidNumber : null;
  }

  Future<void> _pickTime(bool isStart) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: isStart ? start : end,
    );
    if (selected == null) return;
    setState(() {
      if (isStart) {
        start = selected;
      } else {
        end = selected;
      }
    });
  }

  void _submit() {
    if (!formKey.currentState!.validate()) return;
    final normalizedCode = code.text.trim();
    Navigator.pop(
      context,
      ShiftTemplate(
        id: widget.template?.id ??
            'shift:${location.text.trim().toLowerCase()}:${normalizedCode.toLowerCase()}',
        code: normalizedCode,
        name: name.text.trim(),
        shortName: shortName.text.trim(),
        startTime: Duration(hours: start.hour, minutes: start.minute),
        endTime: Duration(hours: end.hour, minutes: end.minute),
        color: color,
        workingHours: double.parse(workingHours.text),
        rate: double.parse(rate.text),
        location: location.text.trim().isEmpty ? null : location.text.trim(),
        active: widget.template?.active ?? true,
        sortOrder: widget.template?.sortOrder ?? widget.nextOrder,
      ),
    );
  }

  TimeOfDay _timeOfDay(Duration value) {
    return TimeOfDay(
      hour: value.inHours.remainder(24),
      minute: value.inMinutes.remainder(60),
    );
  }
}

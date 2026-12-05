import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../widgets/roster_display_preferences.dart';
import '../widgets/roster_display_settings_dialog.dart';

import '../../../../domain/entities/schedule.dart';
import '../../../../core/result/result.dart';
import '../../../../l10n/l10n.dart';
import '../../../roster_names/presentation/roster_name_list_page.dart';
import '../../domain/schedule_day.dart';
import '../../domain/employee.dart';
import '../../domain/shift.dart';
import '../../domain/shift_assignment.dart';
import '../../data/canonical_schedule_backup_service.dart';
import '../controllers/schedule_controller.dart';
import '../widgets/schedule_controller_host.dart';
import '../widgets/schedule_grid.dart';
import '../widgets/schedule_view_scaffold.dart';
import '../widgets/schedule_view_selector.dart';
import '../widgets/schedule_year_overview.dart';
import '../widgets/schedule_table_view.dart';
import '../widgets/schedule_timeline_view.dart';

class ScheduleWorkspacePage extends StatefulWidget {
  const ScheduleWorkspacePage({
    super.key,
    this.controller,
    this.editable = false,
    this.onCommitted,
  });

  final ScheduleController? controller;
  final bool editable;
  final Future<void> Function(Schedule schedule)? onCommitted;

  @override
  State<ScheduleWorkspacePage> createState() => _ScheduleWorkspacePageState();
}

class _ScheduleWorkspacePageState extends State<ScheduleWorkspacePage> {
  ScheduleViewMode mode = ScheduleViewMode.month;
  RosterDisplayPreferences displayPreferences = const RosterDisplayPreferences();
  bool _displayPreferencesResolved = false;
  bool _scheduleBackupBusy = false;

  @override
  void initState() {
    super.initState();
    _restoreDisplayPreferences();
  }

  Future<void> _restoreDisplayPreferences() async {
    RosterDisplayPreferences value;
    try {
      value = await RosterDisplayPreferencesStore().load();
    } on Object {
      value = const RosterDisplayPreferences();
    }
    if (!mounted || _displayPreferencesResolved) return;
    _displayPreferencesResolved = true;
    setState(() {
      displayPreferences = value;
      mode = ScheduleViewMode.values.firstWhere((item) => item.name == value.viewMode,
        orElse: () => ScheduleViewMode.month);
    });
  }

  Future<void> _saveDisplayPreferences(RosterDisplayPreferences value) async {
    if (!mounted) return;
    _displayPreferencesResolved = true;
    setState(() {
      displayPreferences = value;
      mode = ScheduleViewMode.values.firstWhere((item) => item.name == value.viewMode,
        orElse: () => ScheduleViewMode.month);
    });
    await RosterDisplayPreferencesStore().save(value);
  }

  Future<void> _openDisplaySettings() async {
    // Derive the dialog's mode from the active view so display-only changes
    // can never restore a stale mode after navigation.
    final currentPreferences = displayPreferences.copyWith(viewMode: mode.name);
    final value = await showDialog<RosterDisplayPreferences>(
      context: context,
      builder: (context) => RosterDisplaySettingsDialog(
        initialPreferences: currentPreferences,
      ),
    );
    if (value != null) await _saveDisplayPreferences(value);
  }

  @override
  Widget build(BuildContext context) {
    return ScheduleControllerHost(
      controller: widget.controller,
      builder: (context, controller) => ScheduleViewScaffold(
        title: 'Schedule',
        controller: controller,
        focusMode: displayPreferences.focusMode,
        expandChild: mode == ScheduleViewMode.table,
        appBarActions: [
          IconButton(
            key: const ValueKey('schedule-focus-mode-toggle'),
            tooltip: displayPreferences.focusMode
                ? 'ออกจากโหมดโฟกัส'
                : 'โหมดโฟกัส',
            onPressed: () => unawaited(
              _saveDisplayPreferences(
                displayPreferences.copyWith(
                  focusMode: !displayPreferences.focusMode,
                ),
              ),
            ),
            icon: Icon(
              displayPreferences.focusMode
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
            ),
          ),
          PopupMenuButton<String>(
            enabled: !_scheduleBackupBusy,
            tooltip: 'Schedule backup and restore',
            icon: const Icon(Icons.backup_outlined),
            onSelected: (action) {
              if (action == 'export') {
                unawaited(_exportCanonicalScheduleBackup(controller));
              } else if (action == 'restore') {
                unawaited(_restoreCanonicalScheduleBackup(controller));
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'export',
                child: Text('ส่งออกข้อมูลสำรอง Schedule'),
              ),
              PopupMenuItem(
                value: 'restore',
                child: Text('นำเข้าข้อมูลสำรอง Schedule'),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Roster display settings',
            onPressed: _openDisplaySettings,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
        showFilters: displayPreferences.showFilters,
        showStatistics: displayPreferences.showStatistics && mode != ScheduleViewMode.year,
        showLegend: displayPreferences.showLegend,
        viewSelector: ScheduleViewSelector(
          value: mode,
          onChanged: (value) => _saveDisplayPreferences(displayPreferences.copyWith(viewMode: value.name)),
        ),
        periodHeader: mode == ScheduleViewMode.year
            ? _YearHeader(controller: controller)
            : null,
        child: mode == ScheduleViewMode.year
            ? ScheduleYearOverview(
                year: controller.currentMonth.year,
                controller: controller,
                onMonthSelected: (month) {
                  controller.loadMonth(month);
                  _saveDisplayPreferences(displayPreferences.copyWith(viewMode: 'month'));
                },
              )
            : mode == ScheduleViewMode.table
            ? ScheduleTableView(
                days: _days(controller),
                assignmentsFor: controller.assignmentsFor,
                initialZoom: displayPreferences.zoom,
                onZoomChanged: (value) => _saveDisplayPreferences(
                  displayPreferences.copyWith(zoom: value),
                ),
                initialEmployeeColumnWidth: displayPreferences.employeeColumnWidth,
                initialDateColumnWidth: displayPreferences.dateColumnWidth,
                initialShiftColumnWidth: displayPreferences.shiftColumnWidth,
                initialLocationColumnWidth: displayPreferences.locationColumnWidth,
                initialRowHeight: displayPreferences.tableRowHeight,
                onLayoutChanged: (layout) => _saveDisplayPreferences(
                  displayPreferences.copyWith(
                    employeeColumnWidth: layout.employeeColumnWidth,
                    dateColumnWidth: layout.dateColumnWidth,
                    shiftColumnWidth: layout.shiftColumnWidth,
                    locationColumnWidth: layout.locationColumnWidth,
                    tableRowHeight: layout.rowHeight,
                  ),
                ),
              )
            : mode == ScheduleViewMode.timeline
            ? ScheduleTimelineView(
                days: _days(controller),
                assignmentsFor: controller.assignmentsFor,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ScheduleGrid(
                    days: _days(controller),
                    assignmentsFor: controller.assignmentsFor,
                    showMonthPadding: mode == ScheduleViewMode.month,
                    initialZoom: displayPreferences.zoom,
                    compact: displayPreferences.compact,
                    maxAssignments: displayPreferences.maxAssignmentsPerDay,
                    onZoomChanged: (value) => _saveDisplayPreferences(
                      displayPreferences.copyWith(zoom: value),
                    ),
                    selectedDate: controller.selectedDay,
                    onDaySelected: (day) {
                      final date = day.date;
                      if (controller.currentMonth.year != date.year ||
                          controller.currentMonth.month != date.month) {
                        controller.loadMonth(date);
                      }
                      controller.selectDay(date);
                      if (mode != ScheduleViewMode.day) {
                        _saveDisplayPreferences(
                          displayPreferences.copyWith(viewMode: 'day'),
                        );
                      }
                    },
                  ),
                  if (mode == ScheduleViewMode.day)
                    const DailyRosterNameStatusPanel(),
                  if (widget.editable) ...[
                    const SizedBox(height: 20),
                    _ManualAssignmentPanel(
                      controller: controller,
                      onCommitted: widget.onCommitted,
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  void _showScheduleBackupMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _exportCanonicalScheduleBackup(
    ScheduleController controller,
  ) async {
    final repository = controller.repository;
    if (repository == null) {
      _showScheduleBackupMessage('ยังไม่ได้ตั้งค่า Schedule Repository');
      return;
    }
    if (_scheduleBackupBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ส่งออกข้อมูลสำรอง Schedule'),
        content: Text(
          'ส่งออกตาราง "${controller.canonicalSchedule.name}" '
          '(${controller.canonicalSchedule.id}) เป็นไฟล์ JSON หรือไม่?\n\n'
          'ไฟล์นี้มีข้อมูลรายชื่อและเวร และยังไม่เข้ารหัส '
          'ควรเก็บไว้ในตำแหน่งที่ปลอดภัย',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ส่งออกไฟล์'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _scheduleBackupBusy = true);
    try {
      final result = await CanonicalScheduleBackupService(
        repository: repository,
      ).exportPersistedSchedule(controller.canonicalSchedule.id);
      if (result case Failure<String>()) {
        _showScheduleBackupMessage(result.message);
        return;
      }
      final artifact = (result as Success<String>).value;
      final safeId = controller.canonicalSchedule.id.replaceAll(
        RegExp(r'[^A-Za-z0-9._-]'),
        '_',
      );
      final timestamp = DateTime.now()
          .toUtc()
          .toIso8601String()
          .replaceAll(':', '-');
      await FileSaver.instance.saveFile(
        name: 'phakphum-schedule-$safeId-$timestamp',
        bytes: Uint8List.fromList(utf8.encode(artifact)),
        fileExtension: 'json',
        mimeType: MimeType.text,
      );
      _showScheduleBackupMessage('ส่งออกข้อมูลสำรอง Schedule แล้ว');
    } on Object catch (error) {
      _showScheduleBackupMessage('ส่งออกข้อมูลสำรองไม่สำเร็จ: $error');
    } finally {
      if (mounted) setState(() => _scheduleBackupBusy = false);
    }
  }

  Future<void> _restoreCanonicalScheduleBackup(
    ScheduleController controller,
  ) async {
    final repository = controller.repository;
    if (repository == null) {
      _showScheduleBackupMessage('ยังไม่ได้ตั้งค่า Schedule Repository');
      return;
    }
    if (_scheduleBackupBusy) return;

    setState(() => _scheduleBackupBusy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || !mounted) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) {
        _showScheduleBackupMessage('อ่านไฟล์ข้อมูลสำรองไม่สำเร็จ');
        return;
      }

      final source = utf8.decode(bytes);
      final artifact = const CanonicalScheduleBackupArtifactCodec().decode(
        source,
      );
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('ยืนยันการนำเข้าข้อมูลสำรอง'),
          content: Text(
            'Schedule: ${artifact.schedule.name}\n'
            'ID: ${artifact.schedule.id}\n'
            'จำนวนเดือน: ${artifact.schedule.months.length}\n'
            'วันที่ส่งออก: ${artifact.exportedAtUtc.toLocal()}\n\n'
            'ระบบจะนำเข้าได้เฉพาะเมื่อ Schedule ID นี้ยังไม่มีข้อมูล '
            'และจะไม่เขียนทับหรือสร้าง Schedule ที่เคยถูกลบกลับมา\n\n'
            'ไฟล์ JSON ไม่ได้เข้ารหัส โปรดตรวจสอบแหล่งที่มาของไฟล์ก่อนนำเข้า',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('ตรวจสอบและนำเข้า'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      final result = await CanonicalScheduleBackupService(
        repository: repository,
      ).restoreOnlyIfAbsent(source);
      if (result case Failure<Schedule>()) {
        _showScheduleBackupMessage(result.message);
        return;
      }
      final restored = (result as Success<Schedule>).value;
      final reloaded = await controller.loadPersistedSchedule(
        scheduleId: restored.id,
      );
      if (reloaded case Failure<Schedule?>()) {
        _showScheduleBackupMessage(
          'สร้าง Schedule แล้ว แต่โหลดกลับเข้า Workspace ไม่สำเร็จ: ${reloaded.message}',
        );
        return;
      }
      _showScheduleBackupMessage('นำเข้าข้อมูลสำรอง Schedule แล้ว');
    } on FormatException catch (error) {
      _showScheduleBackupMessage('ไฟล์ข้อมูลสำรองไม่ถูกต้อง: ${error.message}');
    } on Object catch (error) {
      _showScheduleBackupMessage('นำเข้าข้อมูลสำรองไม่สำเร็จ: $error');
    } finally {
      if (mounted) setState(() => _scheduleBackupBusy = false);
    }
  }

  ScheduleDay _dayForDate(ScheduleController controller, DateTime date) =>
      controller.canonicalSchedule.month(date)?.day(date) ??
      ScheduleDay(date: date);

  List<ScheduleDay> _days(ScheduleController controller) {
    if (mode == ScheduleViewMode.month ||
        mode == ScheduleViewMode.table ||
        mode == ScheduleViewMode.timeline) {
      return controller.schedule.days;
    }

    final anchor =
        controller.selectedDay ??
        controller.selectedDate ??
        _todayInMonth(controller) ??
        controller.schedule.days.firstOrNull?.date;
    if (anchor == null) return const [];
    if (mode == ScheduleViewMode.day) {
      final day = _dayForDate(controller, anchor);
      return [day];
    }

    final start = anchor.subtract(Duration(days: anchor.weekday - 1));
    return [
      for (var offset = 0; offset < 7; offset++)
        _dayForDate(controller, start.add(Duration(days: offset))),
    ];
  }

  DateTime? _todayInMonth(ScheduleController controller) {
    final today = DateTime.now();
    return today.year == controller.currentMonth.year &&
            today.month == controller.currentMonth.month
        ? today
        : null;
  }
}

class _ManualAssignmentPanel extends StatelessWidget {
  const _ManualAssignmentPanel({
    required this.controller,
    required this.onCommitted,
  });

  final ScheduleController controller;
  final Future<void> Function(Schedule schedule)? onCommitted;

  @override
  Widget build(BuildContext context) {
    final selected = controller.selectedDay;
    final day = selected == null ? null : controller.schedule.day(selected);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.manualRosterEditor,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                FilledButton.icon(
                  onPressed:
                      selected == null ||
                          controller.employees.isEmpty ||
                          controller.shifts.isEmpty
                      ? null
                      : () => _add(context, selected),
                  icon: const Icon(Icons.add),
                  label: Text(context.l10n.addAssignment),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: controller.loading ? null : () => _save(context),
                  icon: const Icon(Icons.save_outlined),
                  label: Text(context.l10n.save),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              selected == null
                  ? context.l10n.selectDayToEdit
                  : MaterialLocalizations.of(context).formatFullDate(selected),
            ),
            if (selected != null &&
                (controller.employees.isEmpty || controller.shifts.isEmpty))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(context.l10n.rosterCatalogRequired),
              ),
            if (day != null)
              for (final assignment in day.assignments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text(assignment.shift.code)),
                  title: Text(assignment.employee.displayName),
                  subtitle: Text(
                    [
                          assignment.shift.name,
                          assignment.location,
                          assignment.remark,
                        ]
                        .whereType<String>()
                        .where((value) => value.isNotEmpty)
                        .join(' • '),
                  ),
                  trailing: IconButton(
                    tooltip: context.l10n.delete,
                    onPressed: () => _delete(context, day.date, assignment),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, DateTime date) async {
    final assignment = await showDialog<ShiftAssignment>(
      context: context,
      builder: (context) => _AssignmentDialog(
        employees: controller.employees,
        shifts: controller.shifts,
      ),
    );
    if (assignment == null || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.previewChanges),
        content: ListTile(
          leading: CircleAvatar(child: Text(assignment.shift.code)),
          title: Text(assignment.employee.displayName),
          subtitle: Text(
            MaterialLocalizations.of(context).formatFullDate(date),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed == true) controller.updateAssignment(date, assignment);
  }

  Future<void> _delete(
    BuildContext context,
    DateTime date,
    ShiftAssignment assignment,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.deleteAssignment),
        content: Text(
          context.l10n.deleteAssignmentConfirmation(
            assignment.employee.displayName,
            assignment.shift.code,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      controller.deleteAssignment(
        date,
        employeeId: assignment.employee.id,
        shiftId: assignment.shift.id,
      );
    }
  }

  Future<void> _save(BuildContext context) async {
    final result = await controller.saveSchedule();
    if (!context.mounted) return;
    if (result case Success<Schedule>(value: final schedule)) {
      await onCommitted?.call(schedule);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.scheduleSaved)));
    } else if (result case Failure<Schedule>()) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
    }
  }
}

class _AssignmentDialog extends StatefulWidget {
  const _AssignmentDialog({required this.employees, required this.shifts});

  final List<Employee> employees;
  final List<Shift> shifts;

  @override
  State<_AssignmentDialog> createState() => _AssignmentDialogState();
}

class _AssignmentDialogState extends State<_AssignmentDialog> {
  late Employee employee = widget.employees.first;
  late Shift shift = widget.shifts.first;
  final location = TextEditingController();
  final remark = TextEditingController();

  @override
  void dispose() {
    location.dispose();
    remark.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.addAssignment),
    content: SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<Employee>(
            initialValue: employee,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.l10n.employees),
            items: [
              for (final value in widget.employees)
                DropdownMenuItem(value: value, child: Text(value.displayName)),
            ],
            onChanged: (value) {
              if (value != null) setState(() => employee = value);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Shift>(
            initialValue: shift,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.l10n.shiftName),
            items: [
              for (final value in widget.shifts)
                DropdownMenuItem(
                  value: value,
                  child: Text('${value.code} — ${value.name}'),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => shift = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: location,
            decoration: InputDecoration(labelText: context.l10n.location),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: remark,
            decoration: InputDecoration(labelText: context.l10n.notes),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          ShiftAssignment(
            employee: employee,
            shift: shift,
            location: location.text.trim().isEmpty
                ? null
                : location.text.trim(),
            remark: remark.text.trim().isEmpty ? null : remark.text.trim(),
          ),
        ),
        child: Text(context.l10n.next),
      ),
    ],
  );
}

class _YearHeader extends StatelessWidget {
  const _YearHeader({required this.controller});

  final ScheduleController controller;

  @override
  Widget build(BuildContext context) {
    final year = controller.currentMonth.year;
    final month = controller.currentMonth.month;
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous year',
          onPressed: () => controller.loadMonth(DateTime(year - 1, month)),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            '$year',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        IconButton(
          tooltip: 'Next year',
          onPressed: () => controller.loadMonth(DateTime(year + 1, month)),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

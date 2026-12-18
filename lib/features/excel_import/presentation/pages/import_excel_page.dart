import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'cropped_image_roster_import_page.dart';
import 'pdf_roster_import_page.dart';

import '../../../../core/google/google_scopes.dart';
import '../../../../core/result/result.dart';
import '../../../../core/utils/excel_column_name.dart';
import '../../../../domain/entities/employee.dart';
import '../../../../domain/entities/schedule.dart';
import '../../../../domain/repositories/employee_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../../services/google_auth_service.dart';
import '../../../../services/google_api_client.dart';
import '../../../../services/local_roster_file_service.dart';
import '../../../../services/drive_ownership_service.dart';
import '../../../../services/sheets_service.dart';
import '../../../google_sheets/infrastructure/google_sheets_gateway.dart';
import '../../../schedule/data/imported_schedule_adapter.dart';
import '../../../schedule/presentation/controllers/schedule_controller.dart';
import '../../../shift_templates/application/shift_template_controller.dart';
import '../../../workflow/application/shift_calendar_workflow_controller.dart';
import '../../data/excel_reader_service.dart';
import '../../data/google_sheets_import_data_source.dart';
import '../../data/spreadsheet_ownership_verifier.dart';
import '../../domain/column_mapping.dart';
import '../../domain/google_sheets_import_info.dart';
import '../../domain/shift_record.dart';
import '../../domain/worksheet_info.dart';
import '../controllers/column_mapping_controller.dart';
import '../controllers/excel_import_controller.dart';
import 'column_mapping_page.dart';
import 'import_summary_page.dart';
import '../../../shift_parser/application/grid_roster_import_workflow.dart';
import '../../../shift_parser/application/guest_grid_roster_preparation_service.dart';
import '../../../shift_parser/domain/monthly_roster_section.dart';
import '../../../shift_parser/presentation/pages/grid_roster_review_page.dart';
import '../../../employees/application/employee_directory_scope_service.dart';
import '../widgets/empty_import_view.dart';
import '../widgets/excel_import_button.dart';
import '../widgets/excel_preview_table.dart';
import '../widgets/import_error_card.dart';
import '../widgets/import_status_card.dart';
import '../widgets/google_sheets_import_widgets.dart';
import '../widgets/worksheet_list.dart';

class ImportExcelPage extends StatefulWidget {
  const ImportExcelPage({
    this.controller,
    this.controllerFactory,
    this.mappingController,
    this.mappingControllerFactory,
    this.googleAuthService,
    this.driveOwnershipGateway = const DriveOwnershipService(),
    this.googleSheetsImportDataSourceFactory,
    this.importedScheduleFactory,
    this.scheduleControllerFactory,
    this.workflowControllerFactory,
    this.scheduleSaver,
    this.existingScheduleLoader,
    this.employeeRepository,
    this.employeeDirectoryScopeService,
    this.shiftTemplateControllerFactory,
    this.gridRosterWorkflow,
    this.googleSheetsGridRosterWorkflow,
    this.googleSheetsEmployeeRepository,
    this.googleSheetsEmployeeDirectoryScopeService,
    this.googleSheetsShiftTemplateControllerFactory,
    this.delimitedRosterSource,
    super.key,
  });

  static const routeName = '/import-excel';

  final ExcelImportController? controller;
  final ExcelImportController Function()? controllerFactory;
  final ColumnMappingController? mappingController;
  final ColumnMappingController Function()? mappingControllerFactory;
  final GoogleAuthGateway? googleAuthService;
  final DriveOwnershipGateway driveOwnershipGateway;
  final GoogleSheetsImportDataSource Function(GoogleApiClient)?
  googleSheetsImportDataSourceFactory;
  final Schedule Function(Iterable<ShiftRecord>)? importedScheduleFactory;
  final ScheduleController Function(Schedule)? scheduleControllerFactory;
  final Future<ShiftCalendarWorkflowController> Function()?
  workflowControllerFactory;
  final Future<Result<Schedule>> Function(Schedule)? scheduleSaver;
  final Future<Result<Schedule?>> Function()? existingScheduleLoader;
  final EmployeeRepository? employeeRepository;
  final EmployeeDirectoryScopeService? employeeDirectoryScopeService;
  final ShiftTemplateController Function()? shiftTemplateControllerFactory;
  /// Device-local workflow used only by local files and OCR sources.
  final GridRosterImportWorkflow? gridRosterWorkflow;
  /// Dedicated authenticated workflow for Google Sheets imports.
  final GridRosterImportWorkflow? googleSheetsGridRosterWorkflow;
  final EmployeeRepository? googleSheetsEmployeeRepository;
  final EmployeeDirectoryScopeService? googleSheetsEmployeeDirectoryScopeService;
  final ShiftTemplateController Function()?
  googleSheetsShiftTemplateControllerFactory;
  final LocalDelimitedRosterSource? delimitedRosterSource;

  @override
  State<ImportExcelPage> createState() => _ImportExcelPageState();
}

class _GridReviewInput {
  const _GridReviewInput({
    required this.report,
    required this.employees,
    this.scopeSnapshot,
    this.defaultEmployeeId,
  });

  final MonthlyRosterParseReport report;
  final List<Employee> employees;
  final EmployeeDirectoryScopeSnapshot? scopeSnapshot;
  final String? defaultEmployeeId;
}

class _ImportExcelPageState extends State<ImportExcelPage> {
  late final ExcelImportController controller =
      widget.controller ??
      widget.controllerFactory?.call() ??
      ExcelImportController();
  late final bool ownsController = widget.controller == null;
  late final ColumnMappingController mappingController =
      widget.mappingController ??
      widget.mappingControllerFactory?.call() ??
      ColumnMappingController();
  late final bool ownsMappingController = widget.mappingController == null;
  final googleSheetsInputController = TextEditingController();
  GoogleSheetsImportDataSource? googleSheetsSource;
  GoogleSheetsImportInfo? googleSheetsInfo;
  GoogleApiClient? googleSheetsClient;
  bool loadingGoogleSheets = false;
  String? googleSheetsError;
  bool loadingGridRoster = false;
  late final LocalDelimitedRosterSource delimitedRosterSource =
      widget.delimitedRosterSource ?? const LocalRosterFileService();
  bool _loadingRecovery = false;
  List<String> _recoveryScheduleIds = const [];
  String? _recoveryError;

  @override
  void initState() {
    super.initState();
    if (widget.gridRosterWorkflow != null) {
      _refreshRecoveryScheduleIds();
    }
  }

  Future<void> _refreshRecoveryScheduleIds() async {
    final workflow = widget.gridRosterWorkflow;
    if (workflow == null || _loadingRecovery) return;
    setState(() {
      _loadingRecovery = true;
      _recoveryError = null;
    });
    try {
      final ids = await workflow.discoverRecoveryScheduleIds();
      if (!mounted) return;
      setState(() => _recoveryScheduleIds = ids);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _recoveryError = error.toString());
    } finally {
      if (mounted) setState(() => _loadingRecovery = false);
    }
  }

  Future<void> _confirmRecovery(String scheduleId) async {
    final workflow = widget.gridRosterWorkflow;
    if (workflow == null) return;
    try {
      final inspection = await workflow.inspectRecovery(scheduleId);
      if (!mounted) return;
      if (inspection case Failure<GridRosterRecoveryAssessment>()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(inspection.message)),
        );
        return;
      }
      final assessment =
          (inspection as Success<GridRosterRecoveryAssessment>).value;
      final currentKeys = _assignmentKeys(assessment.currentSchedule);
      final candidateKeys = _assignmentKeys(assessment.candidateSchedule);
      final added = candidateKeys.difference(currentKeys).length;
      final removed = currentKeys.difference(candidateKeys).length;
      final unchanged = currentKeys.intersection(candidateKeys).length;

      switch (assessment.disposition) {
        case GridRosterRecoveryDisposition.noCommittedBundle:
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(assessment.message ?? 'ไม่พบข้อมูลกู้คืน')),
          );
          return;
        case GridRosterRecoveryDisposition.alreadyApplied:
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(assessment.message ?? 'ข้อมูลถูกกู้คืนแล้ว')),
          );
          await _refreshRecoveryScheduleIds();
          return;
        case GridRosterRecoveryDisposition.conflict:
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('พบความขัดแย้งของข้อมูล'),
              content: Text(
                '${assessment.message ?? 'Schedule เปลี่ยนหลังสร้าง Journal'}\n'
                'รายการปัจจุบัน: ${currentKeys.length}\n'
                'รายการใน Journal: ${candidateKeys.length}\n'
                'ไม่มีการเขียนทับข้อมูล',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('ปิด'),
                ),
              ],
            ),
          );
          return;
        case GridRosterRecoveryDisposition.ready:
          break;
      }

      if (!mounted) return;
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('ตรวจสอบการกู้คืนตารางเวร'),
          content: Text(
            'Schedule: $scheduleId\n'
            'Import Run: ${assessment.importRunId}\n'
            'Revision ฐาน: ${assessment.expectedRevision}\n'
            'รายการเดิม: ${currentKeys.length}\n'
            'รายการใหม่: ${candidateKeys.length}\n'
            'เพิ่ม: $added • ลบ/เปลี่ยน: $removed • คงเดิม: $unchanged\n'
            'Fingerprint: ${assessment.acceptedScheduleFingerprint}\n\n'
            'ระบบจะตรวจซ้ำว่า Journal และ revision ยังตรงกับ Preview นี้ '
            'ก่อนบันทึก หากมีการเปลี่ยนแปลง ระบบจะปฏิเสธการกู้คืน',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('ยืนยันกู้คืนรายการนี้'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      final result = await workflow.recoverAssessment(assessment);
      if (!mounted) return;
      final message = switch (result) {
        Success<Schedule?>(value: final schedule) => schedule == null
            ? 'ไม่พบ Schedule สำหรับกู้คืน: $scheduleId'
            : 'กู้คืน Schedule $scheduleId สำเร็จ',
        Failure<Schedule?>() => result.message,
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      await _refreshRecoveryScheduleIds();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('กู้คืนไม่สำเร็จ: $error')),
      );
    }
  }

  Future<bool> _ensureNoPendingRecovery(
    GridRosterImportWorkflow workflow,
  ) async {
    final result = await workflow.inspectRecovery('imported');
    if (!mounted) return false;
    if (result case Failure<GridRosterRecoveryAssessment>()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
      return false;
    }
    final assessment =
        (result as Success<GridRosterRecoveryAssessment>).value;
    if (assessment.disposition == GridRosterRecoveryDisposition.ready ||
        assessment.disposition == GridRosterRecoveryDisposition.conflict) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'มี Journal ที่ต้องตรวจสอบหรือแก้ความขัดแย้งก่อนนำเข้าใหม่ '
            'กรุณาใช้รายการกู้คืนและยืนยัน Preview ก่อน',
          ),
        ),
      );
      return false;
    }
    return true;
  }

  Set<String> _assignmentKeys(Schedule? schedule) {
    if (schedule == null) return const {};
    return {
      for (final month in schedule.months)
        for (final day in month.days)
          for (final assignment in day.assignments)
            '${day.date.year}-${day.date.month.toString().padLeft(2, '0')}-'
                '${day.date.day.toString().padLeft(2, '0')}|'
                '${assignment.employee.id}|'
                '${assignment.shift.id}|'
                '${assignment.location ?? ''}',
    };
  }

  @override
  void dispose() {
    if (ownsController) controller.dispose();
    if (ownsMappingController) mappingController.dispose();
    googleSheetsInputController.dispose();
    googleSheetsClient?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.importExcel)),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.l10n.importSchedule,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.importDescription,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 24),
                      if (widget.gridRosterWorkflow != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'รายการนำเข้าเวรที่ค้นพบเพื่อกู้คืน',
                                        style: TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'ค้นหารายการอีกครั้ง',
                                      onPressed: _loadingRecovery
                                          ? null
                                          : _refreshRecoveryScheduleIds,
                                      icon: _loadingRecovery
                                          ? const SizedBox.square(
                                              dimension: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            )
                                          : const Icon(Icons.refresh),
                                    ),
                                  ],
                                ),
                                if (_recoveryError != null)
                                  Text(
                                    'ค้นหารายการกู้คืนไม่สำเร็จ: $_recoveryError',
                                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                                  )
                                else if (_loadingRecovery && _recoveryScheduleIds.isEmpty)
                                  const LinearProgressIndicator()
                                else if (_recoveryScheduleIds.isEmpty)
                                  const Text('ไม่พบรายการ Journal ใน Local หรือ Backend'),
                                for (final scheduleId in _recoveryScheduleIds)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.history),
                                    title: Text(scheduleId),
                                    subtitle: const Text(
                                      'ต้องตรวจสอบ revision ก่อนนำข้อมูลกลับมาใช้',
                                    ),
                                    trailing: TextButton(
                                      onPressed: () => _confirmRecovery(scheduleId),
                                      child: const Text('ตรวจสอบ'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (controller.selectedFile == null &&
                          googleSheetsInfo == null)
                        const EmptyImportView()
                      else if (controller.selectedFile != null)
                        ImportStatusCard(
                          file: controller.selectedFile!,
                          worksheetCount:
                              controller.workbook?.worksheetCount ?? 0,
                          selectedWorksheet: controller.selectedWorksheet,
                          loadedRowCount: controller.rows.length,
                        ),
                      if (googleSheetsInfo != null)
                        GoogleSheetsStatusCard(
                          info: googleSheetsInfo!,
                          selectedWorksheet: controller.selectedWorksheet,
                          loadedRowCount: controller.rows.length,
                        ),
                      if (controller.workbook != null ||
                          googleSheetsInfo != null) ...[
                        const SizedBox(height: 16),
                        WorksheetList(
                          worksheets:
                              controller.workbook?.worksheets ??
                              googleSheetsInfo!.worksheets,
                          selectedWorksheet: controller.selectedWorksheet,
                          enabled:
                              !controller.isLoading && !loadingGoogleSheets,
                          onSelected: _selectWorksheet,
                        ),
                      ],
                      if (controller.selectedWorksheet != null) ...[
                        const SizedBox(height: 16),
                        ExcelPreviewTable(
                          worksheet: controller.selectedWorksheet!,
                          rows: controller.rows,
                        ),
                        const SizedBox(height: 12),
                        if (controller.completed &&
                            controller.importSummary != null)
                          Card(
                            child: ListTile(
                              leading: const Icon(Icons.auto_awesome),
                              title: const Text('วิเคราะห์และสร้างข้อมูลอัตโนมัติแล้ว'),
                              subtitle: Text(
                                'สร้างได้ ${controller.importSummary!.importedRows} รายการ'
                                ' • ข้าม ${controller.importSummary!.skippedRows}'
                                ' • ข้อผิดพลาด ${controller.importSummary!.errorCount}'
                                ' • คำเตือน ${controller.importSummary!.warningCount}',
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _openColumnMapping,
                          icon: const Icon(Icons.arrow_forward),
                          label: Text(
                            mappingController.isValid
                                ? context.l10n.editColumnMapping
                                : context.l10n.nextColumnMapping,
                          ),
                        ),
                        if (controller.workbook != null &&
                            widget.gridRosterWorkflow != null &&
                            widget.employeeRepository != null &&
                            widget.shiftTemplateControllerFactory != null) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: loadingGridRoster
                                ? null
                                : _openGridRosterReview,
                            icon: loadingGridRoster
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.grid_on),
                            label: const Text('วิเคราะห์ตารางแบบ Grid ทุก Worksheet'),
                          ),
                        ],
                      ],
                      if (controller.error != null) ...[
                        const SizedBox(height: 16),
                        ImportErrorCard(error: controller.error!),
                      ],
                      if (googleSheetsError != null) ...[
                        const SizedBox(height: 16),
                        GoogleSheetsErrorCard(message: googleSheetsError!),
                      ],
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          ExcelImportButton(
                            label: context.l10n.selectExcelFile,
                            icon: Icons.upload_file,
                            loading: controller.isLoading,
                            onPressed: controller.isLoading
                                ? null
                                : _pickExcelFile,
                          ),
                          if (widget.gridRosterWorkflow != null &&
                              widget.employeeRepository != null &&
                              widget.shiftTemplateControllerFactory != null)
                            ExcelImportButton(
                              label: 'นำเข้า CSV / TSV / TXT แบบ Grid',
                              icon: Icons.table_rows,
                              loading: loadingGridRoster,
                              onPressed: loadingGridRoster
                                  ? null
                                  : _openDelimitedGridRosterReview,
                            ),
                          if (((kIsWeb ||
                                      defaultTargetPlatform == TargetPlatform.iOS) ||
                                  widget.gridRosterWorkflow?.sourceAnalysisClient?.isConfigured == true) &&
                              widget.gridRosterWorkflow != null &&
                              widget.employeeRepository != null &&
                              widget.shiftTemplateControllerFactory != null)
                            ExcelImportButton(
                              label: 'Import ภาพ (คร็อป + OCR)',
                              icon: Icons.document_scanner_outlined,
                              loading: loadingGridRoster,
                              onPressed: loadingGridRoster
                                  ? null
                                  : _openCroppedImageRosterReview,
                            ),
                          if (widget.gridRosterWorkflow != null &&
                              widget.employeeRepository != null &&
                              widget.shiftTemplateControllerFactory != null)
                            ExcelImportButton(
                              label: 'Import PDF (ทุกหน้า + OCR)',
                              icon: Icons.picture_as_pdf_outlined,
                              loading: loadingGridRoster,
                              onPressed: loadingGridRoster
                                  ? null
                                  : _openPdfRosterReview,
                            ),
                          if (googleSheetsInfo != null &&
                              widget.gridRosterWorkflow != null &&
                              widget.employeeRepository != null &&
                              widget.shiftTemplateControllerFactory != null)
                            ExcelImportButton(
                              label: 'นำเข้า Google Sheets แบบ Grid',
                              icon: Icons.table_rows,
                              loading: loadingGridRoster,
                              onPressed: loadingGridRoster
                                  ? null
                                  : _openGoogleSheetsGridRosterReview,
                            ),
                          ExcelImportButton(
                            label: context.l10n.cancel,
                            icon: Icons.close,
                            outlined: true,
                            onPressed:
                                controller.isLoading || loadingGoogleSheets
                                ? null
                                : _cancel,
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Google Sheets',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: googleSheetsInputController,
                        enabled: !loadingGoogleSheets,
                        decoration: InputDecoration(
                          labelText: context.l10n.googleSheetsInputLabel,
                          hintText:
                              'https://docs.google.com/spreadsheets/d/...',
                          prefixIcon: const Icon(Icons.table_chart),
                        ),
                        onSubmitted: (_) => _loadGoogleSheets(),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            FilledButton.icon(
                              onPressed: loadingGoogleSheets
                                  ? null
                                  : _pickGoogleSheetFromDrive,
                              icon: const Icon(Icons.add_to_drive),
                              label: Text(context.l10n.chooseFromGoogleDrive),
                            ),
                            OutlinedButton.icon(
                              onPressed: loadingGoogleSheets
                                  ? null
                                  : _loadGoogleSheets,
                              icon: loadingGoogleSheets
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.cloud_download),
                              label: Text(context.l10n.loadGoogleSheets),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _selectWorksheet(WorksheetInfo worksheet) async {
    final googleSource = googleSheetsSource;
    if (googleSheetsInfo != null && googleSource != null) {
      final importRows = googleSource.selectWorksheet(worksheet);
      controller.loadConvertedWorksheet(
        worksheet: worksheet,
        previewRows: importRows
            .take(ExcelReaderService.maxPreviewRows)
            .toList(growable: false),
        importRows: importRows,
      );
    } else {
      await controller.selectWorksheet(worksheet);
    }
    if (!mounted || controller.state != ExcelImportState.worksheetLoaded) {
      return;
    }
    mappingController.resetMapping();
    mappingController.loadAvailableColumns(
      List.generate(
        worksheet.columnCount,
        ExcelColumnName.fromIndex,
        growable: false,
      ),
    );
    mappingController.applySuggestedMapping(controller.suggestMapping());
    if (mappingController.isValid) {
      await controller.importRows(mappingController.mapping);
    }
  }


  Future<({List<Employee> employees, EmployeeDirectoryScopeSnapshot? scopeSnapshot})>
  _loadEmployeeDirectory(
    EmployeeRepository fallbackRepository, {
    EmployeeDirectoryScopeService? scopeServiceOverride,
  }) async {
    final scopeService =
        scopeServiceOverride ?? widget.employeeDirectoryScopeService;
    if (scopeService != null) {
      final result = await scopeService.loadSnapshot(activeOnly: true);
      if (result case Failure<EmployeeDirectoryScopeSnapshot>()) {
        throw StateError(result.message);
      }
      final snapshot =
          (result as Success<EmployeeDirectoryScopeSnapshot>).value;
      return (employees: snapshot.employees, scopeSnapshot: snapshot);
    }
    final result = await fallbackRepository.findAll(activeOnly: true);
    if (result case Failure<List<Employee>>()) {
      throw StateError(result.message);
    }
    return (
      employees: (result as Success<List<Employee>>).value,
      scopeSnapshot: null,
    );
  }

  Future<bool> _validateEmployeeScopeSelection(
    EmployeeDirectoryScopeSnapshot snapshot,
    Set<String> selectedEmployeeIds,
  ) async {
    final scopeService = widget.employeeDirectoryScopeService;
    if (scopeService == null) return false;
    return scopeService.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: selectedEmployeeIds,
    );
  }

  Future<bool> _validateGoogleSheetsEmployeeScopeSelection(
    EmployeeDirectoryScopeSnapshot snapshot,
    Set<String> selectedEmployeeIds,
  ) async {
    final scopeService =
        widget.googleSheetsEmployeeDirectoryScopeService ??
        widget.employeeDirectoryScopeService;
    if (scopeService == null) return false;
    return scopeService.validateReviewSelection(
      snapshot: snapshot,
      selectedEmployeeIds: selectedEmployeeIds,
    );
  }

  Future<_GridReviewInput?> _prepareGridReviewInput({
    required GridRosterImportWorkflow workflow,
    required EmployeeRepository employeeRepository,
    required MonthlyRosterParseReport report,
  }) async {
    if (!workflow.localOnly) {
      final directory = await _loadEmployeeDirectory(employeeRepository);
      return _GridReviewInput(
        report: report,
        employees: directory.employees,
        scopeSnapshot: directory.scopeSnapshot,
      );
    }

    final mode = await showDialog<GuestGridRosterMode>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ประเภทตารางจากไฟล์ในอุปกรณ์'),
        content: const Text(
          'เลือกตารางส่วนตัวเมื่อไฟล์เป็นเวรของคนเดียว '
          'หรือเลือกตารางกลุ่มเมื่อต้องตรวจและกำหนดเจ้าของแต่ละรายการเอง',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('ยกเลิก'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              GuestGridRosterMode.group,
            ),
            child: const Text('ตารางกลุ่ม'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              GuestGridRosterMode.personal,
            ),
            child: const Text('ตารางส่วนตัว'),
          ),
        ],
      ),
    );
    if (!mounted || mode == null) return null;

    final sourceNames = <String, String>{};
    for (final assignment in report.assignments) {
      final display = assignment.workerName.trim().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      if (display.isEmpty) continue;
      final key = display.replaceAll(RegExp(r'\s+'), '').toLowerCase();
      sourceNames.putIfAbsent(key, () => display);
    }
    final names = sourceNames.values.toList(growable: false);
    String? selectedWorkerName;
    if (mode == GuestGridRosterMode.personal && names.length > 1) {
      selectedWorkerName = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          String? selected;
          return StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('เลือกบุคลากรหนึ่งคนสำหรับตารางส่วนตัว'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: RadioGroup<String>(
                    groupValue: selected,
                    onChanged: (value) =>
                        setDialogState(() => selected = value),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final name in names)
                          RadioListTile<String>(
                            value: name,
                            title: Text(name),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('ยกเลิก'),
                ),
                FilledButton(
                  onPressed: selected == null
                      ? null
                      : () => Navigator.of(dialogContext).pop(selected),
                  child: const Text('ใช้ชื่อนี้'),
                ),
              ],
            ),
          );
        },
      );
      if (!mounted || selectedWorkerName == null) return null;
    }

    final result = await const GuestGridRosterPreparationService().prepare(
      report: report,
      employeeRepository: employeeRepository,
      mode: mode,
      selectedWorkerName: selectedWorkerName,
    );
    if (!mounted) return null;
    if (result case Failure<GuestGridRosterPreparation>()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
      return null;
    }
    final prepared = (result as Success<GuestGridRosterPreparation>).value;
    return _GridReviewInput(
      report: prepared.report,
      employees: prepared.employees,
      defaultEmployeeId: prepared.defaultEmployeeId,
    );
  }

  Future<void> _openGridRosterReview() async {
    final workbook = controller.workbook;
    final workflow = widget.gridRosterWorkflow;
    final employeeRepository = widget.employeeRepository;
    final templateFactory = widget.shiftTemplateControllerFactory;
    if (workbook == null ||
        workflow == null ||
        employeeRepository == null ||
        templateFactory == null ||
        loadingGridRoster) {
      return;
    }

    setState(() => loadingGridRoster = true);
    ShiftTemplateController? templateController;
    try {
      if (!await _ensureNoPendingRecovery(workflow) || !mounted) return;

      final report = workflow.sourceAnalysisClient?.isConfigured == true
          ? await workflow.inspectWorkbookBytes(
              bytes: workbook.file.bytes,
              filename: workbook.file.name,
            )
          : workflow.scanWorkbook(
              workbook: workbook,
              readWorksheet: controller.readAllRows,
            );

      final reviewInput = await _prepareGridReviewInput(
        workflow: workflow,
        employeeRepository: employeeRepository,
        report: report,
      );
      if (!mounted || reviewInput == null) return;
      final employees = reviewInput.employees;

      templateController = templateFactory();
      await templateController.load();
      if (!mounted) return;
      if (templateController.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(templateController.error!)),
        );
        return;
      }
      final templates = templateController.templates
          .where((template) => template.active)
          .toList(growable: false);

      final contextResult = await workflow.prepareReview(
        report: reviewInput.report,
        targetScheduleId: 'imported',
        targetScheduleName: 'Imported Roster',
        employees: employees,
        shiftTemplates: templates,
      );
      if (!mounted) return;
      if (contextResult case Failure<GridRosterImportReviewContext>()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(contextResult.message)),
        );
        return;
      }
      final reviewContext =
          (contextResult as Success<GridRosterImportReviewContext>).value;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: reviewContext,
            employees: employees,
            shiftTemplates: templates,
            employeeScopeSnapshot: reviewInput.scopeSnapshot,
            validateEmployeeScopeSelection: reviewInput.scopeSnapshot == null
                ? null
                : _validateEmployeeScopeSelection,
            defaultEmployeeId: reviewInput.defaultEmployeeId,
          ),
        ),
      );
      if (!mounted) return;
      if (saved == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกตารางเวรจาก Grid แล้ว')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถวิเคราะห์ Grid ได้: $error')),
        );
      }
    } finally {
      templateController?.dispose();
      if (mounted) setState(() => loadingGridRoster = false);
    }
  }

  Future<void> _openGoogleSheetsGridRosterReview() async {
    final workflow =
        widget.googleSheetsGridRosterWorkflow ?? widget.gridRosterWorkflow;
    final employeeRepository =
        widget.googleSheetsEmployeeRepository ?? widget.employeeRepository;
    final templateFactory = widget.googleSheetsShiftTemplateControllerFactory ??
        widget.shiftTemplateControllerFactory;
    final snapshot = googleSheetsSource?.spreadsheetSnapshot;
    final info = googleSheetsInfo;
    if (workflow == null ||
        employeeRepository == null ||
        templateFactory == null ||
        snapshot == null ||
        info == null ||
        loadingGridRoster) {
      return;
    }

    setState(() => loadingGridRoster = true);
    ShiftTemplateController? templateController;
    try {
      if (!await _ensureNoPendingRecovery(workflow) || !mounted) return;
      final report = workflow.scanGoogleSheets(snapshot: snapshot);
      if (report.assignments.isEmpty) {
        final details = report.warnings.join(' • ');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              details.isEmpty
                  ? 'ไม่พบรายการเวรใน Google Sheets ที่เลือก'
                  : details,
            ),
          ),
        );
        return;
      }

      final employeeDirectory = await _loadEmployeeDirectory(
        employeeRepository,
        scopeServiceOverride:
            widget.googleSheetsEmployeeDirectoryScopeService ??
            widget.employeeDirectoryScopeService,
      );
      if (!mounted) return;
      final employees = employeeDirectory.employees;

      templateController = templateFactory();
      await templateController.load();
      if (!mounted) return;
      if (templateController.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(templateController.error!)),
        );
        return;
      }
      final templates = templateController.templates
          .where((template) => template.active)
          .toList(growable: false);

      final contextResult = await workflow.prepareReview(
        report: report,
        targetScheduleId: 'imported',
        targetScheduleName: 'Imported Roster',
        employees: employees,
        shiftTemplates: templates,
      );
      if (!mounted) return;
      if (contextResult case Failure<GridRosterImportReviewContext>()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(contextResult.message)),
        );
        return;
      }
      final reviewContext =
          (contextResult as Success<GridRosterImportReviewContext>).value;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: reviewContext,
            employees: employees,
            shiftTemplates: templates,
            employeeScopeSnapshot: employeeDirectory.scopeSnapshot,
            validateEmployeeScopeSelection:
                _validateGoogleSheetsEmployeeScopeSelection,
            sourceLabel: 'Google Sheets: ${info.title}',
          ),
        ),
      );
      if (!mounted) return;
      if (saved == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกตารางเวรจาก Google Sheets แล้ว')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถวิเคราะห์ Google Sheets แบบ Grid ได้: $error')),
        );
      }
    } finally {
      templateController?.dispose();
      if (mounted) setState(() => loadingGridRoster = false);
    }
  }

  Future<void> _openCroppedImageRosterReview() async {
    final workflow = widget.gridRosterWorkflow;
    final employeeRepository = widget.employeeRepository;
    final templateFactory = widget.shiftTemplateControllerFactory;
    if (workflow == null ||
        employeeRepository == null ||
        templateFactory == null ||
        loadingGridRoster) {
      return;
    }

    final capture = await Navigator.of(context).push<CroppedImageRosterCapture>(
      MaterialPageRoute(
        builder: (context) => CroppedImageRosterImportPage(
          serverAnalysisClient: workflow.sourceAnalysisClient,
        ),
      ),
    );
    if (!mounted || capture == null) return;

    setState(() => loadingGridRoster = true);
    ShiftTemplateController? templateController;
    try {
      if (!await _ensureNoPendingRecovery(workflow) || !mounted) return;
      final report = workflow.scanRecognizedImage(
        recognizedText: capture.text,
        sourceFingerprint: capture.sourceFingerprint,
        sourceFileName: capture.sourceFileName,
        sourceObservations: capture.currentTextSourceObservations,
        imageProvenance: capture.imageProvenance,
      );
      if (!mounted) return;
      if (report.assignments.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              report.warnings.join(' • ').isEmpty
                  ? 'ไม่พบรายการเวรจากภาพ กรุณาตรวจข้อความ OCR'
                  : report.warnings.join(' • '),
            ),
          ),
        );
        return;
      }

      final reviewInput = await _prepareGridReviewInput(
        workflow: workflow,
        employeeRepository: employeeRepository,
        report: report,
      );
      if (!mounted || reviewInput == null) return;
      final employees = reviewInput.employees;

      templateController = templateFactory();
      await templateController.load();
      if (!mounted) return;
      if (templateController.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(templateController.error!)),
        );
        return;
      }
      final templates = templateController.templates
          .where((template) => template.active)
          .toList(growable: false);

      final contextResult = await workflow.prepareReview(
        report: reviewInput.report,
        targetScheduleId: 'imported',
        targetScheduleName: 'Imported Roster',
        employees: employees,
        shiftTemplates: templates,
      );
      if (!mounted) return;
      if (contextResult case Failure<GridRosterImportReviewContext>()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(contextResult.message)),
        );
        return;
      }
      final reviewContext =
          (contextResult as Success<GridRosterImportReviewContext>).value;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: reviewContext,
            employees: employees,
            shiftTemplates: templates,
            employeeScopeSnapshot: reviewInput.scopeSnapshot,
            validateEmployeeScopeSelection: reviewInput.scopeSnapshot == null
                ? null
                : _validateEmployeeScopeSelection,
            defaultEmployeeId: reviewInput.defaultEmployeeId,
            sourceLabel: 'OCR: ${capture.sourceFileName}',
            sourceImageBytes: capture.croppedImageBytes,
          ),
        ),
      );
      if (!mounted) return;
      if (saved == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกตารางเวรจากภาพแล้ว')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถนำเข้าภาพตารางเวรได้: $error')),
        );
      }
    } finally {
      templateController?.dispose();
      if (mounted) setState(() => loadingGridRoster = false);
    }
  }


  Future<void> _openPdfRosterReview() async {
    final workflow = widget.gridRosterWorkflow;
    final employeeRepository = widget.employeeRepository;
    final templateFactory = widget.shiftTemplateControllerFactory;
    if (workflow == null ||
        employeeRepository == null ||
        templateFactory == null ||
        loadingGridRoster) {
      return;
    }

    final capture = await Navigator.of(context).push<PdfRosterImportCapture>(
      MaterialPageRoute(
        builder: (context) => const PdfRosterImportPage(),
      ),
    );
    if (!mounted || capture == null) return;

    setState(() => loadingGridRoster = true);
    ShiftTemplateController? templateController;
    try {
      if (!await _ensureNoPendingRecovery(workflow) || !mounted) return;
      final report = workflow.scanRecognizedPdfPages(
        recognizedTextSourceFileName: capture.sourceFileName,
        sourceFingerprint: capture.sourceFingerprint,
        pages: capture.pages,
      );
      if (report.assignments.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              report.warnings.join(' • ').isEmpty
                  ? 'ไม่พบรายการเวรใน PDF กรุณาตรวจข้อความ OCR ของแต่ละหน้า'
                  : report.warnings.join(' • '),
            ),
          ),
        );
        return;
      }

      final reviewInput = await _prepareGridReviewInput(
        workflow: workflow,
        employeeRepository: employeeRepository,
        report: report,
      );
      if (!mounted || reviewInput == null) return;
      final employees = reviewInput.employees;

      templateController = templateFactory();
      await templateController.load();
      if (!mounted) return;
      if (templateController.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(templateController.error!)),
        );
        return;
      }
      final templates = templateController.templates
          .where((template) => template.active)
          .toList(growable: false);

      final contextResult = await workflow.prepareReview(
        report: reviewInput.report,
        targetScheduleId: 'imported',
        targetScheduleName: 'Imported Roster',
        employees: employees,
        shiftTemplates: templates,
      );
      if (!mounted) return;
      if (contextResult case Failure<GridRosterImportReviewContext>()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(contextResult.message)),
        );
        return;
      }
      final reviewContext =
          (contextResult as Success<GridRosterImportReviewContext>).value;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: reviewContext,
            employees: employees,
            shiftTemplates: templates,
            employeeScopeSnapshot: reviewInput.scopeSnapshot,
            validateEmployeeScopeSelection: reviewInput.scopeSnapshot == null
                ? null
                : _validateEmployeeScopeSelection,
            defaultEmployeeId: reviewInput.defaultEmployeeId,
            sourceLabel: 'PDF: ${capture.sourceFileName}',
            pdfPageImages: {
              for (final page in capture.pageImages) page.pageIndex: page,
            },
          ),
        ),
      );
      if (!mounted) return;
      if (saved == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกตารางเวรจาก PDF แล้ว')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถนำเข้า PDF ตารางเวรได้: $error')),
        );
      }
    } finally {
      templateController?.dispose();
      if (mounted) setState(() => loadingGridRoster = false);
    }
  }

  Future<void> _openDelimitedGridRosterReview() async {
    final workflow = widget.gridRosterWorkflow;
    final employeeRepository = widget.employeeRepository;
    final templateFactory = widget.shiftTemplateControllerFactory;
    if (workflow == null ||
        employeeRepository == null ||
        templateFactory == null ||
        loadingGridRoster) {
      return;
    }

    setState(() => loadingGridRoster = true);
    ShiftTemplateController? templateController;
    try {
      final document = await delimitedRosterSource.pickAndReadDelimited();
      if (!mounted || document == null) return;
      final report = workflow.scanDelimitedDocument(
        document: document,
        fileName: document.sourceFileName ?? 'local.${document.extension}',
      );

      if (!await _ensureNoPendingRecovery(workflow) || !mounted) return;

      final reviewInput = await _prepareGridReviewInput(
        workflow: workflow,
        employeeRepository: employeeRepository,
        report: report,
      );
      if (!mounted || reviewInput == null) return;
      final employees = reviewInput.employees;

      templateController = templateFactory();
      await templateController.load();
      if (!mounted) return;
      if (templateController.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(templateController.error!)),
        );
        return;
      }
      final templates = templateController.templates
          .where((template) => template.active)
          .toList(growable: false);

      final contextResult = await workflow.prepareReview(
        report: reviewInput.report,
        targetScheduleId: 'imported',
        targetScheduleName: 'Imported Roster',
        employees: employees,
        shiftTemplates: templates,
      );
      if (!mounted) return;
      if (contextResult case Failure<GridRosterImportReviewContext>()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(contextResult.message)),
        );
        return;
      }
      final reviewContext =
          (contextResult as Success<GridRosterImportReviewContext>).value;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: reviewContext,
            employees: employees,
            shiftTemplates: templates,
            employeeScopeSnapshot: reviewInput.scopeSnapshot,
            validateEmployeeScopeSelection: reviewInput.scopeSnapshot == null
                ? null
                : _validateEmployeeScopeSelection,
            defaultEmployeeId: reviewInput.defaultEmployeeId,
          ),
        ),
      );
      if (!mounted) return;
      if (saved == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกตารางเวรจาก Grid แล้ว')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถวิเคราะห์ไฟล์ข้อความแบบ Grid ได้: $error')),
        );
      }
    } finally {
      templateController?.dispose();
      if (mounted) setState(() => loadingGridRoster = false);
    }
  }

  Future<void> _openColumnMapping() async {
    await Navigator.of(context).push<ColumnMapping>(
      MaterialPageRoute(
        builder: (context) => ColumnMappingPage(
          controller: mappingController,
          onNext: _runImport,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _runImport(ColumnMapping mapping) async {
    await controller.importRows(mapping);
    if (!mounted || controller.importSummary == null) return;
    final records = controller.shiftRecords;
    final schedule =
        widget.importedScheduleFactory?.call(records) ??
        const ImportedScheduleAdapter().createSchedule(records);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ImportSummaryPage(
          summary: controller.importSummary!,
          records: records,
          schedule: schedule,
          scheduleControllerFactory: widget.scheduleControllerFactory,
          workflowControllerFactory: widget.workflowControllerFactory,
          scheduleSaver: widget.scheduleSaver,
          existingScheduleLoader: widget.existingScheduleLoader,
          scheduleFactory: widget.importedScheduleFactory,
          controller: controller,
          employeeRepository: widget.employeeRepository,
          shiftTemplateControllerFactory: widget.shiftTemplateControllerFactory,
        ),
      ),
    );
  }

  Future<void> _pickExcelFile() async {
    setState(() {
      googleSheetsInfo = null;
      googleSheetsSource = null;
      googleSheetsError = null;
    });
    await controller.pickFile();
  }

  void _cancel() {
    controller.cancel();
    setState(() {
      googleSheetsInfo = null;
      googleSheetsSource = null;
      googleSheetsError = null;
    });
  }

  Future<void> _loadGoogleSheets() async {
    final input = googleSheetsInputController.text.trim();
    if (input.isEmpty || loadingGoogleSheets) return;

    GoogleApiClient? pendingClient;
    setState(() {
      loadingGoogleSheets = true;
      googleSheetsError = null;
    });
    try {
      final authService = widget.googleAuthService;
      if (authService == null) {
        throw StateError('Google authentication is unavailable.');
      }
      if (authService.account == null) {
        await authService.signIn();
      }
      if (authService.account == null) {
        throw StateError('Sign in to Google before loading a spreadsheet.');
      }
      final spreadsheetId = SheetsService.spreadsheetIdFromUrl(input);
      pendingClient = await authService.clientFor([
        ...GoogleScopes.spreadsheetRead,
        ...GoogleScopes.driveFileDiscovery,
      ]);
      final source =
          widget.googleSheetsImportDataSourceFactory?.call(pendingClient) ??
          GoogleSheetsImportDataSource(
            GoogleSheetsGateway(pendingClient),
            ownershipVerifier: GoogleDriveSpreadsheetOwnershipVerifier(
              client: pendingClient,
              gateway: const DriveOwnershipService(),
            ),
          );
      final info = await source.readMetadata(spreadsheetId);
      if (!mounted) {
        pendingClient.close();
        return;
      }
      googleSheetsClient?.close();
      googleSheetsClient = pendingClient;
      pendingClient = null;
      controller.cancel();
      mappingController.resetMapping();
      setState(() {
        googleSheetsSource = source;
        googleSheetsInfo = info;
      });
    } catch (error) {
      pendingClient?.close();
      if (!mounted) return;
      setState(() {
        googleSheetsError = error
            .toString()
            .replaceFirst('Bad state: ', '')
            .replaceFirst('FormatException: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          loadingGoogleSheets = false;
        });
      }
    }
  }

  Future<void> _pickGoogleSheetFromDrive() async {
    if (loadingGoogleSheets) return;
    GoogleApiClient? client;
    setState(() {
      loadingGoogleSheets = true;
      googleSheetsError = null;
    });
    try {
      final authService = widget.googleAuthService;
      if (authService == null) {
        throw StateError('Google authentication is unavailable.');
      }
      if (authService.account == null) {
        await authService.signIn();
      }
      if (authService.account == null) {
        throw StateError('Sign in to Google before choosing a spreadsheet.');
      }
      client = await authService.clientFor(
        const [GoogleScopes.driveMetadataReadOnly],
      );
      final sheets = await widget.driveOwnershipGateway.listOwnedSpreadsheets(
        client,
        limit: 50,
      );
      if (!mounted) return;
      final selected = await showDialog<RecentOwnedSheet>(
        context: context,
        builder: (context) => OwnedGoogleSheetPickerDialog(sheets: sheets),
      );
      if (selected == null || !mounted) return;
      googleSheetsInputController.text = selected.url;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        googleSheetsError = error
            .toString()
            .replaceFirst('Bad state: ', '')
            .replaceFirst('FormatException: ', '');
      });
      return;
    } finally {
      client?.close();
      if (mounted) {
        setState(() {
          loadingGoogleSheets = false;
        });
      }
    }
    await _loadGoogleSheets();
  }
}

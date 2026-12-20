import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/result/result.dart';
import '../../../../domain/entities/employee.dart';
import '../../../../domain/entities/schedule.dart';
import '../../../../domain/entities/shift_template.dart';
import '../../../admin/domain/organization_admin_gateway.dart';
import '../../application/grid_roster_canonical_converter.dart';
import '../../application/grid_roster_import_workflow.dart';
import '../../application/grid_roster_ocr_evidence_invalidator.dart';
import '../../application/grid_roster_review_session.dart';
import '../../../excel_import/application/roster_ocr_layout_candidate.dart';
import '../../../excel_import/data/pdf_roster_page_rasterizer.dart';
import '../../application/monthly_roster_section_parser.dart';
import '../../domain/monthly_roster_section.dart';
import '../../domain/grid_roster_import_provenance.dart';
import '../../domain/grid_roster_section_context.dart';
import '../../domain/roster_grid_axis_mapping.dart';
import '../../domain/normalized_cell.dart';
import '../../domain/roster_region_candidate.dart';
import '../../domain/roster_source_location.dart';
import '../../domain/roster_ocr_cell_bounds_validator.dart';
import '../../domain/roster_template_catalog.dart';
import '../../../configuration/domain/configuration_sync_metadata.dart';
import '../../../employees/application/employee_directory_scope_service.dart';
import '../../domain/shift_parser_input.dart';
import '../widgets/roster_image_cell_bounds_editor.dart';

/// Human review screen for a parsed multi-sheet Grid workbook.
///
/// No assignment is included by default. The reviewer must select each
/// employee and explicitly opt in before the canonical commit can proceed.
class GridRosterReviewPage extends StatefulWidget {
  const GridRosterReviewPage({
    required this.workflow,
    required this.contextSnapshot,
    required this.employees,
    required this.shiftTemplates,
    this.sourceLabel,
    this.defaultEmployeeId,
    this.employeeScopeSnapshot,
    this.validateEmployeeScopeSelection,
    this.sourceImageBytes,
    this.pdfPageImages = const {},
    super.key,
  });

  final GridRosterImportWorkflow workflow;
  final GridRosterImportReviewContext contextSnapshot;
  final List<Employee> employees;
  final List<ShiftTemplate> shiftTemplates;
  final String? sourceLabel;
  /// Preselects one guest-local owner in personal mode; assignments remain
  /// excluded until the reviewer explicitly opts them in.
  final String? defaultEmployeeId;
  final EmployeeDirectoryScopeSnapshot? employeeScopeSnapshot;
  final Future<bool> Function(
    EmployeeDirectoryScopeSnapshot snapshot,
    Set<String> selectedEmployeeIds,
  )? validateEmployeeScopeSelection;
  /// Exact cropped image used by OCR; kept in memory and never journaled.
  final Uint8List? sourceImageBytes;
  /// Rasterized PDF pages retained in memory and keyed by zero-based page index.
  final Map<int, RosterPdfPageImage> pdfPageImages;

  @override
  State<GridRosterReviewPage> createState() => _GridRosterReviewPageState();
}

class _GridRosterDepartmentScopeChoice {
  const _GridRosterDepartmentScopeChoice({
    required this.id,
    required this.code,
    required this.name,
    required this.usesOrganizationDepartmentIds,
    this.isActive = true,
  });

  final String id;
  final String code;
  final String name;
  final bool usesOrganizationDepartmentIds;
  final bool isActive;

  String get value =>
      '${usesOrganizationDepartmentIds ? 'organization' : 'local'}::$id';

  String get label =>
      '$code — $name${isActive ? '' : ' (ปิดใช้งาน)'}';

  bool includes(Employee employee) => usesOrganizationDepartmentIds
      ? employee.organizationDepartmentId == id
      : employee.department.id == id;
}

class _GridRosterReviewPageState extends State<GridRosterReviewPage> {
  final _reviewerController = TextEditingController();
  final Map<String, bool> _included = {};
  final Map<String, String?> _selectedEmployees = {};
  final Map<String, String?> _selectedTemplates = {};
  final Map<String, String> _manualStartTimeText = {};
  final Map<String, String> _manualEndTimeText = {};
  final Map<String, List<String>> _ocrDateObservationsByAssignment = {};
  final Map<String, List<String>> _ocrEmployeeObservationsByAssignment = {};
  final Map<String, List<String>> _ocrShiftObservationsByAssignment = {};
  final Map<String, String> _dateAnomalyChoices = {};
  final Map<String, bool> _sectionContextEnabled = {};
  final Map<String, Set<String>> _sectionEmployeeIds = {};
  final Map<String, Set<String>> _sectionShiftTemplateIds = {};
  final Map<String, GridRosterCalendarSystem> _sectionCalendarSystems = {};
  final Map<String, String> _sectionTimeZones = {};
  final Map<String, String> _sectionCalendarIds = {};
  final Map<String, _GridRosterDepartmentScopeChoice>
  _sectionDepartmentScopes = {};
  static const String _allDepartmentScopesValue = '\u0000all-departments';
  late GridRosterImportReviewContext _reviewContext;
  bool _saving = false;
  bool _recognizingEmbeddedMedia = false;
  bool _splittingRegions = false;
  bool _forceContextIsolation = false;
  final Set<String> _segmentedRegionSourceKeys = {};
  final Set<String> _groupedRegionSourceKeys = {};
  final Map<String, Set<String>> _selectedRegionIdsBySource = {};
  final Map<String, bool> _confirmOcrLayoutBySection = {};
  final Map<String, GridRosterOcrLayoutOrientation> _ocrOrientationBySection = {};
  final Map<String, List<String>> _ocrObservationIdsBySection = {};
  final Map<String, String> _selectedEmbeddedMediaSourceBySection = {};
  final Map<String, List<int>> _dateHeaderIndicesBySection = {};
  final Map<String, List<int>> _employeeHeaderIndicesBySection = {};
  final Map<String, String> _selectedOcrGeometryAssignmentBySection = {};
  final Map<String, String> _selectedOcrGeometryRoleBySection = {};
  final Map<String, Map<String, RosterSourceBounds>> _ocrCellBoundsByAssignment = {};
  List<RosterTemplateRecord> _personalTemplates = const [];
  List<RosterTemplateRecord> _organizationTemplates = const [];
  List<OrganizationMembership> _organizations = const [];
  ConfigurationSyncMetadata? _personalSyncMetadata;
  ConfigurationSyncMetadata? _organizationSyncMetadata;
  String? _selectedOrganizationId;
  String? _loadedTemplateUserNamespace;
  bool _loadingPersonalTemplates = false;
  String? _templateCatalogError;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reviewContext = widget.contextSnapshot;
    final defaultEmployeeId = widget.defaultEmployeeId;
    if (defaultEmployeeId != null) {
      for (final review in _reviewContext.session.assignments) {
        final sourceId = GridRosterCanonicalConverter.assignmentId(
          _reviewContext.session.sourceFingerprint,
          review.source,
        );
        _selectedEmployees[sourceId] = defaultEmployeeId;
      }
    }
    if (widget.workflow.templateCatalogService?.isAvailable ?? false) {
      unawaited(_loadPersonalTemplates());
    }
  }

  Future<void> _recognizeEmbeddedMedia() async {
    final previousContext = _reviewContext;
    final current = previousContext.session;
    if (current.embeddedMediaAssets.isEmpty || _recognizingEmbeddedMedia) return;
    setState(() {
      _recognizingEmbeddedMedia = true;
      _error = null;
    });
    try {
      final report = MonthlyRosterParseReport(
        sections: current.sections
            .map((review) => review.assessment.section)
            .toList(growable: false),
        warnings: current.warnings,
        sourceSheetCount: current.sourceSheetCount,
        sheetSummaries: current.sheetSummaries,
        sourceFingerprint: current.sourceFingerprint,
        sourceObservations: current.sourceObservations,
        imageProvenance: current.imageProvenance,
        regionCandidates: current.regionCandidates,
        embeddedMediaAssets: current.embeddedMediaAssets,
        embeddedMediaEvidence: current.embeddedMediaEvidence,
      );
      final enriched = await widget.workflow.recognizeEmbeddedWorkbookMedia(
        report: report,
      );
      final nextSession = widget.workflow.reviewSessionBuilder.build(
        report: enriched,
        employees: widget.employees,
        shiftTemplates: widget.shiftTemplates,
        sourceFingerprint: current.sourceFingerprint,
        targetScheduleId: current.targetScheduleId,
        targetScheduleRevision: current.targetScheduleRevision,
        sectionContexts: _sectionContextMap(
          current.sections.map((review) => review.assessment.section),
        ),
        contextIsolationEnabled: current.contextIsolationEnabled,
      );
      if (!mounted) return;
      if (!identical(_reviewContext.session, current)) {
        setState(() {
          _recognizingEmbeddedMedia = false;
          _error = 'ข้อมูลตรวจเวรเปลี่ยนระหว่างอ่านภาพ กรุณาตรวจสอบอีกครั้ง';
        });
        return;
      }
      setState(() {
        _reviewContext = GridRosterImportReviewContext(
          session: nextSession,
          targetSchedule: previousContext.targetSchedule,
          targetExisted: previousContext.targetExisted,
          sourceRevisionId: previousContext.sourceRevisionId,
          revisionDiff: previousContext.revisionDiff,
        );
        _recognizingEmbeddedMedia = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'OCR ภาพฝังเสร็จแล้ว: เพิ่มเฉพาะหลักฐานข้อความและพิกัด ยังไม่มีการสร้างรายการเวร',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _recognizingEmbeddedMedia = false;
        _error = 'อ่าน OCR จากภาพฝังไม่สำเร็จ: $error';
      });
    }
  }


  @override
  void dispose() {
    _reviewerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _reviewContext.session;
    final observationsBySource = <String, List<RosterSourceObservation>>{};
    final pageLayoutCandidateLabels = <String, String>{};
    for (final asset in session.embeddedMediaAssets) {
      for (final source in asset.sources) {
        pageLayoutCandidateLabels[asset.sourceIdentityFor(source)] =
            '${source.worksheetName} • ${asset.mediaPartName} • ${source.relationshipId}';
      }
    }
    for (final observation in session.sourceObservations) {
      final sourceScope =
          observation.sourceAssetId ?? 'page:${observation.pageIndex ?? 'none'}';
      observationsBySource.putIfAbsent(sourceScope, () => []).add(observation);
    }
    final pageLayoutCandidates = <String, RosterOcrLayoutCandidate?>{
      for (final entry in observationsBySource.entries)
        entry.key: entry.value.length < 2
            ? null
            : RosterOcrLayoutCandidate.buildFromSourceObservations(entry.value),
    };
    final ocrLayoutCandidate = pageLayoutCandidates.length == 1
        ? pageLayoutCandidates.values.single
        : null;
    final assignmentCount = session.assignments.length;
    final includedCount = _included.values.where((value) => value).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.sourceLabel == null
              ? 'ตรวจสอบตารางเวรแบบ Grid'
              : 'ตรวจสอบและกู้คืนตารางเวร',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: 'หน้าตรวจสอบตารางเวรจากต้นฉบับ',
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final contentWidth = constraints.maxWidth >= 1200
                  ? 1120.0
                  : constraints.maxWidth;
              return Center(
                child: SizedBox(
                  width: contentWidth,
                  height: constraints.maxHeight,
                  child: Column(
                    children: [
            Expanded(
              child: ListView(
                key: const ValueKey('grid-roster-review-list'),
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            container: true,
                            header: true,
                            excludeSemantics: true,
                            label: widget.sourceLabel ?? 'Workbook review',
                            child: Text(
                              widget.sourceLabel ?? 'Workbook review',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('จำนวน Worksheet ที่สแกน: ${session.sourceSheetCount}'),
                          Text('จำนวน Section: ${session.sections.length}'),
                          if (widget.sourceLabel != null) ...[
                            Text(
                              'ก่อนดำเนินการ: ${_assignmentCount(_reviewContext.targetSchedule)} '
                              'รายการใน Schedule ปัจจุบัน',
                            ),
                            Text('จาก Revision: $assignmentCount รายการ'),
                          ] else
                            Text('จำนวนรายการ: $assignmentCount'),
                          Semantics(
                            container: true,
                            explicitChildNodes: true,
                            liveRegion: true,
                            label:
                                'รายการเวรทั้งหมด $assignmentCount รายการ เลือกนำเข้า $includedCount รายการ',
                            child: Text(
                              'รายการที่เลือกนำเข้า: $includedCount',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (widget.defaultEmployeeId != null)
                            const Text(
                              'โหมดตารางส่วนตัว: ระบบเตรียมเจ้าของรายการให้แล้ว '
                              'แต่ยังไม่เลือกรายการใดเข้าตารางจนกว่าผู้ตรวจจะยืนยันเอง',
                            ),
                          Text(
                            'Target: ${session.targetScheduleId} • '
                            '${session.targetScheduleRevision}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _reviewerController,
                            decoration: const InputDecoration(
                              labelText: 'รหัสหรือชื่อผู้ตรวจสอบ',
                              helperText:
                                  'บันทึกเป็นข้อมูลที่ผู้ตรวจสอบระบุเอง ยังไม่ใช่การยืนยันตัวตน',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (session.sheetSummaries.any(
                    (summary) => summary.mergedRanges.isNotEmpty,
                  ))
                    Card(
                      child: ExpansionTile(
                        key: const PageStorageKey<String>(
                          'grid-roster-merged-range-evidence',
                        ),
                        title: const Text('ช่วงเซลล์ที่ผสานจากต้นฉบับ'),
                        subtitle: Text(
                          '${session.sheetSummaries.fold<int>(
                            0,
                            (count, summary) =>
                                count + summary.mergedRanges.length,
                          )} merged ranges จาก Worksheet ต้นฉบับ',
                        ),
                        children: [
                          for (final summary in session.sheetSummaries)
                            if (summary.mergedRanges.isNotEmpty)
                              ListTile(
                                dense: true,
                                title: Text(summary.title),
                                subtitle: Text(
                                  summary.mergedRanges
                                      .map((range) => range.rangeA1)
                                      .join(', '),
                                ),
                              ),
                        ],
                      ),
                    ),
                  if (session.embeddedMediaAssets.isNotEmpty)
                    Card(
                      child: ExpansionTile(
                        key: const PageStorageKey<String>(
                          'grid-roster-embedded-media-evidence',
                        ),
                        initiallyExpanded: true,
                        title: const Text('ภาพที่ฝังอยู่ใน Workbook ต้นฉบับ'),
                        subtitle: Text(
                          '${session.embeddedMediaAssets.length} ภาพ • '
                          'แสดงเป็นหลักฐานต้นฉบับ ไม่ใช่รายการเวรที่ยืนยันแล้ว',
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'การอ่านข้อความจากภาพจะทำเมื่อผู้ตรวจสั่งเท่านั้น '
                                  'และระบบจะไม่สร้างวัน บุคลากร หรือเวรจาก OCR โดยอัตโนมัติ',
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: _saving || _recognizingEmbeddedMedia
                                      ? null
                                      : _recognizeEmbeddedMedia,
                                  icon: _recognizingEmbeddedMedia
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.document_scanner_outlined),
                                  label: Text(
                                    _recognizingEmbeddedMedia
                                        ? 'กำลังอ่านภาพ...'
                                        : 'อ่าน OCR จากภาพที่ฝัง',
                                  ),
                                ),
                                for (final asset in session.embeddedMediaAssets) ...[
                                  const Divider(height: 24),
                                  Text(
                                    asset.mediaPartName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(
                                      asset.firstFramePngBytes ?? asset.bytes,
                                      height: 180,
                                      width: double.infinity,
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) =>
                                          const Text('ไม่สามารถแสดงภาพต้นฉบับนี้ได้'),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${asset.width} × ${asset.height} • ${asset.mimeType}',
                                  ),
                                  Text('Media SHA-256: ${asset.sha256}'),
                                  for (final source in asset.sources)
                                    Text(
                                      'Worksheet: ${source.worksheetName} • '
                                      '${source.anchorType} • '
                                      '${source.relationshipId} • '
                                      '${source.drawingPartName}'
                                      '${source.fromRowIndex == null ? '' : ' • แถว ${source.fromRowIndex! + 1}'}'
                                      '${source.fromColumnIndex == null ? '' : ' • คอลัมน์ ${source.fromColumnIndex! + 1}'}',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  for (final evidence in session.embeddedMediaEvidence)
                                    if (evidence.sha256 == asset.sha256)
                                      Text(
                                        'OCR observations: ${evidence.ocrObservationIds.length} • '
                                        'Workbook: ${evidence.workbookFingerprint}',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_reviewContext.revisionDiff != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'เปรียบเทียบกับ Import ที่บันทึกไว้ก่อนหน้า',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              _reviewContext.revisionDiff!.previousSourceFingerprint ==
                                      _reviewContext.revisionDiff!.currentSourceFingerprint
                                  ? 'Source fingerprint เหมือน revision ก่อนหน้า'
                                  : 'ตรวจพบ Source fingerprint เปลี่ยนจาก revision ก่อนหน้า',
                            ),
                            Text(
                              'ตำแหน่งเดิมที่ต้องยืนยันชื่อ/เวรใหม่: ${_reviewContext.revisionDiff!.matchedNeedsReviewCount}',
                            ),
                            Text(
                              'เพิ่ม ${_reviewContext.revisionDiff!.addedCount} • '
                              'ลบ ${_reviewContext.revisionDiff!.removedCount} • '
                              'เปลี่ยนวันที่ ${_reviewContext.revisionDiff!.changedCount} • '
                              'กำกวม ${_reviewContext.revisionDiff!.ambiguousCount}',
                            ),
                            const Text(
                              'ผลเปรียบเทียบเป็นเพียงคำแนะนำ ไม่มีการนำการตัดสินใจเดิมมาใช้โดยอัตโนมัติ '
                              'ต้องตรวจและยืนยันทุก Assignment ใน revision นี้ใหม่',
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (session.warnings.isNotEmpty)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Worksheet ที่อ่านไม่ครบหรือมีคำเตือน',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            for (final warning in session.warnings)
                              Text(warning),
                          ],
                        ),
                      ),
                    ),
                  if (session.regionCandidates.isNotEmpty)
                    Card(
                      child: ExpansionTile(
                        key: const PageStorageKey<String>(
                          'grid-roster-source-regions',
                        ),
                        title: const Text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)'),
                        subtitle: Text(
                          '${session.regionCandidates.length} candidate regions • '
                          'เป็นหลักฐานแบ่งพื้นที่ ไม่ใช่ Context ที่อนุมัติแล้ว',
                        ),
                        children: [
                          for (final region in session.regionCandidates)
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _selectedRegionIdsBySource[
                                    _regionSourceKey(region)
                                  ]?.contains(region.id) ??
                                  false,
                              onChanged: _saving || _splittingRegions
                                  ? null
                                  : (selected) => _toggleRegionSelection(
                                      region,
                                      selected == true,
                                    ),
                              title: Text(
                                '${region.sheetTitle.isEmpty ? 'Sheet ${region.sheetId}' : region.sheetTitle} • ${region.id}',
                              ),
                              subtitle: Text(
                                'แถว ${region.startRow + 1}–${region.endRow + 1} • '
                                'คอลัมน์ ${region.startColumn + 1}–${region.endColumn + 1} • '
                                '${region.sourceCells.length} source cells\n'
                                'แถวว่างคั่น: ${region.blankRowGaps.map((value) => value + 1).join(', ')} • '
                                'คอลัมน์ว่างคั่น: ${region.blankColumnGaps.map((value) => value + 1).join(', ')}\n'
                                'หลักฐาน: ${region.evidence.join(', ')}',
                              ),
                            ),
                          ..._buildRegionSplitActions(session.regionCandidates),
                        ],
                      ),
                    ),
                  if (widget.workflow.templateCatalogService != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Template ส่วนตัว (ใช้เป็นคำแนะนำเท่านั้น)',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'เก็บแยกตามบัญชีผู้ใช้ ระบบอ่านและวิเคราะห์ต้นฉบับก่อนเสมอ Template ไม่ล็อกแนวตาราง '
                              'ไม่เติมข้อมูลที่ไม่พบ และไม่เปลี่ยนผลการอ่านโดยอัตโนมัติ',
                            ),
                            if (_organizations.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              DropdownButtonFormField<String?>(
                                initialValue: _selectedOrganizationId,
                                decoration: const InputDecoration(
                                  labelText: 'ขอบเขต Template',
                                  border: OutlineInputBorder(),
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('ส่วนตัว'),
                                  ),
                                  for (final organization in _organizations)
                                    DropdownMenuItem<String?>(
                                      value: organization.id,
                                      child: Text(
                                        '${organization.name} · ${organization.role}',
                                      ),
                                    ),
                                ],
                                onChanged: _loadingPersonalTemplates
                                    ? null
                                    : _selectTemplateOrganization,
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              'พบ ${_visiblePersonalTemplates.length} Template '
                              '${_selectedOrganizationId == null ? 'ส่วนตัว' : 'องค์กร'}',
                            ),
                            if (_selectedOrganization != null &&
                                !_selectedOrganization!.canReviewRequests)
                              const Text(
                                'บัญชีนี้อ่าน Template องค์กรได้ แต่การบันทึกต้องมีบทบาท owner หรือ admin',
                              ),
                            if (_selectedCatalogSyncMetadata?.state ==
                                    ConfigurationSyncState.pendingUpload &&
                                _selectedCatalogSyncMetadata?.remoteVersion == 0 &&
                                _selectedCatalogSyncMetadata?.lastErrorCode ==
                                    'migration_approval_required')
                              MaterialBanner(
                                content: Text(
                                  'พบ Catalog ที่บันทึกไว้ ${_visiblePersonalTemplates.length} รายการ '
                                  'ยังไม่เคยย้ายขึ้นเซิร์ฟเวอร์ ตรวจสอบก่อนอนุมัติได้',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: _loadingPersonalTemplates ||
                                            !_canPromoteSelectedScope
                                        ? null
                                        : _reviewCatalogMigration,
                                    child: const Text('ตรวจสอบและย้าย Catalog'),
                                  ),
                                ],
                              ),
                            if (_selectedCatalogSyncMetadata?.state ==
                                    ConfigurationSyncState.conflict ||
                                _selectedCatalogSyncMetadata?.state ==
                                    ConfigurationSyncState.ambiguousWrite)
                              MaterialBanner(
                                content: Text(
                                  _selectedCatalogSyncMetadata?.state ==
                                          ConfigurationSyncState.ambiguousWrite
                                      ? 'ผลการบันทึก Catalog ยังไม่แน่ชัด ระบบจะไม่ส่งซ้ำเอง'
                                      : 'Catalog ในเครื่องและเซิร์ฟเวอร์ไม่ตรงกัน ต้องเลือกข้อมูลที่ต้องการใช้',
                                ),
                                actions: [
                                  if (_selectedCatalogSyncMetadata?.state ==
                                      ConfigurationSyncState.ambiguousWrite)
                                    TextButton(
                                      onPressed: _loadingPersonalTemplates
                                          ? null
                                          : _recoverCatalogAmbiguousWrite,
                                      child: const Text('ตรวจสอบผลการบันทึก'),
                                    ),
                                  TextButton(
                                    onPressed: _loadingPersonalTemplates
                                        ? null
                                        : _reviewCatalogConflict,
                                    child: const Text('เปรียบเทียบและเลือก'),
                                  ),
                                ],
                              ),
                            if (_templateCatalogError != null)
                              Text(
                                _templateCatalogError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _loadingPersonalTemplates
                                    ? null
                                    : _loadPersonalTemplates,
                                icon: _loadingPersonalTemplates
                                    ? const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.refresh),
                                label: const Text('โหลด/รีเฟรช Template'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (session.imageProvenance != null &&
                      (widget.sourceImageBytes == null ||
                          session.sourceObservations.isEmpty))
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          widget.sourceImageBytes == null
                              ? 'ไม่พบภาพคร็อปต้นฉบับในหน่วยความจำ กรุณานำเข้าภาพใหม่เพื่อยืนยันกรอบเซลล์ก่อนบันทึก'
                              : 'ข้อความ OCR ถูกแก้ไขหรือไม่มีพิกัดที่ตรงกับข้อความปัจจุบัน กรุณาอ่าน OCR ใหม่ก่อนยืนยันกรอบเซลล์',
                        ),
                      ),
                    ),
                  if (session.imageProvenance != null)
                    Card(
                      child: ExpansionTile(
                        title: const Text('หลักฐานแหล่งที่มาของภาพ'),
                        subtitle: Text(
                          '${session.imageProvenance!.sourceFileName} • '
                          'ภาพต้นฉบับ ${session.imageProvenance!.originalWidth}×'
                          '${session.imageProvenance!.originalHeight} → '
                          'ภาพที่ครอบ ${session.imageProvenance!.croppedWidth}×'
                          '${session.imageProvenance!.croppedHeight} • '
                          'พิกัดกลับสู่ภาพต้นฉบับ: '
                          '${session.imageProvenance!.hasOriginalImageTransform ? 'ทราบแล้ว' : 'ยังไม่ทราบ'}',
                        ),
                        children: [
                          ListTile(
                            dense: true,
                            title: const Text('Original image fingerprint'),
                            subtitle: Text(
                              session.imageProvenance!.originalFingerprint,
                            ),
                          ),
                          ListTile(
                            dense: true,
                            title: const Text('Cropped image fingerprint'),
                            subtitle: Text(
                              session.imageProvenance!.croppedFingerprint,
                            ),
                          ),
                          if (session.imageProvenance!.cropRectInOriginalImage != null)
                            ListTile(
                              dense: true,
                              title: const Text('Crop rectangle in original image'),
                              subtitle: Text(
                                '${session.imageProvenance!.cropRectInOriginalImage!.left}, '
                                '${session.imageProvenance!.cropRectInOriginalImage!.top} → '
                                '${session.imageProvenance!.cropRectInOriginalImage!.right}, '
                                '${session.imageProvenance!.cropRectInOriginalImage!.bottom}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (session.sourceObservations.isNotEmpty)
                    Card(
                      child: ExpansionTile(
                        title: const Text('หลักฐานตำแหน่งจาก OCR'),
                        subtitle: Text(
                          pageLayoutCandidates.length > 1
                              ? '${pageLayoutCandidates.length} แหล่งภาพ/หน้า • แยกพิกัด OCR ตามต้นฉบับ • ไม่รวม geometry ข้ามแหล่ง'
                              : '${session.sourceObservations.length} word/line observations • '
                                  '${ocrLayoutCandidate?.rows.length ?? 0} แถว / '
                                  '${ocrLayoutCandidate?.columns.length ?? 0} แนวจัดวาง • '
                                  '${ocrLayoutCandidate?.slots.length ?? 0} ตำแหน่งแถว×แนว • ไม่ใช่กรอบเซลล์เวร',
                        ),
                        children: [
                          if (pageLayoutCandidates.length > 1)
                            for (final entry in pageLayoutCandidates.entries)
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  '${pageLayoutCandidateLabels[entry.key] ?? (entry.key.startsWith('page:') ? 'PDF/ภาพ ${entry.key.substring(5)}' : 'ภาพ/Anchor')}'
                                  ': ${entry.value?.rows.length ?? 0} แถว / '
                                  '${entry.value?.columns.length ?? 0} แนว',
                                ),
                              ),
                          if (ocrLayoutCandidate != null)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                'แนวแถวและแนวจัดวางเป็นสมมติฐานจากตำแหน่ง OCR เท่านั้น '
                                'ยังไม่ระบุชื่อบุคลากร วันที่ หรือรหัสเวร '
                                'ตำแหน่งแถว×แนวเป็นเพียงจุดรวม observation ที่พบ '
                                'ไม่ใช่เซลล์จริงและห้ามใช้แทนการตรวจสอบต้นฉบับ',
                              ),
                            ),
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('กำหนดขอบเขต Observation และยืนยัน Layout แยกตาม Section ด้านล่าง'),
                          ),
                          for (final observation in session.sourceObservations)
                            ListTile(
                              dense: true,
                              title: Text(
                                observation.pageIndex == null
                                    ? observation.text
                                    : 'หน้า ${observation.pageIndex! + 1} • ${observation.text}',
                              ),
                              subtitle: Text(
                                'bounds: ${observation.bounds.left.toStringAsFixed(3)}, '
                                '${observation.bounds.top.toStringAsFixed(3)} → '
                                '${observation.bounds.right.toStringAsFixed(3)}, '
                                '${observation.bounds.bottom.toStringAsFixed(3)}'
                                '${observation.confidence == null ? '' : ' • confidence ${observation.confidence!.toStringAsFixed(1)}'}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  for (final section in session.sections) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              container: true,
                              header: true,
                              label: section.assessment.section.title,
                              child: Text(
                                section.assessment.section.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'สถานะ: ${section.assessment.readiness.name}',
                            ),
                            const SizedBox(height: 10),
                            _buildSectionContextControls(
                              section.assessment.section,
                              section,
                            ),
                            _buildTemplateCatalogControls(
                              section.assessment.section,
                              session.sourceFingerprint,
                            ),
                            if (session.sourceObservations.isNotEmpty)
                              _buildSectionOcrLayoutControls(section.assessment.section),
                            if (section.assessment.section.sourceCells.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              DropdownButtonFormField<RosterGridOrientation>(
                                key: ValueKey(
                                  'grid-roster-orientation-${section.assessment.section.sourceSheetId ?? 'local'}-${section.assessment.section.headerRowIndex}-${section.assessment.section.title}',
                                ),
                                initialValue: section.assessment.section.orientation,
                                decoration: const InputDecoration(
                                  labelText: 'แนววันที่ของ Section นี้',
                                  helperText:
                                      'เปลี่ยนได้เมื่อระบบตรวจจับไม่ตรงกับไฟล์ต้นฉบับ ระบบจะอ่านข้อมูลต้นฉบับใหม่และล้างตัวเลือกเดิม',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: RosterGridOrientation.datesAcrossColumns,
                                    child: Text('วันที่เรียงตามคอลัมน์'),
                                  ),
                                  DropdownMenuItem(
                                    value: RosterGridOrientation.datesDownRows,
                                    child: Text('วันที่เรียงตามแถว'),
                                  ),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (value) {
                                        if (value != null) {
                                          _selectOrientation(
                                            section.assessment.section,
                                            value,
                                          );
                                        }
                                      },
                              ),
                            ],
                            if (section.assessment.section.startDate != null &&
                                section.assessment.section.endDate != null)
                              Text(
                                'ช่วงวันที่: '
                                '${_date(section.assessment.section.startDate!)}'
                                ' – '
                                '${_date(section.assessment.section.endDate!)}',
                              ),
                            if (section.assessment.section.dateAnomalies.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Text(
                                'พบจุดผิดในหัวตารางวันที่',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              for (final anomaly
                                  in section.assessment.section.dateAnomalies)
                                _buildDateAnomalyCard(
                                  context,
                                  section.assessment.section,
                                  anomaly,
                                ),
                              Text(
                                _sectionDateChoiceLabel(
                                  section.assessment.section,
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                            for (final reason in section.assessment.reasonCodes)
                              Text(
                                '• $reason',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            if (section.assignments.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text('ไม่มีรายการเวรใน Section นี้'),
                              ),
                            for (final review in section.assignments)
                              _buildAssignmentCard(
                                context, review,
                                GridRosterCanonicalConverter.sectionIdFor(
                                  session.sourceFingerprint, section.assessment.section),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _commit,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(
                    _saving
                        ? 'กำลังตรวจสอบและบันทึก...'
                        : 'ยืนยันรายการที่เลือกและบันทึก',
                  ),
                ),
              ),
            ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  String _regionSourceKey(RosterRegionCandidate region) {
    final sourceKey = region.spreadsheetId.isNotEmpty
        ? region.spreadsheetId
        : region.spreadsheetTitle;
    return '$sourceKey|${region.sheetId}';
  }

  Map<String, List<RosterRegionCandidate>> _groupRegionCandidates(
    Iterable<RosterRegionCandidate> candidates,
  ) {
    final groups = <String, List<RosterRegionCandidate>>{};
    for (final candidate in candidates) {
      groups.putIfAbsent(_regionSourceKey(candidate), () => []).add(candidate);
    }
    return groups;
  }

  List<Widget> _buildRegionSplitActions(
    List<RosterRegionCandidate> candidates,
  ) {
    final groups = _groupRegionCandidates(candidates);
    return [
      for (final entry in groups.entries)
        if (entry.value.length > 1 ||
            _segmentedRegionSourceKeys.contains(entry.key) ||
            _groupedRegionSourceKeys.contains(entry.key))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'พบ ${entry.value.length} พื้นที่ใน '
                  '${entry.value.first.sheetTitle.isEmpty ? 'Sheet ${entry.value.first.sheetId}' : entry.value.first.sheetTitle}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 6),
                if (_segmentedRegionSourceKeys.contains(entry.key))
                  const Text('แยกเป็น Section อิสระแล้ว — กรุณาตรวจ Context ของแต่ละส่วน')
                else if (_groupedRegionSourceKeys.contains(entry.key))
                  const Text('รวมพื้นที่ที่เลือกเป็นกลุ่มแล้ว — กรุณาตรวจ Context และพิกัดต้นฉบับ')
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton(
                        onPressed: _splittingRegions || _saving
                            ? null
                            : () => _selectAllRegions(entry.key, entry.value),
                        child: const Text('เลือกทั้งหมด'),
                      ),
                      TextButton(
                        onPressed: _splittingRegions || _saving
                            ? null
                            : () => _clearRegionSelection(entry.key),
                        child: const Text('ล้างการเลือก'),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: _splittingRegions || _saving
                        ? null
                        : () => _splitSheetIntoCandidateRegions(entry.key),
                    icon: _splittingRegions
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.call_split),
                    label: const Text('ยืนยันแยกทุกพื้นที่เป็น Section'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _splittingRegions ||
                            _saving ||
                            (_selectedRegionIdsBySource[entry.key]?.length ?? 0) < 2
                        ? null
                        : () => _mergeSelectedRegionsIntoOneSection(entry.key),
                    icon: const Icon(Icons.merge_type),
                    label: Text(
                      'รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (${_selectedRegionIdsBySource[entry.key]?.length ?? 0})',
                    ),
                  ),
                ],
              ],
            ),
          ),
    ];
  }

  void _toggleRegionSelection(
    RosterRegionCandidate region,
    bool selected,
  ) {
    final sourceKey = _regionSourceKey(region);
    final next = {...?_selectedRegionIdsBySource[sourceKey]};
    if (selected) {
      next.add(region.id);
    } else {
      next.remove(region.id);
    }
    setState(() {
      if (next.isEmpty) {
        _selectedRegionIdsBySource.remove(sourceKey);
      } else {
        _selectedRegionIdsBySource[sourceKey] = next;
      }
    });
  }

  void _selectAllRegions(
    String sourceKey,
    List<RosterRegionCandidate> candidates,
  ) {
    setState(() {
      _selectedRegionIdsBySource[sourceKey] = {
        for (final candidate in candidates) candidate.id,
      };
    });
  }

  void _clearRegionSelection(String sourceKey) {
    setState(() => _selectedRegionIdsBySource.remove(sourceKey));
  }

  Future<void> _mergeSelectedRegionsIntoOneSection(String sourceKey) async {
    final currentContext = _reviewContext;
    final currentSession = currentContext.session;
    final candidates =
        _groupRegionCandidates(currentSession.regionCandidates)[sourceKey] ??
        const <RosterRegionCandidate>[];
    final selectedIds = _selectedRegionIdsBySource[sourceKey] ?? const <String>{};
    final selected = candidates
        .where((candidate) => selectedIds.contains(candidate.id))
        .toList(growable: false);
    final remaining = candidates
        .where((candidate) => !selectedIds.contains(candidate.id))
        .toList(growable: false);
    if (selected.length < 2 ||
        _groupedRegionSourceKeys.contains(sourceKey) ||
        _segmentedRegionSourceKeys.contains(sourceKey)) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ยืนยันรวมพื้นที่ตาราง'),
        content: Text(
          'จะรวมพื้นที่ที่เลือก ${selected.length} ส่วนเป็นกลุ่มวิเคราะห์เดียว '
          'โดยคงพิกัดเซลล์ต้นฉบับของทุกส่วน และแยกพื้นที่ที่ไม่ได้เลือกเป็น Section อิสระ '
          'การตัดสินใจตรวจเวรในชีตนี้จะถูกล้างและต้องตรวจใหม่',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('ยืนยันรวมพื้นที่'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _splittingRegions = true);
    try {
      final first = selected.first;
      final cellByCoordinate = <String, NormalizedCell>{};
      for (final cell in selected.expand((region) => region.sourceCells)) {
        final key = '${cell.sheetId}:${cell.rowIndex}:${cell.columnIndex}';
        final existing = cellByCoordinate[key];
        if (existing != null &&
            (existing.text != cell.text ||
                existing.rawValue != cell.rawValue ||
                existing.formula != cell.formula)) {
          throw StateError(
            'พบ source cell ซ้ำแต่เนื้อหาไม่ตรงกันที่ ${cell.a1}; ยกเลิกการรวมเพื่อรักษาหลักฐานต้นฉบับ',
          );
        }
        cellByCoordinate.putIfAbsent(key, () => cell);
      }
      final mergedCells = cellByCoordinate.values.toList()
        ..sort((left, right) {
          final rowOrder = left.rowIndex.compareTo(right.rowIndex);
          return rowOrder != 0
              ? rowOrder
              : left.columnIndex.compareTo(right.columnIndex);
        });
      int minimum(Iterable<int> values) =>
          values.reduce((left, right) => left < right ? left : right);
      int maximum(Iterable<int> values) =>
          values.reduce((left, right) => left > right ? left : right);
      final mergedRegion = RosterRegionCandidate(
        id: 'group:${selected.map((region) => region.id).join('+')}',
        spreadsheetId: first.spreadsheetId,
        spreadsheetTitle: first.spreadsheetTitle,
        sheetId: first.sheetId,
        sheetTitle: first.sheetTitle,
        timeZone: first.timeZone,
        sourceLocationKind: first.sourceLocationKind,
        startRow: minimum(selected.map((region) => region.startRow)),
        endRow: maximum(selected.map((region) => region.endRow)),
        startColumn: minimum(selected.map((region) => region.startColumn)),
        endColumn: maximum(selected.map((region) => region.endColumn)),
        sourceCells: mergedCells,
        evidence: {
          ...selected.expand((region) => region.evidence),
          'reviewer_confirmed_grouping',
          ...selected.map((region) => 'source_region:${region.id}'),
        }.toList(),
        blankRowGaps: selected
            .expand((region) => region.blankRowGaps)
            .toSet()
            .toList()
          ..sort(),
        blankColumnGaps: selected
            .expand((region) => region.blankColumnGaps)
            .toSet()
            .toList()
          ..sort(),
      );
      final parseRegions = [mergedRegion, ...remaining];
      final parsedSections = <MonthlyRosterSection>[];
      final parseWarnings = <String>[
        'ผู้ตรวจยืนยันรวม source regions: ${selected.map((region) => region.id).join(', ')}',
      ];
      const parser = MonthlyRosterSectionParser();
      for (final region in parseRegions) {
        final parsed = parser.parse(
          ShiftParserInput(
            spreadsheetId: region.spreadsheetId,
            spreadsheetTitle: region.spreadsheetTitle,
            sheetId: region.sheetId,
            sheetTitle: region.sheetTitle,
            timeZone: region.timeZone,
            cells: region.sourceCells,
            sourceLocationKind: region.sourceLocationKind,
            sourceRegionId: region.id,
            sourceRegionStartRow: region.startRow,
            sourceRegionEndRow: region.endRow,
            sourceRegionStartColumn: region.startColumn,
            sourceRegionEndColumn: region.endColumn,
          ),
        );
        if (parsed.sections.isEmpty) {
          final details = parsed.warnings.isEmpty
              ? 'ไม่พบ Section ที่อ่านได้'
              : parsed.warnings.join('\\n');
          throw StateError('กลุ่มพื้นที่ ${region.id}: $details');
        }
        parsedSections.addAll(parsed.sections);
        parseWarnings.addAll(parsed.warnings);
      }

      final firstRegion = candidates.first;
      bool belongsToSourceSheet(MonthlyRosterSection section) =>
          (section.sourceSpreadsheetId ?? '') == firstRegion.spreadsheetId &&
          section.sourceSheetId == firstRegion.sheetId;
      final oldSections = currentSession.sections
          .map((review) => review.assessment.section)
          .where(belongsToSourceSheet)
          .toList(growable: false);
      if (oldSections.isEmpty) {
        throw StateError('ไม่พบ Section เดิมของชีตที่เลือก');
      }
      final unaffectedSections = currentSession.sections
          .map((review) => review.assessment.section)
          .where((section) => !belongsToSourceSheet(section))
          .toList(growable: false);
      final nextSections = [...unaffectedSections, ...parsedSections];
      final nextAssignmentIds = [
        for (final section in nextSections)
          for (final assignment in section.assignments)
            GridRosterCanonicalConverter.assignmentId(
              currentSession.sourceFingerprint,
              assignment,
            ),
      ];
      if (nextAssignmentIds.toSet().length != nextAssignmentIds.length) {
        throw StateError(
          'พื้นที่ที่รวมมี source identity ซ้ำกัน จึงไม่สามารถยืนยันโดยเสี่ยงนำเข้าซ้ำได้',
        );
      }
      // The accepted sections now reference the synthetic grouped region ID.
      // Replace only this sheet's original candidates in the session evidence;
      // otherwise the durable provenance validator would see a section whose
      // sourceRegionId has no matching candidate/bounds record.
      final unaffectedRegionCandidates = currentSession.regionCandidates
          .where((region) => _regionSourceKey(region) != sourceKey)
          .toList(growable: false);
      final nextRegionCandidates = [
        ...unaffectedRegionCandidates,
        ...parseRegions,
      ];
      final report = MonthlyRosterParseReport(
        sections: nextSections,
        warnings: {...currentSession.warnings, ...parseWarnings}.toList(),
        sourceSheetCount: currentSession.sourceSheetCount,
        sheetSummaries: currentSession.sheetSummaries,
        sourceFingerprint: currentSession.sourceFingerprint,
        sourceObservations: currentSession.sourceObservations,
        imageProvenance: currentSession.imageProvenance,
        embeddedMediaAssets: currentSession.embeddedMediaAssets,
        embeddedMediaEvidence: currentSession.embeddedMediaEvidence,
        regionCandidates: nextRegionCandidates,
      );
      final nextSession = widget.workflow.reviewSessionBuilder.build(
        report: report,
        employees: widget.employees,
        shiftTemplates: widget.shiftTemplates,
        sourceFingerprint: currentSession.sourceFingerprint,
        targetScheduleId: currentSession.targetScheduleId,
        targetScheduleRevision: currentSession.targetScheduleRevision,
        sectionContexts: _sectionContextMap(nextSections),
        contextIsolationEnabled: true,
      );
      _clearReviewStateForReplacedSections(currentSession, oldSections);
      if (!mounted) return;
      setState(() {
        _reviewContext = GridRosterImportReviewContext(
          session: nextSession,
          targetSchedule: currentContext.targetSchedule,
          targetExisted: currentContext.targetExisted,
          sourceRevisionId: currentContext.sourceRevisionId,
          revisionDiff: currentContext.revisionDiff,
        );
        _groupedRegionSourceKeys.add(sourceKey);
        _selectedRegionIdsBySource.remove(sourceKey);
        _forceContextIsolation = true;
        _splittingRegions = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'รวมพื้นที่ที่เลือกเป็นกลุ่มเดียวแล้ว และแยกพื้นที่ที่ไม่ได้เลือกอีก ${remaining.length} ส่วน — กรุณาตรวจ Context ใหม่',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _splittingRegions = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('รวมพื้นที่ไม่สำเร็จ: $error')),
      );
    }
  }

  Future<void> _splitSheetIntoCandidateRegions(String sourceKey) async {
    final currentContext = _reviewContext;
    final currentSession = currentContext.session;
    final candidates =
        _groupRegionCandidates(currentSession.regionCandidates)[sourceKey] ??
        const <RosterRegionCandidate>[];
    if (candidates.length < 2 || _segmentedRegionSourceKeys.contains(sourceKey)) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ยืนยันแยกพื้นที่ตาราง'),
        content: Text(
          'ระบบจะอ่าน ${candidates.length} พื้นที่ในชีตนี้แยกกันตามพิกัดต้นฉบับ '
          'เพื่อสร้าง Section และ Context อิสระ โดยไม่ย้ายหรือเติมข้อมูลข้ามพื้นที่\\n\\n'
          'การตัดสินใจตรวจเวรในชีตนี้จะถูกล้างและต้องตรวจใหม่ ส่วนชีตอื่นจะคงเดิม '
          'หากพื้นที่เหล่านี้เป็นเพียงส่วนหนึ่งของตารางเดียวกัน ให้ยกเลิก',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('ยืนยันแยกพื้นที่'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _splittingRegions = true);
    try {
      final splitSections = <MonthlyRosterSection>[];
      final splitWarnings = <String>[];
      const parser = MonthlyRosterSectionParser();
      for (final region in candidates) {
        final parsed = parser.parse(
          ShiftParserInput(
            spreadsheetId: region.spreadsheetId,
            spreadsheetTitle: region.spreadsheetTitle,
            sheetId: region.sheetId,
            sheetTitle: region.sheetTitle,
            timeZone: region.timeZone,
            cells: region.sourceCells,
            sourceLocationKind: region.sourceLocationKind,
            sourceRegionId: region.id,
            sourceRegionStartRow: region.startRow,
            sourceRegionEndRow: region.endRow,
            sourceRegionStartColumn: region.startColumn,
            sourceRegionEndColumn: region.endColumn,
          ),
        );
        if (parsed.sections.isEmpty) {
          final details = parsed.warnings.isEmpty
              ? 'ไม่พบ Section ที่อ่านได้'
              : parsed.warnings.join('\\n');
          throw StateError('พื้นที่ ${region.id}: $details');
        }
        splitSections.addAll(parsed.sections);
        splitWarnings.addAll(parsed.warnings);
      }

      final firstRegion = candidates.first;
      bool belongsToSourceSheet(MonthlyRosterSection section) =>
          (section.sourceSpreadsheetId ?? '') == firstRegion.spreadsheetId &&
          section.sourceSheetId == firstRegion.sheetId;

      final oldSections = currentSession.sections
          .map((review) => review.assessment.section)
          .where(belongsToSourceSheet)
          .toList(growable: false);
      if (oldSections.isEmpty) {
        throw StateError('ไม่พบ Section เดิมของชีตที่เลือก');
      }
      final unaffectedSections = currentSession.sections
          .map((review) => review.assessment.section)
          .where((section) => !belongsToSourceSheet(section))
          .toList(growable: false);
      final nextSections = [...unaffectedSections, ...splitSections];
      final nextAssignmentIds = [
        for (final section in nextSections)
          for (final assignment in section.assignments)
            GridRosterCanonicalConverter.assignmentId(
              currentSession.sourceFingerprint,
              assignment,
            ),
      ];
      if (nextAssignmentIds.toSet().length != nextAssignmentIds.length) {
        throw StateError(
          'พื้นที่ที่เลือกมีพิกัดรายการซ้ำกัน จึงไม่สามารถแยกโดยไม่เสี่ยงนำเข้าซ้ำได้',
        );
      }

      final report = MonthlyRosterParseReport(
        sections: nextSections,
        warnings: {...currentSession.warnings, ...splitWarnings}.toList(),
        sourceSheetCount: currentSession.sourceSheetCount,
        sheetSummaries: currentSession.sheetSummaries,
        sourceFingerprint: currentSession.sourceFingerprint,
        sourceObservations: currentSession.sourceObservations,
        imageProvenance: currentSession.imageProvenance,
        embeddedMediaAssets: currentSession.embeddedMediaAssets,
        embeddedMediaEvidence: currentSession.embeddedMediaEvidence,
        regionCandidates: currentSession.regionCandidates,
      );
      final nextSession = widget.workflow.reviewSessionBuilder.build(
        report: report,
        employees: widget.employees,
        shiftTemplates: widget.shiftTemplates,
        sourceFingerprint: currentSession.sourceFingerprint,
        targetScheduleId: currentSession.targetScheduleId,
        targetScheduleRevision: currentSession.targetScheduleRevision,
        sectionContexts: _sectionContextMap(nextSections),
        contextIsolationEnabled: true,
      );
      // Clear the replaced sections' decisions only after every candidate has
      // parsed and the replacement review session has been built successfully.
      // A failed split must leave the reviewer's current decisions untouched.
      _clearReviewStateForReplacedSections(currentSession, oldSections);
      if (!mounted) return;
      setState(() {
        _reviewContext = GridRosterImportReviewContext(
          session: nextSession,
          targetSchedule: currentContext.targetSchedule,
          targetExisted: currentContext.targetExisted,
          sourceRevisionId: currentContext.sourceRevisionId,
          revisionDiff: currentContext.revisionDiff,
        );
        _segmentedRegionSourceKeys.add(sourceKey);
        _forceContextIsolation = true;
        _splittingRegions = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'แยกพื้นที่เป็น ${splitSections.length} Section แล้ว — ต้องตรวจ Context ของแต่ละส่วนก่อนบันทึก',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _splittingRegions = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('แยกพื้นที่ไม่สำเร็จ: $error')),
      );
    }
  }

  void _clearReviewStateForReplacedSections(
    GridRosterReviewSession session,
    List<MonthlyRosterSection> sections,
  ) {
    final assignmentIds = <String>{};
    final sectionIds = <String>{};
    final contextIds = <String>{};
    for (final section in sections) {
      sectionIds.add(
        GridRosterCanonicalConverter.sectionIdFor(
          session.sourceFingerprint,
          section,
        ),
      );
      _clearOcrCellMappingsForSection(section);
      contextIds.add(GridRosterSectionContext.idFor(section));
      for (final assignment in section.assignments) {
        assignmentIds.add(
          GridRosterCanonicalConverter.assignmentId(
            session.sourceFingerprint,
            assignment,
          ),
        );
      }
    }

    _included.removeWhere((key, _) => assignmentIds.contains(key));
    _selectedEmployees.removeWhere((key, _) => assignmentIds.contains(key));
    _selectedTemplates.removeWhere((key, _) => assignmentIds.contains(key));
    _manualStartTimeText.removeWhere((key, _) => assignmentIds.contains(key));
    _manualEndTimeText.removeWhere((key, _) => assignmentIds.contains(key));
    _ocrDateObservationsByAssignment.removeWhere(
      (key, _) => assignmentIds.contains(key),
    );
    _ocrEmployeeObservationsByAssignment.removeWhere(
      (key, _) => assignmentIds.contains(key),
    );
    _ocrShiftObservationsByAssignment.removeWhere(
      (key, _) => assignmentIds.contains(key),
    );
    _dateAnomalyChoices.removeWhere((key, _) => assignmentIds.contains(key));

    _sectionContextEnabled.removeWhere((key, _) => contextIds.contains(key));
    _sectionEmployeeIds.removeWhere((key, _) => contextIds.contains(key));
    _sectionShiftTemplateIds.removeWhere((key, _) => contextIds.contains(key));
    _sectionCalendarSystems.removeWhere((key, _) => contextIds.contains(key));
    _sectionTimeZones.removeWhere((key, _) => contextIds.contains(key));
    _sectionCalendarIds.removeWhere((key, _) => contextIds.contains(key));
    _sectionDepartmentScopes.removeWhere(
      (key, _) => contextIds.contains(key),
    );

    _confirmOcrLayoutBySection.removeWhere((key, _) => sectionIds.contains(key));
    _ocrOrientationBySection.removeWhere((key, _) => sectionIds.contains(key));
    _ocrObservationIdsBySection.removeWhere((key, _) => sectionIds.contains(key));
    _dateHeaderIndicesBySection.removeWhere((key, _) => sectionIds.contains(key));
    _employeeHeaderIndicesBySection.removeWhere((key, _) => sectionIds.contains(key));
  }

  String _sectionContextKey(MonthlyRosterSection section) =>
      GridRosterSectionContext.idFor(section);

  Map<String, GridRosterSectionContext> _sectionContextMap(
    Iterable<MonthlyRosterSection> sections,
  ) {
    final contexts = <String, GridRosterSectionContext>{};
    for (final source in sections) {
      final id = _sectionContextKey(source);
      if (!(_sectionContextEnabled[id] ?? false)) continue;
      final sourceLabels = <String>{
        ...source.rosterRows.map((row) => _normalizeShiftLabel(row.label)),
        ...source.assignments.map((assignment) =>
            _normalizeShiftLabel(assignment.rowLabel)),
      }..removeWhere((label) => label.isEmpty);
      final compatibleTemplateIds = widget.shiftTemplates
          .where((template) => template.active)
          .where((template) => [
                template.code,
                template.name,
                template.shortName,
              ].any((alias) =>
                  alias.trim().isNotEmpty &&
                  sourceLabels.contains(_normalizeShiftLabel(alias))))
          .map((template) => template.id)
          .toSet();
      final selectedTemplateIds =
          (_sectionShiftTemplateIds[id] ?? const <String>{})
              .intersection(compatibleTemplateIds);
      final selectedTemplates = widget.shiftTemplates
          .where((template) => selectedTemplateIds.contains(template.id))
          .toList(growable: false);
      final departmentScope = _sectionDepartmentScopes[id];
      contexts[id] = GridRosterSectionContext.forSection(
        section: source,
        sourceRevisionFingerprint: _reviewContext.session.sourceFingerprint,
        employeeIds: _sectionEmployeeIds[id] ?? const <String>{},
        shiftTemplates: selectedTemplates,
        calendarSystem: _sectionCalendarSystems[id] ?? GridRosterCalendarSystem.gregorian,
        timeZone: (_sectionTimeZones[id] ?? 'Asia/Bangkok').trim(),
        calendarId: _sectionCalendarIds[id]?.trim().isEmpty == true
            ? null
            : _sectionCalendarIds[id]?.trim(),
        departmentId: departmentScope?.id,
        usesOrganizationDepartmentIds:
            departmentScope?.usesOrganizationDepartmentIds ?? false,
      );
    }
    return contexts;
  }

  void _refreshSectionContexts() {
    final previous = _reviewContext;
    final contexts = _sectionContextMap(
      previous.session.sections.map((item) => item.assessment.section),
    );
    if (contexts.isNotEmpty) {
      for (final review in previous.session.assignments) {
        final sourceId = GridRosterCanonicalConverter.assignmentId(
          previous.session.sourceFingerprint,
          review.source,
        );
        final context = review.contextId == null
            ? null
            : contexts[review.contextId];
        if (context == null) {
          _included[sourceId] = false;
          _selectedEmployees.remove(sourceId);
          _selectedTemplates.remove(sourceId);
          _manualStartTimeText.remove(sourceId);
          _manualEndTimeText.remove(sourceId);
          continue;
        }
        final employeeId = _selectedEmployees[sourceId];
        if (employeeId != null && !context.employeeIds.contains(employeeId)) {
          _selectedEmployees.remove(sourceId);
        }
        final templateId = _selectedTemplates[sourceId];
        if (templateId != null && !context.shiftTemplateIds.contains(templateId)) {
          _selectedTemplates.remove(sourceId);
        }
      }
    }
    final session = widget.workflow.reviewSessionBuilder.build(
      report: MonthlyRosterParseReport(
        sections: previous.session.sections
            .map((item) => item.assessment.section)
            .toList(growable: false),
        warnings: previous.session.warnings,
        sourceSheetCount: previous.session.sourceSheetCount,
        sheetSummaries: previous.session.sheetSummaries,
        sourceObservations: previous.session.sourceObservations,
        imageProvenance: previous.session.imageProvenance,
        embeddedMediaAssets: previous.session.embeddedMediaAssets,
        embeddedMediaEvidence: previous.session.embeddedMediaEvidence,
        regionCandidates: previous.session.regionCandidates,
        sourceFingerprint: previous.session.sourceFingerprint,
      ),
      employees: widget.employees,
      shiftTemplates: widget.shiftTemplates,
      sourceFingerprint: previous.session.sourceFingerprint,
      targetScheduleId: previous.session.targetScheduleId,
      targetScheduleRevision: previous.session.targetScheduleRevision,
      sectionContexts: contexts,
      contextIsolationEnabled: contexts.isNotEmpty || _forceContextIsolation,
    );
    _reviewContext = GridRosterImportReviewContext(
      session: session,
      targetSchedule: previous.targetSchedule,
      targetExisted: previous.targetExisted,
      sourceRevisionId: previous.sourceRevisionId,
      revisionDiff: previous.revisionDiff,
    );
  }

  List<RosterTemplateRecord> get _visiblePersonalTemplates {
    final activeNamespace =
        widget.workflow.templateCatalogService?.authenticatedUserNamespace;
    if (activeNamespace == null ||
        activeNamespace != _loadedTemplateUserNamespace) {
      return const [];
    }
    return _selectedOrganizationId == null
        ? _personalTemplates
        : _organizationTemplates;
  }

  OrganizationMembership? get _selectedOrganization {
    final id = _selectedOrganizationId;
    if (id == null) return null;
    for (final organization in _organizations) {
      if (organization.id == id) return organization;
    }
    return null;
  }

  RosterTemplateScope? get _selectedTemplateScope {
    final id = _selectedOrganizationId;
    if (id == null) return null;
    return RosterTemplateScope(
      type: RosterTemplateScopeType.organization,
      scopeId: id,
    );
  }

  bool get _canPromoteSelectedScope =>
      _selectedOrganization?.canReviewRequests ?? _selectedOrganizationId == null;

  ConfigurationSyncMetadata? get _selectedCatalogSyncMetadata =>
      _selectedOrganizationId == null
      ? _personalSyncMetadata
      : _organizationSyncMetadata;

  Future<void> _loadPersonalTemplates() async {
    final service = widget.workflow.templateCatalogService;
    if (service == null) return;
    setState(() {
      _loadingPersonalTemplates = true;
      _templateCatalogError = null;
    });
    try {
      final requestedNamespace = service.authenticatedUserNamespace;
      if (requestedNamespace == null) {
        throw StateError(
          'กรุณาเข้าสู่ระบบด้วยบัญชีที่ยืนยันตัวตนก่อนใช้ Template ส่วนตัว',
        );
      }
      final catalog = await service.loadPersonalCatalog();
      final personalMetadata = await service.loadSyncMetadata();
      List<OrganizationMembership> organizations = const [];
      String? organizationsError;
      try {
        organizations = await service.loadAvailableOrganizations();
      } on Object catch (error) {
        // An organization-list outage must not hide a valid personal catalog.
        organizationsError = error.toString();
      }
      if (!mounted) return;
      if (service.authenticatedUserNamespace != requestedNamespace) {
        throw StateError(
          'บัญชีผู้ใช้เปลี่ยนระหว่างโหลด Template กรุณาโหลดรายการอีกครั้ง',
        );
      }
      final selectedId = _selectedOrganizationId;
      final selectedStillAvailable = selectedId == null ||
          organizations.any((organization) => organization.id == selectedId);
      setState(() {
        _personalTemplates = catalog.templates;
        _personalSyncMetadata = personalMetadata;
        _organizations = organizations;
        _templateCatalogError = organizationsError;
        _loadedTemplateUserNamespace = requestedNamespace;
        if (!selectedStillAvailable) {
          _selectedOrganizationId = null;
          _organizationTemplates = const [];
          _organizationSyncMetadata = null;
        }
      });
      if (selectedStillAvailable && selectedId != null) {
        await _loadOrganizationTemplates(selectedId);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _personalTemplates = const [];
        _organizationTemplates = const [];
        _organizations = const [];
        _loadedTemplateUserNamespace = null;
        _templateCatalogError = error.toString();
      });
    } finally {
      if (mounted) setState(() => _loadingPersonalTemplates = false);
    }
  }

  Future<void> _selectTemplateOrganization(String? organizationId) async {
    setState(() {
      _selectedOrganizationId = organizationId;
      _organizationTemplates = const [];
      _organizationSyncMetadata = null;
      _templateCatalogError = null;
    });
    if (organizationId != null) {
      await _loadOrganizationTemplates(organizationId);
    }
  }

  Future<void> _loadOrganizationTemplates(String organizationId) async {
    final service = widget.workflow.templateCatalogService;
    if (service == null) return;
    final requestedNamespace = service.authenticatedUserNamespace;
    if (requestedNamespace == null) return;
    setState(() {
      _loadingPersonalTemplates = true;
      _templateCatalogError = null;
    });
    try {
      final scope = RosterTemplateScope(
        type: RosterTemplateScopeType.organization,
        scopeId: organizationId,
      );
      final catalog = await service.loadOrganizationCatalog(
        organizationId: organizationId,
      );
      final metadata = await service.loadSyncMetadata(scope: scope);
      if (!mounted) return;
      if (service.authenticatedUserNamespace != requestedNamespace ||
          _selectedOrganizationId != organizationId ||
          !_organizations.any((organization) => organization.id == organizationId)) {
        throw StateError(
          'สิทธิ์หรือบัญชีองค์กรเปลี่ยนระหว่างโหลด Template กรุณาโหลดรายการใหม่',
        );
      }
      setState(() {
        _organizationTemplates = catalog.templates;
        _organizationSyncMetadata = metadata;
        _loadedTemplateUserNamespace = requestedNamespace;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _organizationTemplates = const [];
        _organizationSyncMetadata = null;
        _templateCatalogError = error.toString();
      });
    } finally {
      if (mounted) setState(() => _loadingPersonalTemplates = false);
    }
  }

  Future<void> _reviewCatalogMigration() async {
    final service = widget.workflow.templateCatalogService;
    if (service == null || !_canPromoteSelectedScope) return;
    final templates = _visiblePersonalTemplates;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ตรวจสอบ Catalog ก่อนย้าย'),
        content: SizedBox(
          width: 520,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('จะย้าย Template ${templates.length} รายการในขอบเขตที่เลือก'),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    for (final template in templates)
                      ListTile(
                        dense: true,
                        title: Text(template.title),
                        subtitle: Text(
                          '${template.revisions.length} Revision · '
                          '${template.current.layout.orientation.name}',
                        ),
                      ),
                  ],
                ),
              ),
              const Text('ไม่มีการย้ายข้อมูลจนกว่าจะกดยืนยัน และข้อมูลต้นฉบับในเครื่องจะไม่ถูกลบ'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('อนุมัติการย้าย'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    try {
      await service.migrateLocalData(
        scope: _selectedTemplateScope,
        explicitlyApproved: true,
        expectedCatalog: RosterTemplateCatalog(templates),
      );
      await _loadPersonalTemplates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ย้าย Catalog สำเร็จและตรวจสอบการบันทึกกับเซิร์ฟเวอร์แล้ว')),
      );
    } on Object catch (error) {
      await _loadPersonalTemplates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ย้าย Catalog ไม่สำเร็จ: $error')),
      );
    }
  }

  Future<void> _recoverCatalogAmbiguousWrite() async {
    final service = widget.workflow.templateCatalogService;
    if (service == null) return;
    try {
      final recovered = await service.recoverAmbiguousWrite(
        scope: _selectedTemplateScope,
      );
      if (recovered) await _loadPersonalTemplates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            recovered
                ? 'ยืนยันผลการบันทึก Catalog จากข้อมูลที่อ่านกลับแล้ว'
                : 'ยังยืนยันผลไม่ได้ ระบบไม่ได้ส่งข้อมูลซ้ำ กรุณาเปรียบเทียบข้อมูลทั้งสองฝั่ง',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ตรวจสอบผลการบันทึกไม่สำเร็จ: $error')),
      );
    }
  }

  Future<void> _reviewCatalogConflict() async {
    final service = widget.workflow.templateCatalogService;
    if (service == null) return;
    final List<RosterTemplateRecord> remote;
    try {
      final snapshot = await service.loadRemoteSnapshot(
        scope: _selectedTemplateScope,
      );
      remote = snapshot.templates;
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('อ่าน Catalog จากเซิร์ฟเวอร์ไม่สำเร็จ: $error')),
      );
      return;
    }
    if (!mounted) return;
    final local = _visiblePersonalTemplates;
    final choice = await showDialog<_RosterTemplateConflictChoice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('เปรียบเทียบ Catalog'),
        content: SizedBox(
          width: 560,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ในอุปกรณ์นี้: ${local.length} Template'),
              Text('บนเซิร์ฟเวอร์: ${remote.length} Template'),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    const Text('ในอุปกรณ์', style: TextStyle(fontWeight: FontWeight.w700)),
                    for (final template in local)
                      ListTile(
                        dense: true,
                        title: Text(template.title),
                        subtitle: Text('${template.revisions.length} Revision'),
                      ),
                    const Divider(),
                    const Text('บนเซิร์ฟเวอร์', style: TextStyle(fontWeight: FontWeight.w700)),
                    for (final template in remote)
                      ListTile(
                        dense: true,
                        title: Text(template.title),
                        subtitle: Text('${template.revisions.length} Revision'),
                      ),
                  ],
                ),
              ),
              const Text('เลือกใช้ข้อมูลเซิร์ฟเวอร์ หรือเขียนข้อมูลในเครื่องเป็นเวอร์ชันใหม่'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              _RosterTemplateConflictChoice.useRemote,
            ),
            child: const Text('ใช้ข้อมูลเซิร์ฟเวอร์'),
          ),
          if (_canPromoteSelectedScope)
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                _RosterTemplateConflictChoice.keepLocal,
              ),
              child: const Text('เก็บข้อมูลในเครื่อง'),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    try {
      await service.resolveConflict(
        scope: _selectedTemplateScope,
        useRemote: choice == _RosterTemplateConflictChoice.useRemote,
      );
      await _loadPersonalTemplates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            choice == _RosterTemplateConflictChoice.useRemote
                ? 'ใช้ Catalog จากเซิร์ฟเวอร์แล้ว'
                : 'บันทึก Catalog ในเครื่องเป็นเวอร์ชันใหม่แล้ว',
          ),
        ),
      );
    } on Object catch (error) {
      await _loadPersonalTemplates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('แก้ Conflict ของ Catalog ไม่สำเร็จ: $error')),
      );
    }
  }

  Widget _buildTemplateCatalogControls(
    MonthlyRosterSection section,
    String sourceFingerprint,
  ) {
    final service = widget.workflow.templateCatalogService;
    if (service == null) return const SizedBox.shrink();
    final matches = service.compatibleTemplatesForSection(
      section: section,
      sourceFingerprint: sourceFingerprint,
      templates: _visiblePersonalTemplates,
      scope: _selectedTemplateScope,
    );
    final canPromote =
        section.dateAnomalies.isEmpty &&
        section.dateColumns.isNotEmpty &&
        section.rosterRows.isNotEmpty &&
        _canPromoteSelectedScope;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (matches.isNotEmpty)
            Text(
              'พบ Template ที่ตรงกับโครงสร้างต้นฉบับ: '
              '${matches.map((template) => template.title).join(', ')} '
              '(เป็นคำแนะนำ ไม่ได้นำมาแทนการอ่านต้นฉบับ)',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else if (_visiblePersonalTemplates.isNotEmpty)
            Text(
              'ไม่พบ Template ที่ตรงกัน — ใช้ผลวิเคราะห์จากต้นฉบับต่อไป',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (canPromote)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () => _saveSectionAsPersonalTemplate(
                        section,
                        sourceFingerprint,
                      ),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(
                  _selectedOrganization == null
                      ? 'บันทึกโครงสร้างนี้เป็น Template ส่วนตัว'
                      : 'บันทึกโครงสร้างนี้เป็น Template ขององค์กร ${_selectedOrganization!.name}',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _saveSectionAsPersonalTemplate(
    MonthlyRosterSection section,
    String sourceFingerprint,
  ) async {
    final service = widget.workflow.templateCatalogService;
    if (service == null) return;

    final titleController = TextEditingController(text: section.title);
    var explicitlyApproved = false;
    final navigator = Navigator.of(context);
    final route = DialogRoute<bool>(
      context: context,
      themes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(
            _selectedOrganization == null
                ? 'บันทึก Layout เป็น Template ส่วนตัว'
                : 'บันทึก Layout เป็น Template ขององค์กร ${_selectedOrganization!.name}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: false,
                decoration: const InputDecoration(
                  labelText: 'ชื่อ Template',
                  helperText: 'บันทึกเฉพาะโครงสร้างแกนวันที่/รายการและป้ายกะ',
                ),
              ),
              CheckboxListTile(
                value: explicitlyApproved,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (value) => setDialogState(
                  () => explicitlyApproved = value ?? false,
                ),
                title: const Text(
                  'ยืนยันว่าตรวจโครงสร้างจากต้นฉบับนี้แล้ว '
                  'และอนุญาตให้บันทึกไว้ในขอบเขต Template ที่เลือก',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('ยกเลิก'),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: titleController,
              builder: (context, value, child) => FilledButton(
                onPressed: explicitlyApproved && value.text.trim().isNotEmpty
                    ? () => Navigator.of(dialogContext).pop(true)
                    : null,
                child: const Text('บันทึก Template'),
              ),
            ),
          ],
        ),
      ),
    );

    final bool? approved;
    var title = '';
    try {
      approved = await navigator.push(route);
      title = titleController.text.trim();
    } finally {
      // Navigator.push completes when pop starts; keep the controller alive
      // until the reverse transition has removed the dialog's TextField.
      await route.completed;
      titleController.dispose();
    }
    if (approved != true || !mounted || title.isEmpty) return;

    try {
      final promotion = await service.promoteReviewedSection(
        section: section,
        sourceFingerprint: sourceFingerprint,
        title: title,
        explicitlyApproved: true,
        scope: _selectedTemplateScope,
      );
      await _loadPersonalTemplates();
      if (!mounted) return;
      final message = switch (promotion.status) {
        RosterTemplatePromotionStatus.promoted =>
          'บันทึก Template แล้ว: ${promotion.template.title}',
        RosterTemplatePromotionStatus.revised =>
          'เพิ่ม Revision ของ Template แล้ว: ${promotion.template.title}',
        RosterTemplatePromotionStatus.duplicate =>
          'มี Template โครงสร้างนี้อยู่แล้ว: ${promotion.template.title}',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } on Object catch (error) {
      await _loadPersonalTemplates();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('บันทึก Template ไม่สำเร็จ: $error')),
      );
    }
  }

  List<_GridRosterDepartmentScopeChoice> _departmentScopeChoices() {
    final organizationScope =
        widget.employeeScopeSnapshot?.isOrganizationScope ?? false;
    final choices = <String, _GridRosterDepartmentScopeChoice>{};
    for (final employee in widget.employees.where((item) => item.active)) {
      final choice = organizationScope
          ? employee.organizationDepartmentId?.trim().isNotEmpty == true
              ? _GridRosterDepartmentScopeChoice(
                  id: employee.organizationDepartmentId!.trim(),
                  code: employee.organizationDepartmentCode?.trim().isNotEmpty ==
                          true
                      ? employee.organizationDepartmentCode!.trim()
                      : 'ORG',
                  name: employee.organizationDepartmentName?.trim().isNotEmpty ==
                          true
                      ? employee.organizationDepartmentName!.trim()
                      : employee.organizationDepartmentId!.trim(),
                  usesOrganizationDepartmentIds: true,
                  isActive: employee.organizationDepartmentIsActive ?? true,
                )
              : null
          : _GridRosterDepartmentScopeChoice(
              id: employee.department.id,
              code: employee.department.code,
              name: employee.department.name,
              usesOrganizationDepartmentIds: false,
            );
      if (choice != null) choices.putIfAbsent(choice.value, () => choice);
    }
    final result = choices.values.toList()
      ..sort((left, right) {
        final byName = left.name.toLowerCase().compareTo(
          right.name.toLowerCase(),
        );
        return byName != 0 ? byName : left.id.compareTo(right.id);
      });
    return result;
  }

  Widget _buildSectionContextControls(
    MonthlyRosterSection source,
    GridRosterSectionReview review,
  ) {
    final id = _sectionContextKey(source);
    final enabled = _sectionContextEnabled[id] ?? false;
    final employeeIds = _sectionEmployeeIds[id] ?? const <String>{};
    final departmentChoices = _departmentScopeChoices();
    final selectedDepartment = _sectionDepartmentScopes[id];
    final Map<String, _GridRosterDepartmentScopeChoice> choicesByValue = {
      for (final choice in departmentChoices) choice.value: choice,
    };
    if (selectedDepartment != null) {
      choicesByValue[selectedDepartment.value] = selectedDepartment;
    }
    final departmentOptions = [
      const DropdownMenuItem<String>(
        value: _allDepartmentScopesValue,
        child: Text('ไม่จำกัดแผนก'),
      ),
      if (selectedDepartment case final selected?
          when !departmentChoices.any(
            (choice) => choice.value == selected.value,
          ))
        DropdownMenuItem<String>(
          value: selected.value,
          enabled: false,
          child: Text('ไม่พบแผนกเดิม (${selected.id})'),
        ),
      for (final choice in departmentChoices)
        DropdownMenuItem<String>(
          value: choice.value,
          child: Text(choice.label),
        ),
    ];
    final sourceLabels = <String>{
      ...source.rosterRows.map((row) => _normalizeShiftLabel(row.label)),
      ...source.assignments.map(
        (assignment) => _normalizeShiftLabel(assignment.rowLabel),
      ),
    }..removeWhere((label) => label.isEmpty);
    final compatibleTemplates = widget.shiftTemplates
        .where((template) => template.active)
        .where(
          (template) => [
            template.code,
            template.name,
            template.shortName,
          ].any(
            (alias) =>
                alias.trim().isNotEmpty &&
                sourceLabels.contains(_normalizeShiftLabel(alias)),
          ),
        )
        .toList(growable: false);
    final templateIds = (_sectionShiftTemplateIds[id] ?? const <String>{})
        .intersection(
          compatibleTemplates.map((template) => template.id).toSet(),
        );
    final scopedEmployees = widget.employees.where((employee) {
      if (!employee.active) return false;
      return selectedDepartment == null ||
          selectedDepartment.includes(employee);
    }).toList(growable: false);

    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: enabled,
              title: const Text('แยก Context ของ Section นี้'),
              subtitle: Text(
                enabled
                    ? 'เปิดการแยกพนักงานและกฎเวร ไม่ใช้ค่าเริ่มต้นร่วมจาก Section อื่น'
                    : 'ยังใช้โหมดเดิมร่วมกัน จนกว่าจะเปิดการแยก Context',
              ),
              onChanged: _saving
                  ? null
                  : (value) => setState(() {
                      _sectionContextEnabled[id] = value ?? false;
                      _refreshSectionContexts();
                    }),
            ),
            if (enabled) ...[
              if (departmentOptions.length > 1)
                DropdownButtonFormField<String>(
                  key: ValueKey('context-department-$id'),
                  initialValue:
                      selectedDepartment?.value ?? _allDepartmentScopesValue,
                  decoration: InputDecoration(
                    labelText: 'แผนก/หน่วยงานของ Section',
                    helperText: widget.employeeScopeSnapshot?.isOrganizationScope ==
                            true
                        ? 'ใช้รหัสแผนกจากสมาชิกองค์กรที่ได้รับอนุญาต ไม่ใช้แผนกส่วนตัวที่มีชื่อซ้ำ'
                        : 'เลือกแผนกเพื่อจำกัดรายชื่อบุคลากรของ Section นี้',
                    border: const OutlineInputBorder(),
                  ),
                  items: departmentOptions,
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() {
                            if (value == _allDepartmentScopesValue) {
                              _sectionDepartmentScopes.remove(id);
                            } else {
                              final selection = choicesByValue[value];
                              if (selection != null) {
                                _sectionDepartmentScopes[id] = selection;
                              }
                            }
                            final nextScope = _sectionDepartmentScopes[id];
                            final permittedIds = widget.employees
                                .where(
                                  (employee) =>
                                      employee.active &&
                                      (nextScope == null ||
                                          nextScope.includes(employee)),
                                )
                                .map((employee) => employee.id)
                                .toSet();
                            _sectionEmployeeIds[id] =
                                employeeIds.intersection(permittedIds);
                            _refreshSectionContexts();
                          });
                        },
                ),
              if (review.context?.departmentId != null)
                Text(
                  '${review.context!.usesOrganizationDepartmentIds ? 'รหัสแผนกองค์กร' : 'รหัสแผนกส่วนตัว'}: ${review.context!.departmentId}',
                  key: ValueKey('context-department-scope-$id'),
                ),
              if (widget.employeeScopeSnapshot?.isOrganizationScope == true &&
                  departmentChoices.isEmpty)
                const Text(
                  'ไม่พบแผนกที่ผูกกับสมาชิกในองค์กรนี้ รายชื่อบุคลากรยังไม่ถูกกรองตามแผนก',
                ),
              DropdownButtonFormField<GridRosterCalendarSystem>(
                key: ValueKey('context-calendar-$id'),
                initialValue:
                    _sectionCalendarSystems[id] ??
                    GridRosterCalendarSystem.gregorian,
                decoration: const InputDecoration(
                  labelText: 'ระบบปฏิทินของ Section',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: GridRosterCalendarSystem.gregorian,
                    child: Text('คริสต์ศักราช (ค.ศ.)'),
                  ),
                  DropdownMenuItem(
                    value: GridRosterCalendarSystem.thaiBuddhist,
                    child: Text('พุทธศักราช (พ.ศ.)'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        if (value != null) _sectionCalendarSystems[id] = value;
                        _refreshSectionContexts();
                      }),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('context-timezone-$id'),
                initialValue: _sectionTimeZones[id] ?? 'Asia/Bangkok',
                decoration: const InputDecoration(
                  labelText: 'เขตเวลา',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'Asia/Bangkok',
                    child: Text('Asia/Bangkok'),
                  ),
                  DropdownMenuItem(value: 'UTC', child: Text('UTC')),
                  DropdownMenuItem(
                    value: 'Asia/Singapore',
                    child: Text('Asia/Singapore'),
                  ),
                  DropdownMenuItem(
                    value: 'Asia/Tokyo',
                    child: Text('Asia/Tokyo'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        if (value != null) _sectionTimeZones[id] = value;
                        _refreshSectionContexts();
                      }),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: ValueKey('context-calendar-id-$id'),
                initialValue: _sectionCalendarIds[id] ?? '',
                decoration: const InputDecoration(
                  labelText: 'Calendar ID (ถ้าต้องการระบุปฏิทินปลายทาง)',
                  border: OutlineInputBorder(),
                ),
                onFieldSubmitted: _saving
                    ? null
                    : (value) => setState(() {
                        _sectionCalendarIds[id] = value.trim();
                        _refreshSectionContexts();
                      }),
              ),
              const SizedBox(height: 8),
              Text(
                'บุคลากรที่อนุญาตใน Section นี้',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (scopedEmployees.isEmpty)
                const Text('ไม่พบรายชื่อบุคลากรในขอบเขตแผนกนี้')
              else
                for (final employee in scopedEmployees)
                  CheckboxListTile(
                    key: ValueKey('context-employee-$id-${employee.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: employeeIds.contains(employee.id),
                    title: Text(employee.displayName),
                    onChanged: _saving
                        ? null
                        : (checked) => setState(() {
                            final next = {...employeeIds};
                            if (checked == true) {
                              next.add(employee.id);
                            } else {
                              next.remove(employee.id);
                            }
                            _sectionEmployeeIds[id] = next;
                            _refreshSectionContexts();
                          }),
                  ),
              const Divider(),
              Text(
                'Template เวลาแบบตรงชื่อเวรต้นฉบับ (ไม่บังคับ)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final template in compatibleTemplates)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: templateIds.contains(template.id),
                  title: Text('${template.code} — ${template.name}'),
                  onChanged: _saving
                      ? null
                      : (checked) => setState(() {
                          final next = {...templateIds};
                          if (checked == true) {
                            next.add(template.id);
                          } else {
                            next.remove(template.id);
                          }
                          _sectionShiftTemplateIds[id] = next;
                          _refreshSectionContexts();
                        }),
                ),
              Text(
                'เลือกพนักงานแล้ว ${employeeIds.length} คน • '
                'Template เวลาเสริมแล้ว ${templateIds.length} รายการ (ไม่บังคับ)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!review.contextConfigured)
                const Text('ยังไม่ผูก Context กับ Section นี้'),
            ],
          ],
        ),
      ),
    );
  }

  int _assignmentCount(Schedule schedule) => schedule.months.fold<int>(
    0,
    (total, month) => total + month.days.fold<int>(
      0,
      (monthTotal, day) => monthTotal + day.assignments.length,
    ),
  );

  String _dateAnomalyKey(
    MonthlyRosterSection section,
    MonthlyRosterDateAnomaly anomaly,
  ) => [
    section.sourceSpreadsheetId ?? '',
    section.sourceSheetId?.toString() ?? '',
    section.sourceSheetTitle ?? '',
    section.title,
    section.headerRowIndex.toString(),
    anomaly.code,
    anomaly.columnIndex?.toString() ?? '-1',
    anomaly.rowIndex?.toString() ?? '-1',
    anomaly.displayedDay?.toString() ?? '',
    anomaly.message,
  ].join('|');

  String _sectionDateChoiceLabel(MonthlyRosterSection section) {
    final choices = section.dateAnomalies
        .map((anomaly) => _dateAnomalyChoices[_dateAnomalyKey(section, anomaly)])
        .toList(growable: false);
    if (choices.isNotEmpty && choices.every((choice) => choice == 'skip')) {
      return 'เลือกแล้ว: ข้าม Section นี้ทั้งส่วน จะไม่นำรายการเวรในส่วนนี้เข้า Schedule';
    }
    if (choices.any((choice) => choice == 'reimport')) {
      return 'เลือกแล้ว: กลับไปแก้ไฟล์ต้นฉบับและนำเข้าใหม่ — ยังบันทึก Section นี้ไม่ได้';
    }
    return 'ยังไม่ได้เลือกวิธีจัดการครบทุกข้อ — Section นี้ยังถูกบล็อก';
  }

  Widget _buildDateAnomalyCard(
    BuildContext context,
    MonthlyRosterSection section,
    MonthlyRosterDateAnomaly anomaly,
  ) {
    final key = _dateAnomalyKey(section, anomaly);
    final choice = _dateAnomalyChoices[key];
    final isVertical =
        section.orientation == RosterGridOrientation.datesDownRows;
    final axisIndex = isVertical ? anomaly.rowIndex : anomaly.columnIndex;
    final location = [
      if (section.sourceSheetTitle?.isNotEmpty ?? false)
        'ชีต ${section.sourceSheetTitle}',
      'แถวแกนวันที่ ${section.headerRowIndex + 1}',
      if (axisIndex != null)
        isVertical ? 'แถววันที่ ${axisIndex + 1}' : 'คอลัมน์วันที่ ${axisIndex + 1}',
      if (anomaly.displayedDay != null) 'เลขวันที่ ${anomaly.displayedDay}',
    ].join(' • ');
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(anomaly.code, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(location),
          Text(anomaly.message),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _chooseDateAnomalyAction(section, anomaly),
                icon: const Icon(Icons.tune),
                label: Text(choice == null ? 'เลือกวิธีจัดการ' : 'เปลี่ยนตัวเลือก'),
              ),
              if (axisIndex != null &&
                  section.sourceCells.isNotEmpty &&
                  section.startDate != null &&
                  section.endDate != null)
                TextButton.icon(
                  key: ValueKey(
                    'grid-roster-correct-date-${section.sourceSheetId ?? 'local'}-${section.headerRowIndex}-$axisIndex-${anomaly.code}',
                  ),
                  onPressed: () =>
                      _correctDateAxis(section, axisIndex, isVertical),
                  icon: const Icon(Icons.edit_calendar),
                  label: Text(
                    isVertical ? 'กำหนดวันที่แถวนี้' : 'กำหนดวันที่คอลัมน์นี้',
                  ),
                ),
              if (choice != null)
                Text(
                  choice == 'skip' ? 'เลือกข้าม Section' : 'เลือกแก้ต้นฉบับ',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _selectOrientation(
    MonthlyRosterSection section,
    RosterGridOrientation orientation,
  ) async {
    if (_saving || orientation == section.orientation) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ยืนยันเปลี่ยนแนววันที่'),
        content: const Text(
          'ระบบจะอ่าน Section นี้จากเซลล์ต้นฉบับอีกครั้ง ไม่บันทึก Schedule '
          'และจะล้างการเลือกพนักงาน/กะเดิมเพื่อให้ตรวจสอบใหม่ทั้งหมด',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('เปลี่ยนแนววันที่และตรวจตารางใหม่'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;

    try {
      if (section.sourceCells.isEmpty) {
        throw StateError('ไม่พบเซลล์ต้นฉบับสำหรับตรวจแนววันที่ใหม่');
      }
      final firstCell = section.sourceCells.first;
      final input = ShiftParserInput(
        spreadsheetId: section.sourceSpreadsheetId ?? '',
        spreadsheetTitle: section.sourceSheetTitle ?? section.title,
        sheetId: section.sourceSheetId ?? firstCell.sheetId,
        sheetTitle: section.sourceSheetTitle ?? firstCell.sheetTitle,
        timeZone: null,
        cells: List.unmodifiable(section.sourceCells),
        sourceRegionId: section.sourceRegionId,
        sourceRegionStartRow: section.sourceRegionStartRow,
        sourceRegionEndRow: section.sourceRegionEndRow,
        sourceRegionStartColumn: section.sourceRegionStartColumn,
        sourceRegionEndColumn: section.sourceRegionEndColumn,
      );
      final parsed = const MonthlyRosterSectionParser().parseWithOrientation(
        input,
        orientation,
      );
      if (parsed.sections.length != 1) {
        final details = parsed.warnings.isEmpty
            ? 'ไม่พบ Section ที่ตรงกับแนววันที่ที่เลือก'
            : parsed.warnings.join('\n');
        throw StateError(
          'ต้องพบ Section ที่ตีความได้เพียงหนึ่งส่วน แต่พบ ${parsed.sections.length} ส่วน: $details',
        );
      }

      final nextSections = <MonthlyRosterSection>[];
      var replaced = false;
      for (final review in _reviewContext.session.sections) {
        if (identical(review.assessment.section, section)) {
          nextSections.add(parsed.sections.single);
          replaced = true;
        } else {
          nextSections.add(review.assessment.section);
        }
      }
      if (!replaced) {
        throw StateError('ไม่พบ Section เดิมใน Review session');
      }

      final currentSession = _reviewContext.session;
      final report = MonthlyRosterParseReport(
        sections: List.unmodifiable(nextSections),
        warnings: List.unmodifiable([
          ...currentSession.warnings,
          ...parsed.warnings,
        ]),
        sourceSheetCount: currentSession.sourceSheetCount,
        sheetSummaries: currentSession.sheetSummaries,
        sourceFingerprint: currentSession.sourceFingerprint,
        sourceObservations: currentSession.sourceObservations,
        imageProvenance: currentSession.imageProvenance,
        embeddedMediaAssets: currentSession.embeddedMediaAssets,
        embeddedMediaEvidence: currentSession.embeddedMediaEvidence,
        regionCandidates: currentSession.regionCandidates,
      );
      final nextSession = widget.workflow.reviewSessionBuilder.build(
        report: report,
        employees: widget.employees,
        shiftTemplates: widget.shiftTemplates,
        sourceFingerprint: currentSession.sourceFingerprint,
        targetScheduleId: currentSession.targetScheduleId,
        targetScheduleRevision: currentSession.targetScheduleRevision,
        sectionContexts: _sectionContextMap(nextSections),
        contextIsolationEnabled: currentSession.contextIsolationEnabled,
      );
      final sectionId = GridRosterCanonicalConverter.sectionIdFor(
        currentSession.sourceFingerprint,
        section,
      );
      setState(() {
        _reviewContext = GridRosterImportReviewContext(
          session: nextSession,
          targetSchedule: _reviewContext.targetSchedule,
          targetExisted: _reviewContext.targetExisted,
          sourceRevisionId: _reviewContext.sourceRevisionId,
          revisionDiff: _reviewContext.revisionDiff,
        );
        _included.clear();
        _selectedEmployees.clear();
        _selectedTemplates.clear();
        _manualStartTimeText.clear();
        _manualEndTimeText.clear();
        _dateAnomalyChoices.clear();
        _clearOcrCellMappingsForSection(section);
        _ocrObservationIdsBySection.remove(sectionId);
        _ocrOrientationBySection.remove(sectionId);
        _confirmOcrLayoutBySection.remove(sectionId);
        _dateHeaderIndicesBySection.remove(sectionId);
        _employeeHeaderIndicesBySection.remove(sectionId);
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'เปลี่ยนแนววันที่ไม่ได้: $error';
      });
    }
  }

  Future<void> _correctDateAxis(
    MonthlyRosterSection section,
    int axisIndex,
    bool isVertical,
  ) async {
    final start = section.startDate;
    final end = section.endDate;
    if (start == null || end == null || section.sourceCells.isEmpty) return;
    var initialDate = DateTime(start.year, start.month, start.day);
    for (final column in section.dateColumns) {
      if (isVertical
          ? column.rowIndex == axisIndex
          : column.columnIndex == axisIndex) {
        initialDate = column.date;
        break;
      }
    }
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(start.year, start.month, start.day),
      lastDate: DateTime(end.year, end.month, end.day),
      helpText: isVertical
          ? 'เลือกวันที่จริงของแถว ${axisIndex + 1}'
          : 'เลือกวันที่จริงของคอลัมน์ ${axisIndex + 1}',
      confirmText: 'ใช้วันที่นี้และตรวจตารางใหม่',
    );
    if (!mounted || selected == null) return;

    try {
      final parser = const MonthlyRosterSectionParser();
      final corrected = isVertical
          ? parser.correctDateRows(
              section: section,
              correctedDatesByRow: {axisIndex: selected},
            )
          : parser.correctDateColumns(
              section: section,
              correctedDatesByColumn: {axisIndex: selected},
            );
      final sections = _reviewContext.session.sections
          .map((review) {
            final current = review.assessment.section;
            if (current.headerRowIndex == section.headerRowIndex &&
                current.sourceSheetId == section.sourceSheetId &&
                current.sourceSheetTitle == section.sourceSheetTitle &&
                current.title == section.title) {
              return corrected;
            }
            return current;
          })
          .toList(growable: false);
      final report = MonthlyRosterParseReport(
        sections: sections,
        warnings: _reviewContext.session.warnings,
        sourceSheetCount: _reviewContext.session.sourceSheetCount,
        sheetSummaries: _reviewContext.session.sheetSummaries,
        sourceFingerprint: _reviewContext.session.sourceFingerprint,
        sourceObservations: _reviewContext.session.sourceObservations,
        imageProvenance: _reviewContext.session.imageProvenance,
        embeddedMediaAssets: _reviewContext.session.embeddedMediaAssets,
        embeddedMediaEvidence: _reviewContext.session.embeddedMediaEvidence,
        regionCandidates: _reviewContext.session.regionCandidates,
      );
      final nextSession = widget.workflow.reviewSessionBuilder.build(
        report: report,
        employees: widget.employees,
        shiftTemplates: widget.shiftTemplates,
        sourceFingerprint: _reviewContext.session.sourceFingerprint,
        targetScheduleId: _reviewContext.session.targetScheduleId,
        targetScheduleRevision: _reviewContext.targetScheduleRevision,
        sectionContexts: _sectionContextMap(sections),
        contextIsolationEnabled: _reviewContext.session.contextIsolationEnabled,
      );
      setState(() {
        _reviewContext = GridRosterImportReviewContext(
          session: nextSession,
          targetSchedule: _reviewContext.targetSchedule,
          targetExisted: _reviewContext.targetExisted,
          sourceRevisionId: _reviewContext.sourceRevisionId,
        );
        // Date corrections rebuild assignments at the same source cells.
        // Their stable assignment IDs therefore survive the date change, so
        // explicitly invalidate OCR text selections and drawn cell bounds.
        _clearOcrDateMappingsForAxis(
          section,
          axisIndex: axisIndex,
          isVertical: isVertical,
        );
        _dateAnomalyChoices.clear();
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'แก้วันที่ไม่ได้: $error';
      });
    }
  }

  Future<void> _chooseDateAnomalyAction(
    MonthlyRosterSection section,
    MonthlyRosterDateAnomaly anomaly,
  ) async {
    final key = _dateAnomalyKey(section, anomaly);
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('เลือกวิธีจัดการจุดผิด'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(anomaly.message),
            const SizedBox(height: 12),
            const Text('เลือกได้หนึ่งวิธีสำหรับข้อผิดพลาดนี้:'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('reimport'),
            child: const Text('กลับไปแก้ไฟล์ต้นฉบับและนำเข้าใหม่'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(dialogContext).pop('skip'),
            child: const Text('ข้าม Section นี้ทั้งส่วน'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('ยังไม่เลือก'),
          ),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _dateAnomalyChoices[key] = selected);
  }

  bool _isObservationOwnedByAnotherSection(
    String observationId,
    String currentSectionId,
  ) {
    return _ocrObservationIdsBySection.entries.any(
      (entry) =>
          entry.key != currentSectionId && entry.value.contains(observationId),
    );
  }

  /// Invalidates only date-specific OCR evidence on the corrected source
  /// row/column. Employee and shift observations/bounds remain valid because
  /// the parser keeps those source cells at the same coordinates.
  void _clearOcrDateMappingsForAxis(
    MonthlyRosterSection section, {
    required int axisIndex,
    required bool isVertical,
  }) {
    final fingerprint = _reviewContext.session.sourceFingerprint;
    final sectionId = GridRosterCanonicalConverter.sectionIdFor(
      fingerprint,
      section,
    );
    GridRosterOcrEvidenceInvalidator.clearDateEvidenceForAxis(
      assignments: section.assignments,
      assignmentId: (assignment) =>
          GridRosterCanonicalConverter.assignmentId(fingerprint, assignment),
      axisIndex: axisIndex,
      isVertical: isVertical,
      dateObservationIdsByAssignment: _ocrDateObservationsByAssignment,
      cellBoundsByAssignment: _ocrCellBoundsByAssignment,
      sectionId: sectionId,
      selectedGeometryAssignmentId:
          _selectedOcrGeometryAssignmentBySection[sectionId],
      selectedGeometryRoleBySection: _selectedOcrGeometryRoleBySection,
    );
  }

  void _clearOcrCellMappingsForSection(MonthlyRosterSection section) {
    final fingerprint = _reviewContext.session.sourceFingerprint;
    final sectionId = GridRosterCanonicalConverter.sectionIdFor(
      fingerprint,
      section,
    );
    GridRosterOcrEvidenceInvalidator.clearSectionEvidence(
      assignments: section.assignments,
      assignmentId: (assignment) =>
          GridRosterCanonicalConverter.assignmentId(fingerprint, assignment),
      dateObservationIdsByAssignment: _ocrDateObservationsByAssignment,
      employeeObservationIdsByAssignment: _ocrEmployeeObservationsByAssignment,
      shiftObservationIdsByAssignment: _ocrShiftObservationsByAssignment,
      cellBoundsByAssignment: _ocrCellBoundsByAssignment,
      sectionId: sectionId,
      selectedGeometryAssignmentBySection:
          _selectedOcrGeometryAssignmentBySection,
      selectedGeometryRoleBySection: _selectedOcrGeometryRoleBySection,
    );
  }

  String? _selectedEmbeddedMediaSourceIdForSection(
    MonthlyRosterSection section,
  ) {
    final session = _reviewContext.session;
    final sectionId = GridRosterCanonicalConverter.sectionIdFor(
      session.sourceFingerprint,
      section,
    );
    final choices = [
      for (final asset in session.embeddedMediaAssets)
        for (final source in asset.sources)
          if (section.sourceSheetTitle != null &&
              source.worksheetName == section.sourceSheetTitle)
            asset.sourceIdentityFor(source),
    ];
    final requested = _selectedEmbeddedMediaSourceBySection[sectionId];
    if (requested != null && choices.contains(requested)) return requested;
    return choices.length == 1 ? choices.single : null;
  }

  List<RosterSourceObservation> _sourceObservationsForSection(
    MonthlyRosterSection section,
  ) {
    final session = _reviewContext.session;
    if (session.embeddedMediaAssets.isNotEmpty &&
        section.sourcePageIndex == null) {
      final sourceAssetId =
          _selectedEmbeddedMediaSourceIdForSection(section);
      if (sourceAssetId == null) return const [];
      return session.sourceObservations
          .where((item) => item.sourceAssetId == sourceAssetId)
          .toList(growable: false);
    }
    return session.sourceObservations
        .where(
          (item) =>
              item.pageIndex == section.sourcePageIndex &&
              item.sourceAssetId == null,
        )
        .toList(growable: false);
  }

  Widget _buildSectionOcrLayoutControls(MonthlyRosterSection section) {
    final session = _reviewContext.session;
    final pageIndex = section.sourcePageIndex;
    final pdfPage = pageIndex == null ? null : widget.pdfPageImages[pageIndex];
    final id = GridRosterCanonicalConverter.sectionIdFor(
      session.sourceFingerprint,
      section,
    );
    final mediaSourceChoices = [
      for (final asset in session.embeddedMediaAssets)
        for (final source in asset.sources)
          if (section.sourceSheetTitle != null &&
              source.worksheetName == section.sourceSheetTitle)
            (
              asset: asset,
              source: source,
              sourceId: asset.sourceIdentityFor(source),
            ),
    ];
    final hasEmbeddedWorkbookMedia =
        session.embeddedMediaAssets.isNotEmpty && pageIndex == null;
    final selectedMediaSourceId =
        _selectedEmbeddedMediaSourceIdForSection(section);
    final selectedMediaChoices = mediaSourceChoices
        .where((choice) => choice.sourceId == selectedMediaSourceId)
        .toList(growable: false);
    final selectedMediaSource =
        selectedMediaChoices.isEmpty ? null : selectedMediaChoices.single;
    final sourceImageBytes = hasEmbeddedWorkbookMedia
        ? selectedMediaSource?.asset.firstFramePngBytes ??
            selectedMediaSource?.asset.bytes
        : widget.sourceImageBytes ?? pdfPage?.pngBytes;
    final sourceImageWidth = hasEmbeddedWorkbookMedia
        ? selectedMediaSource?.asset.width
        : session.imageProvenance?.croppedWidth ?? pdfPage?.width;
    final sourceImageHeight = hasEmbeddedWorkbookMedia
        ? selectedMediaSource?.asset.height
        : session.imageProvenance?.croppedHeight ?? pdfPage?.height;
    final sectionObservations = _sourceObservationsForSection(section);
    final selected = _ocrObservationIdsBySection[id] ?? const <String>[];
    final evidence = sectionObservations
        .where((item) => selected.contains(item.id))
        .toList(growable: false);
    final candidate = evidence.length < 2
        ? null
        : RosterOcrLayoutCandidate.buildFromSourceObservations(evidence);
    final confirmed = _confirmOcrLayoutBySection[id] ?? false;
    final orientation = _ocrOrientationBySection[id] ??
        GridRosterOcrLayoutOrientation.datesAcrossColumns;
    final dateHeaderIndices =
        _dateHeaderIndicesBySection[id] ?? const <int>[];
    final employeeHeaderIndices =
        _employeeHeaderIndicesBySection[id] ?? const <int>[];

    final dateHeaderLabels = candidate == null
        ? const <String>[]
        : orientation == GridRosterOcrLayoutOrientation.datesAcrossColumns
            ? candidate.rows
                .map((row) => row.observations.map((item) => item.text).join(' '))
                .toList(growable: false)
            : candidate.columns
                .map((column) => column.observations.map((item) => item.text).join(' '))
                .toList(growable: false);
    final employeeHeaderLabels = candidate == null
        ? const <String>[]
        : orientation == GridRosterOcrLayoutOrientation.datesAcrossColumns
            ? candidate.columns
                .map((column) => column.observations.map((item) => item.text).join(' '))
                .toList(growable: false)
            : candidate.rows
                .map((row) => row.observations.map((item) => item.text).join(' '))
                .toList(growable: false);
    final geometryAssignmentIds = section.assignments
        .map((assignment) => GridRosterCanonicalConverter.assignmentId(
              session.sourceFingerprint,
              assignment,
            ))
        .toList(growable: false);
    final requestedGeometryAssignment =
        _selectedOcrGeometryAssignmentBySection[id];
    final geometryAssignmentId = geometryAssignmentIds.contains(
      requestedGeometryAssignment,
    )
        ? requestedGeometryAssignment!
        : geometryAssignmentIds.isEmpty
            ? null
            : geometryAssignmentIds.first;
    final geometryRole = _selectedOcrGeometryRoleBySection[id] ?? 'shift';
    final selectedGeometryBounds = geometryAssignmentId == null
        ? const <String, RosterSourceBounds>{}
        : _ocrCellBoundsByAssignment[geometryAssignmentId] ??
            const <String, RosterSourceBounds>{};

    Widget buildHeaderChoices({
      required String label,
      required String keyPrefix,
      required List<String> options,
      required List<int> chosen,
      required ValueChanged<List<int>> onChanged,
    }) {
      return ExpansionTile(
        key: ValueKey('$keyPrefix-group-$id'),
        tilePadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text('เลือกแล้ว ${chosen.length} ระดับ • เลือกได้มากกว่าหนึ่งระดับ'),
        children: [
          for (var index = 0; index < options.length; index++)
            CheckboxListTile(
              key: ValueKey('$keyPrefix-$id-$index'),
              dense: true,
              value: chosen.contains(index),
              title: Text(
                '${index + 1}. ${options[index].trim().isEmpty ? '(ไม่มีข้อความ OCR)' : options[index].trim()}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('แกนตำแหน่ง ${index + 1} • เป็นหลักฐานจัดแนว ไม่ใช่ขอบเขตเซลล์จริง'),
              onChanged: _saving
                  ? null
                  : (value) {
                      final next = [...chosen];
                      if (value == true && !next.contains(index)) {
                        next.add(index);
                      } else if (value != true) {
                        next.remove(index);
                      }
                      next.sort();
                      onChanged(next);
                    },
            ),
        ],
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'OCR Layout / Region ของ Section นี้',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('Section ID: $id', style: Theme.of(context).textTheme.bodySmall),
            if (hasEmbeddedWorkbookMedia && mediaSourceChoices.length > 1)
              DropdownButtonFormField<String>(
                initialValue: selectedMediaSourceId,
                decoration: const InputDecoration(
                  labelText: 'เลือกภาพ/Anchor ต้นฉบับของ Worksheet นี้',
                  helperText: 'แต่ละภาพมีพิกัด OCR แยกกัน ห้ามนำ Observation ข้ามภาพมารวมกัน',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final choice in mediaSourceChoices)
                    DropdownMenuItem(
                      value: choice.sourceId,
                      child: Text(
                        '${choice.asset.mediaPartName} • ${choice.source.relationshipId} • ${choice.source.anchorType}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          if (value == null) {
                            _selectedEmbeddedMediaSourceBySection.remove(id);
                          } else {
                            _selectedEmbeddedMediaSourceBySection[id] = value;
                          }
                          _ocrObservationIdsBySection.remove(id);
                          _confirmOcrLayoutBySection[id] = false;
                          _dateHeaderIndicesBySection.remove(id);
                          _employeeHeaderIndicesBySection.remove(id);
                          _clearOcrCellMappingsForSection(section);
                        }),
              ),
            if (hasEmbeddedWorkbookMedia && mediaSourceChoices.isEmpty)
              const Text(
                'ไม่พบ Anchor ของภาพที่ผูกกับ Worksheet นี้อย่างชัดเจน จึงไม่เปิดใช้ OCR จากภาพอื่นแทน',
              ),
            if (selectedMediaSource != null) ...[
              Text(
                'ภาพต้นฉบับ: ${selectedMediaSource.asset.mediaPartName} • '
                '${selectedMediaSource.source.relationshipId} • '
                '${selectedMediaSource.source.anchorType}',
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: Image.memory(
                  selectedMediaSource.asset.firstFramePngBytes ??
                      selectedMediaSource.asset.bytes,
                  fit: BoxFit.contain,
                  semanticLabel: 'Selected embedded workbook image for roster review',
                ),
              ),
            ],
            if (pdfPage != null) ...[
              Text('PDF หน้า ${pdfPage.pageIndex + 1} • ${pdfPage.width}×${pdfPage.height} • ${pdfPage.pageFingerprint}'),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: Image.memory(
                  pdfPage.pngBytes,
                  fit: BoxFit.contain,
                  semanticLabel: 'PDF page ${pdfPage.pageIndex + 1} source image for roster review',
                ),
              ),
            ],
            Text('เลือก Observation: ${selected.length}'),
            const Text(
              'เลือกเฉพาะหลักฐานในตารางนี้ ระบบไม่ย้าย Observation ข้าม Section ให้อัตโนมัติ',
            ),
            ExpansionTile(
              title: const Text('เลือก Observation ที่อยู่ในขอบเขตนี้'),
              children: [
                for (final item in sectionObservations)
                  CheckboxListTile(
                    dense: true,
                    value: selected.contains(item.id),
                    title: Text(
                      item.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      _isObservationOwnedByAnotherSection(item.id, id)
                          ? '${item.id} • ${item.coordinateSpace} • ถูกใช้ใน Section อื่นแล้ว'
                          : '${item.id} • ${item.coordinateSpace}',
                    ),
                    onChanged: _saving ||
                            _isObservationOwnedByAnotherSection(item.id, id)
                        ? null
                        : (value) => setState(() {
                              final next = [...selected];
                              if (value == true && !next.contains(item.id)) {
                                next.add(item.id);
                              }
                              if (value != true) next.remove(item.id);
                              _ocrObservationIdsBySection[id] = next;
                              _confirmOcrLayoutBySection[id] = false;
                              _clearOcrCellMappingsForSection(section);
                              _dateHeaderIndicesBySection.remove(id);
                              _employeeHeaderIndicesBySection.remove(id);
                            }),
                  ),
              ],
            ),
            if (candidate?.hasTwoDimensionalEvidence ?? false) ...[
              CheckboxListTile(
                value: confirmed,
                title: const Text('ยืนยัน Layout ของ Section นี้'),
                onChanged: _saving
                    ? null
                    : (value) => setState(
                          () => _confirmOcrLayoutBySection[id] = value ?? false,
                        ),
              ),
              if (confirmed) ...[
                DropdownButtonFormField<GridRosterOcrLayoutOrientation>(
                  key: ValueKey('ocr-layout-orientation-$id'),
                  initialValue: orientation,
                  decoration: const InputDecoration(
                    labelText: 'แนววันที่',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: GridRosterOcrLayoutOrientation.datesAcrossColumns,
                      child: Text('วันที่ตามคอลัมน์'),
                    ),
                    DropdownMenuItem(
                      value: GridRosterOcrLayoutOrientation.datesDownRows,
                      child: Text('วันที่ตามแถว'),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() {
                            _ocrOrientationBySection[id] = value;
                            _clearOcrCellMappingsForSection(section);
                            _dateHeaderIndicesBySection.remove(id);
                            _employeeHeaderIndicesBySection.remove(id);
                          });
                        },
                ),
                const SizedBox(height: 8),
                buildHeaderChoices(
                  label: 'เลือกหัววันที่หลายระดับ',
                  keyPrefix: 'ocr-date-header',
                  options: dateHeaderLabels,
                  chosen: dateHeaderIndices,
                  onChanged: (next) => setState(() {
                    _dateHeaderIndicesBySection[id] = next;
                    _clearOcrCellMappingsForSection(section);
                  }),
                ),
                buildHeaderChoices(
                  label: 'เลือกหัวบุคลากรหลายระดับ',
                  keyPrefix: 'ocr-employee-header',
                  options: employeeHeaderLabels,
                  chosen: employeeHeaderIndices,
                  onChanged: (next) => setState(() {
                    _employeeHeaderIndicesBySection[id] = next;
                    _clearOcrCellMappingsForSection(section);
                  }),
                ),
                Text(
                  'หัววันที่เลือก: ${dateHeaderIndices.length} • '
                  'หัวบุคลากรเลือก: ${employeeHeaderIndices.length}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ] else
              const Text('ยังไม่มีหลักฐาน 2 มิติพอสำหรับยืนยัน Layout'),
            if (sourceImageBytes != null &&
                sourceImageWidth != null &&
                sourceImageHeight != null &&
                session.sourceObservations.isNotEmpty &&
                geometryAssignmentId != null) ...[
              const Divider(),
              const Text(
                'ยืนยันกรอบเซลล์เชิงความหมายจากภาพจริง',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const Text(
                'เลือก Assignment และบทบาท แล้วลากกรอบให้ครอบเซลล์จริงของวันที่ บุคลากร หรือข้อมูลเวร '
                'แต่ละบทบาทต้องมีกรอบของตนเอง และกรอบต้องครอบ Observation ที่เลือกไว้',
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'ocr-cell-geometry-assignment-$id-$geometryAssignmentId',
                ),
                initialValue: geometryAssignmentId,
                decoration: const InputDecoration(
                  labelText: 'รายการเวรที่กำลังกำหนดกรอบเซลล์',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (var index = 0; index < section.assignments.length; index++)
                    DropdownMenuItem(
                      value: geometryAssignmentIds[index],
                      child: Text(
                        '${section.assignments[index].workerName} • '
                        '${_date(section.assignments[index].date)} • '
                        '${section.assignments[index].sourceCell}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          if (value == null) return;
                          _selectedOcrGeometryAssignmentBySection[id] = value;
                        }),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('ocr-cell-geometry-role-$id-$geometryRole'),
                initialValue: geometryRole,
                decoration: const InputDecoration(
                  labelText: 'บทบาทของเซลล์ที่กำลังกำหนดกรอบ',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'date', child: Text('เซลล์วันที่')),
                  DropdownMenuItem(value: 'employee', child: Text('เซลล์บุคลากร')),
                  DropdownMenuItem(value: 'shift', child: Text('เซลล์ข้อมูลเวร')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                          if (value != null) {
                            _selectedOcrGeometryRoleBySection[id] = value;
                          }
                        }),
              ),
              Text(
                'ยืนยันแล้ว: วันที่ ${selectedGeometryBounds.containsKey('date') ? '✓' : 'ยังไม่ครบ'} • '
                'บุคลากร ${selectedGeometryBounds.containsKey('employee') ? '✓' : 'ยังไม่ครบ'} • '
                'เวร ${selectedGeometryBounds.containsKey('shift') ? '✓' : 'ยังไม่ครบ'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              RosterImageCellBoundsEditor(
                imageBytes: sourceImageBytes,
                imageWidth: sourceImageWidth,
                imageHeight: sourceImageHeight,
                value: _ocrCellBoundsByAssignment[geometryAssignmentId]?[geometryRole],
                onChanged: (bounds) => setState(() {
                  final assignmentBounds = _ocrCellBoundsByAssignment.putIfAbsent(
                    geometryAssignmentId,
                    () => <String, RosterSourceBounds>{},
                  );
                  if (bounds == null) {
                    assignmentBounds.remove(geometryRole);
                    if (assignmentBounds.isEmpty) {
                      _ocrCellBoundsByAssignment.remove(geometryAssignmentId);
                    }
                  } else {
                    assignmentBounds[geometryRole] = bounds;
                  }
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAssignmentCard(
    BuildContext context,
    GridRosterAssignmentReview review,
    String sectionId,
  ) {
    final source = review.source;
    final sourceId = GridRosterCanonicalConverter.assignmentId(
      _reviewContext.session.sourceFingerprint,
      source,
    );
    final included = _included[sourceId] ?? false;
    final blocked = review.sectionBlocked;
    final contextIsolationActive =
        _reviewContext.session.contextIsolationEnabled;
    final sectionContext = review.context;
    final contextBlocked = contextIsolationActive && sectionContext == null;
    final availableEmployees = contextIsolationActive
        ? widget.employees.where((employee) =>
            sectionContext?.employeeIds.contains(employee.id) ?? false)
        : widget.employees;
    final normalizedSourceLabel = _normalizeShiftLabel(source.rowLabel);
    final availableTemplates = (contextIsolationActive
            ? widget.shiftTemplates.where((template) =>
                sectionContext?.shiftTemplateIds.contains(template.id) ?? false)
            : widget.shiftTemplates)
        .where((template) => [
              template.code,
              template.name,
              template.shortName,
            ].any((alias) =>
                alias.trim().isNotEmpty &&
                _normalizeShiftLabel(alias) == normalizedSourceLabel));
    final rule = review.shiftRule;
    final candidateNames = review.identity.candidates
        .map((candidate) => candidate.employee.displayName)
        .join(', ');
    final assignmentHasOcrObservations =
        _reviewContext.session.sourceObservations.any(
      (item) => item.pageIndex == source.sourceLocation?.pageIndex,
    );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${source.rowLabel} • ${_date(source.date)} • ${source.sourceCell}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text('ชื่อจากต้นฉบับ: ${source.workerName}'),
          if (candidateNames.isNotEmpty)
            Text(
              'คำแนะนำพนักงาน: $candidateNames',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          Text(
            rule.isResolved
                ? 'เวลาอ้างอิงจากกฎที่ตั้งค่าไว้: ${rule.code} '
                    '(${_time(rule.startTime)}–${_time(rule.endTime)}) '
                    '— ชื่อเวรใน Schedule จะใช้ชื่อจากต้นฉบับ: ${source.rowLabel}'
                : 'ยังไม่มีเวลาที่ยืนยันได้สำหรับชื่อเวรต้นฉบับนี้: ${source.rowLabel}',
          ),
          if (included && !blocked &&
              (_reviewContext.session.imageProvenance != null ||
                  assignmentHasOcrObservations))
            _buildOcrCellMappingControls(sourceId, sectionId),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('นำรายการนี้เข้า Schedule'),
            subtitle: blocked
                ? const Text('Section นี้ถูกบล็อกจากปัญหาวันที่')
                : contextBlocked
                    ? const Text('ต้องกำหนด Context ของ Section นี้ก่อน')
                    : const Text('ไม่เลือก = บันทึกเป็นรายการยกเว้น'),
            value: included && !blocked && !contextBlocked,
            onChanged: blocked || contextBlocked
                ? null
                : (value) => setState(
                    () => _included[sourceId] = value ?? false,
                  ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          if (included && !blocked && !contextBlocked) ...[
            DropdownButtonFormField<String>(
              initialValue: _selectedEmployees[sourceId],
              decoration: const InputDecoration(
                labelText: 'ยืนยันพนักงาน',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final employee in availableEmployees.where((e) => e.active))
                  DropdownMenuItem(
                    value: employee.id,
                    child: Text(employee.displayName),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _selectedEmployees[sourceId] = value),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('shift-start-$sourceId'),
                    initialValue: _manualStartTimeText[sourceId] ?? '',
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'เวลาเริ่ม (HH:mm)',
                      hintText: 'เช่น 08:00',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => _manualStartTimeText[sourceId] = value,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('shift-end-$sourceId'),
                    initialValue: _manualEndTimeText[sourceId] ?? '',
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'เวลาสิ้นสุด (HH:mm)',
                      hintText: 'เช่น 16:00',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) => _manualEndTimeText[sourceId] = value,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedTemplates[sourceId],
              decoration: InputDecoration(
                labelText: 'Template เวลา (ไม่บังคับ)',
                helperText: 'ใช้เป็นทางเลือกช่วยกำหนดเวลาเท่านั้น ชื่อเวรใน Schedule จะคงตามต้นฉบับ หากไม่ใช้ Template ให้กรอกเวลาเริ่มและสิ้นสุดด้านบน',
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final template
                    in availableTemplates.where((item) => item.active))
                  DropdownMenuItem(
                    value: template.id,
                    child: Text('${template.code} — ${template.name}'),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _selectedTemplates[sourceId] = value),
            ),
          ],
        ],
      ),
    );
  }

  void _updateOcrRoleObservations({
    required String sourceId,
    required String role,
    required List<String> observationIds,
    required Map<String, List<String>> selections,
  }) {
    setState(() {
      selections[sourceId] = observationIds;
      final bounds = _ocrCellBoundsByAssignment[sourceId];
      bounds?.remove(role);
      if (bounds != null && bounds.isEmpty) {
        _ocrCellBoundsByAssignment.remove(sourceId);
      }
    });
  }

  Widget _buildOcrCellMappingControls(String sourceId, String sectionId) {
    final allowed = _ocrObservationIdsBySection[sectionId] ?? const <String>[];
    final observations = _reviewContext.session.sourceObservations
        .where((item) => allowed.contains(item.id)).toList(growable: false);
    Widget selector({
      required String label,
      required List<String> selectedIds,
      required ValueChanged<List<String>> onChanged,
    }) {
      return ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('$label (${selectedIds.length} ชิ้น)'),
        subtitle: const Text('เลือกได้หลายชิ้นจากหลักฐานต้นฉบับ'),
        children: [
          for (final observation in observations)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: selectedIds.contains(observation.id),
              title: Text(observation.text, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${observation.id} • ${observation.bounds.left.toStringAsFixed(3)},'
                '${observation.bounds.top.toStringAsFixed(3)}–'
                '${observation.bounds.right.toStringAsFixed(3)},'
                '${observation.bounds.bottom.toStringAsFixed(3)}'
                '${observation.confidence == null ? '' : ' • confidence ${observation.confidence!.toStringAsFixed(1)}'}',
              ),
              onChanged: _saving ? null : (checked) {
                final next = [...selectedIds];
                if (checked == true && !next.contains(observation.id)) {
                  next.add(observation.id);
                } else if (checked != true) {
                  next.remove(observation.id);
                }
                onChanged(next);
              },
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ยืนยันหลักฐาน OCR ของรายการนี้',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const Text('เลือก observation ด้วยตนเองได้หลายชิ้นต่อบทบาท ระบบไม่จับคู่จากความใกล้หรือเดาตำแหน่ง'),
          selector(
            label: 'หลักฐานวันที่',
            selectedIds: _ocrDateObservationsByAssignment[sourceId] ?? const [],
            onChanged: (value) => _updateOcrRoleObservations(
              sourceId: sourceId,
              role: 'date',
              observationIds: value,
              selections: _ocrDateObservationsByAssignment,
            ),
          ),
          selector(
            label: 'หลักฐานชื่อบุคลากร',
            selectedIds: _ocrEmployeeObservationsByAssignment[sourceId] ?? const [],
            onChanged: (value) => _updateOcrRoleObservations(
              sourceId: sourceId,
              role: 'employee',
              observationIds: value,
              selections: _ocrEmployeeObservationsByAssignment,
            ),
          ),
          selector(
            label: 'หลักฐานรหัส/ประเภทเวร',
            selectedIds: _ocrShiftObservationsByAssignment[sourceId] ?? const [],
            onChanged: (value) => _updateOcrRoleObservations(
              sourceId: sourceId,
              role: 'shift',
              observationIds: value,
              selections: _ocrShiftObservationsByAssignment,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _commit() async {
    final reviewerId = _reviewerController.text.trim();
    if (reviewerId.isEmpty) {
      setState(() => _error = 'กรุณาระบุผู้ตรวจสอบก่อนบันทึก');
      return;
    }

    for (final section in _reviewContext.session.sections) {
      final sourceSection = section.assessment.section;
      if (sourceSection.assignments.isNotEmpty &&
          (_sectionContextEnabled[GridRosterSectionContext.idFor(sourceSection)] ?? false)) {
        final sectionContext = section.context;
        if (sectionContext == null ||
            !sectionContext.hasValidTimeZone ||
            sectionContext.employeeIds.isEmpty) {
          setState(() => _error =
              'กรุณากำหนดบุคลากรและเขตเวลาให้ครบใน Context ของ Section "${sourceSection.title}"');
          return;
        }
      }
    }

    for (final section in _reviewContext.session.sections) {
      final sourceSection = section.assessment.section;
      if (sourceSection.dateAnomalies.isEmpty) continue;
      final choices = sourceSection.dateAnomalies
          .map((anomaly) => _dateAnomalyChoices[_dateAnomalyKey(sourceSection, anomaly)])
          .toList(growable: false);
      if (choices.any((choice) => choice == 'reimport')) {
        setState(() => _error =
            'กรุณาแก้ไขไฟล์ต้นฉบับแล้วนำเข้าใหม่ก่อนบันทึก Section "${sourceSection.title}"');
        return;
      }
      if (choices.isEmpty || choices.any((choice) => choice != 'skip')) {
        setState(() => _error =
            'กรุณาเลือกวิธีจัดการจุดผิดวันที่ให้ครบทุกข้อใน Section "${sourceSection.title}"');
        return;
      }
    }

    final decisions = <String, GridRosterAssignmentDecision>{};
    final ocrCellMappings = <String, GridRosterOcrCellMapping>{};
    final reviewedAt = DateTime.now().toUtc();
    final sectionOcrLayoutReviews = <String, GridRosterOcrLayoutReview>{};
    for (final sectionReview in _reviewContext.session.sections) {
      final section = sectionReview.assessment.section;
      final sectionId = GridRosterCanonicalConverter.sectionIdFor(_reviewContext.session.sourceFingerprint, section);
      final hasIncluded = sectionReview.assignments.any((item) {
        final key = GridRosterCanonicalConverter.assignmentId(_reviewContext.session.sourceFingerprint, item.source);
        return (_included[key] ?? false) &&
            !item.sectionBlocked &&
            (!_reviewContext.session.contextIsolationEnabled ||
                sectionReview.contextConfigured);
      });
      if (!hasIncluded) continue;
      final availableObservations = _sourceObservationsForSection(section);
      final hasPageImageSource =
          _reviewContext.session.imageProvenance != null ||
          section.sourcePageIndex != null;
      if (availableObservations.isEmpty && !hasPageImageSource) continue;
      final ids = _ocrObservationIdsBySection[sectionId] ?? const <String>[];
      final evidence = availableObservations
          .where((item) => ids.contains(item.id))
          .toList(growable: false);
      final candidate = evidence.length < 2 ? null : RosterOcrLayoutCandidate.buildFromSourceObservations(evidence);
      final orientation = _ocrOrientationBySection[sectionId] ?? GridRosterOcrLayoutOrientation.datesAcrossColumns;
      if (!(_confirmOcrLayoutBySection[sectionId] ?? false) || candidate == null || !candidate.hasTwoDimensionalEvidence) {
        setState(() => _error = 'กรุณากำหนด Observation และยืนยัน Layout ของ Section: ${section.title}');
        return;
      }
      final spaces = evidence.map((item) => item.coordinateSpace).toSet();
      if (spaces.length != 1) {
        setState(() => _error = 'Coordinate space ของ Section ไม่ตรงกัน: ${section.title}');
        return;
      }
      final dateAxis = orientation == GridRosterOcrLayoutOrientation.datesAcrossColumns
          ? candidate.rows.length
          : candidate.columns.length;
      final employeeAxis = orientation == GridRosterOcrLayoutOrientation.datesAcrossColumns
          ? candidate.columns.length
          : candidate.rows.length;
      final dateHeaderIndices =
          _dateHeaderIndicesBySection[sectionId] ?? const <int>[];
      final employeeHeaderIndices =
          _employeeHeaderIndicesBySection[sectionId] ?? const <int>[];
      if (dateAxis == 0 || employeeAxis == 0) {
        setState(() => _error = 'ไม่พบแกนหัววันที่/บุคลากรใน Section: ${section.title}');
        return;
      }
      if (dateHeaderIndices.isEmpty || employeeHeaderIndices.isEmpty) {
        setState(() => _error =
            'กรุณาเลือกหัววันที่และหัวบุคลากรอย่างน้อยหนึ่งระดับใน Section: ${section.title}');
        return;
      }
      if (dateHeaderIndices.any((index) => index >= dateAxis) ||
          employeeHeaderIndices.any((index) => index >= employeeAxis)) {
        setState(() => _error =
            'ตำแหน่งหัวตารางไม่ตรงกับ Layout ปัจจุบันของ Section: ${section.title}');
        return;
      }
      sectionOcrLayoutReviews[sectionId] = GridRosterOcrLayoutReview(
        sourceFingerprint: _reviewContext.session.sourceFingerprint,
        coordinateSpace: spaces.single,
        sourceAssetId: evidence.first.sourceAssetId,
        orientation: orientation,
        dateHeaderIndex: dateHeaderIndices.first,
        employeeHeaderIndex: employeeHeaderIndices.first,
        dateHeaderIndices: dateHeaderIndices,
        employeeHeaderIndices: employeeHeaderIndices,
        reviewerId: reviewerId,
        reviewedAtUtc: reviewedAt,
        sourceObservationIds: ids,
      );
    }
    var includedCount = 0;
    for (final review in _reviewContext.session.assignments) {
      final sourceId = GridRosterCanonicalConverter.assignmentId(
        _reviewContext.session.sourceFingerprint,
        review.source,
      );
      final include = (_included[sourceId] ?? false) &&
          !review.sectionBlocked &&
          (!_reviewContext.session.contextIsolationEnabled ||
              review.context != null);
      final employeeId = _selectedEmployees[sourceId];
      final templateId = _selectedTemplates[sourceId];
      if (include && (employeeId == null || employeeId.isEmpty)) {
        setState(() => _error =
            'กรุณาเลือกพนักงานสำหรับรายการ ${review.source.sourceCell}');
        return;
      }
      final startText = _manualStartTimeText[sourceId]?.trim() ?? '';
      final endText = _manualEndTimeText[sourceId]?.trim() ?? '';
      final hasManualTime = startText.isNotEmpty || endText.isNotEmpty;
      final manualStart = _parseTimeText(startText);
      final manualEnd = _parseTimeText(endText);
      if (include && hasManualTime && templateId != null) {
        setState(() => _error =
            'กรุณาเลือกใช้ Template เวลา หรือกรอกเวลาเองอย่างใดอย่างหนึ่ง สำหรับ ${review.source.sourceCell}');
        return;
      }
      if (include && hasManualTime &&
          (manualStart == null || manualEnd == null)) {
        setState(() => _error =
            'กรุณาระบุเวลาเริ่มและเวลาสิ้นสุดเป็น HH:mm ให้ถูกต้องทั้งคู่ สำหรับ ${review.source.sourceCell}');
        return;
      }
      if (include && !review.shiftRule.isResolved &&
          (templateId == null || templateId.isEmpty) &&
          !hasManualTime) {
        setState(() => _error =
            'ชื่อเวร "${review.source.rowLabel}" ยังไม่มีเวลาที่ยืนยันได้ กรุณาระบุเวลาเริ่มและสิ้นสุด หรือเลือก Template ที่มีชื่อเวรตรงกัน');
        return;
      }
      if (include) {
        includedCount++;
        final assignmentSectionReview =
            _reviewContext.session.sections.firstWhere(
          (sectionReview) => sectionReview.assignments.any(
            (item) => GridRosterCanonicalConverter.assignmentId(
              _reviewContext.session.sourceFingerprint,
              item.source,
            ) == sourceId,
          ),
        );
        final assignmentHasOcrObservations =
            _sourceObservationsForSection(
              assignmentSectionReview.assessment.section,
            ).isNotEmpty;
        if (_reviewContext.session.imageProvenance != null ||
            assignmentHasOcrObservations) {
          final dateIds = _ocrDateObservationsByAssignment[sourceId] ?? const <String>[];
          final employeeIds = _ocrEmployeeObservationsByAssignment[sourceId] ?? const <String>[];
          final shiftIds = _ocrShiftObservationsByAssignment[sourceId] ?? const <String>[];
          if (dateIds.isEmpty || employeeIds.isEmpty || shiftIds.isEmpty) {
            setState(() => _error =
                'กรุณายืนยันหลักฐาน OCR วันที่ บุคลากร และเวรอย่างน้อยบทบาทละหนึ่งชิ้นสำหรับ ${review.source.sourceCell}');
            return;
          }
          final observations = {
            for (final item in _reviewContext.session.sourceObservations)
              item.id: item,
          };
          final selected = [...dateIds, ...employeeIds, ...shiftIds];
          if (selected.any((id) => !observations.containsKey(id))) {
            setState(() => _error =
                'หลักฐาน OCR ของรายการ ${review.source.sourceCell} ไม่อยู่ในต้นฉบับชุดปัจจุบัน');
            return;
          }
          final selectedAssetIds = selected
              .map((id) => observations[id]!.sourceAssetId)
              .toSet();
          if (selectedAssetIds.length != 1) {
            setState(() => _error =
                'หลักฐาน OCR ของรายการ ${review.source.sourceCell} ต้องมาจากภาพ/Anchor ต้นฉบับเดียวกัน');
            return;
          }
          final selectedPageIndexes = selected
              .map((id) => observations[id]!.pageIndex)
              .toSet();
          if (selectedPageIndexes.length > 1 ||
              (selectedPageIndexes.isNotEmpty &&
                  selectedPageIndexes.single != review.source.sourceLocation?.pageIndex)) {
            setState(() => _error =
                'หลักฐาน OCR ของรายการ ${review.source.sourceCell} ต้องมาจากหน้า PDF เดียวกับรายการเวร');
            return;
          }
          if (selected.toSet().length != selected.length) {
            setState(() => _error =
                'กรุณาใช้หลักฐาน OCR คนละชิ้นสำหรับวันที่ บุคลากร และเวรของรายการ ${review.source.sourceCell}');
            return;
          }
          final cellBounds = _ocrCellBoundsByAssignment[sourceId] ?? const <String, RosterSourceBounds>{};
          final requiresSemanticCellBounds =
              _reviewContext.session.imageProvenance != null ||
              review.source.sourceLocation?.pageIndex != null ||
              selectedAssetIds.single != null;
          if (requiresSemanticCellBounds &&
              (cellBounds['date'] == null ||
                  cellBounds['employee'] == null ||
                  cellBounds['shift'] == null)) {
            setState(() => _error =
                'กรุณาวาดและยืนยันกรอบเซลล์วันที่ บุคลากร และข้อมูลเวรจากภาพหรือหน้า PDF ต้นฉบับสำหรับ ${review.source.sourceCell}');
            return;
          }
          if (requiresSemanticCellBounds) {
            final roleObservations = <String, List<String>>{
              'date': dateIds,
              'employee': employeeIds,
              'shift': shiftIds,
            };
            for (final entry in roleObservations.entries) {
              final cellBoundsForRole = cellBounds[entry.key]!;
              final allObservationsInsideCell = entry.value.every((id) =>
                  RosterOcrCellBoundsValidator.contains(
                    cellBounds: cellBoundsForRole,
                    observationBounds: observations[id]!.bounds,
                  ));
              if (!allObservationsInsideCell) {
                setState(() => _error =
                    'กรอบเซลล์${entry.key == 'date' ? 'วันที่' : entry.key == 'employee' ? 'บุคลากร' : 'ข้อมูลเวร'} '
                    'ต้องครอบคลุมหลักฐาน OCR ที่เลือกทั้งหมดสำหรับ ${review.source.sourceCell}');
                return;
              }
            }
          }
          final coordinateSpaces = selected
              .map((id) => observations[id]!.coordinateSpace)
              .toSet();
          if (coordinateSpaces.length != 1) {
            setState(() => _error =
                'หลักฐาน OCR ของรายการ ${review.source.sourceCell} ใช้ coordinate space ต่างกัน');
            return;
          }
          ocrCellMappings[sourceId] = GridRosterOcrCellMapping(
            sourceAssignmentId: sourceId,
            sourceFingerprint: _reviewContext.session.sourceFingerprint,
            coordinateSpace: coordinateSpaces.single,
            sourceAssetId: selectedAssetIds.single,
            dateObservationIds: dateIds,
            employeeObservationIds: employeeIds,
            shiftObservationIds: shiftIds,
            reviewerId: reviewerId,
            reviewedAtUtc: reviewedAt,
            dateCellBounds: cellBounds['date'],
            employeeCellBounds: cellBounds['employee'],
            shiftCellBounds: cellBounds['shift'],
          );
        }
      }
      decisions[sourceId] = GridRosterAssignmentDecision(
        include: include,
        employeeId: include ? employeeId : null,
        shiftTemplateId: templateId,
        startTime: include && hasManualTime ? manualStart : null,
        endTime: include && hasManualTime ? manualEnd : null,
        reviewerId: reviewerId,
        reviewedAtUtc: reviewedAt,
      );
    }

    if (includedCount == 0) {
      setState(() => _error = 'ต้องเลือกรายการอย่างน้อย 1 รายการก่อนบันทึก');
      return;
    }

    final scopeSnapshot = widget.employeeScopeSnapshot;
    if (scopeSnapshot != null) {
      final validator = widget.validateEmployeeScopeSelection;
      final selectedEmployeeIds = decisions.values
          .where((decision) => decision.include)
          .map((decision) => decision.employeeId)
          .whereType<String>()
          .toSet();
      final scopeIsCurrent = validator != null &&
          await validator(scopeSnapshot, selectedEmployeeIds);
      if (!mounted) return;
      if (!scopeIsCurrent) {
        setState(() {
          _error =
              'ทำเนียบพนักงานหรือสิทธิ์เข้าถึงเปลี่ยนหลังเปิด Preview '
              'กรุณาโหลดต้นฉบับและตรวจสอบรายการใหม่ก่อนบันทึก';
        });
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final conversion = widget.workflow.convert(
      context: _reviewContext,
      employees: widget.employees,
      shiftTemplates: widget.shiftTemplates,
      decisions: decisions,
      importRunId: 'grid-${reviewedAt.microsecondsSinceEpoch}',
      parserVersion: 'grid-roster/1',
      createdAtUtc: reviewedAt,
      sectionOcrLayoutReviews: sectionOcrLayoutReviews,
      ocrCellMappings: ocrCellMappings,
    );
    if (conversion case Failure<GridRosterCanonicalConversionResult>()) {
      setState(() {
        _saving = false;
        _error = conversion.message;
      });
      return;
    }

    final converted =
        (conversion as Success<GridRosterCanonicalConversionResult>).value;
    final saved = await widget.workflow.commit(
      context: _reviewContext,
      conversion: converted,
    );
    if (!mounted) return;
    if (saved case Failure<Schedule>()) {
      setState(() {
        _saving = false;
        _error = saved.message;
      });
      return;
    }

    Navigator.of(context).pop(true);
  }

  String _normalizeShiftLabel(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  Duration? _parseTimeText(String value) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$')
        .firstMatch(value.trim());
    if (match == null) return null;
    return Duration(
      hours: int.parse(match.group(1)!),
      minutes: int.parse(match.group(2)!),
    );
  }

  String _time(Duration? value) {
    if (value == null) return '--:--';
    return '${value.inHours.remainder(24).toString().padLeft(2, '0')}:'
        '${value.inMinutes.remainder(60).toString().padLeft(2, '0')}';
  }
}

enum _RosterTemplateConflictChoice { useRemote, keepLocal }
import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/employee.dart';
import '../../../domain/entities/schedule.dart';
import '../../../domain/entities/shift_template.dart';
import '../../../domain/repositories/schedule_repository.dart';
import '../../../domain/repositories/conditional_schedule_writer.dart';
import '../../../domain/repositories/schedule_revision_source.dart';
import '../../excel_import/domain/workbook_info.dart';
import '../../google_sheets/domain/spreadsheet_snapshot.dart';
import '../../../services/local_roster_file_service.dart';
import '../../schedule/data/schedule_json_codec.dart';
import '../data/backend_grid_roster_import_journal_gateway.dart';
import '../data/roster_analysis_api_client.dart';
import '../data/grid_roster_bundle_journal.dart';
import 'grid_roster_workbook_scanner.dart';
import 'roster_analysis_workbook_adapter.dart';
import '../domain/monthly_roster_section.dart';
import '../domain/grid_roster_import_provenance.dart';
import '../domain/roster_source_location.dart';
import '../domain/roster_region_candidate.dart';
import 'grid_roster_canonical_converter.dart';
import 'grid_roster_review_session.dart';
import 'roster_template_catalog_service.dart';
import 'image_roster_grid_parser.dart';
import 'roster_revision_diff_service.dart';
import 'google_sheets_grid_roster_adapter.dart';

/// Outcome of inspecting a committed Grid import journal.
enum GridRosterRecoveryDisposition {
  noCommittedBundle,
  ready,
  alreadyApplied,
  conflict,
}

/// Read-only assessment of a journal before any recovery write is attempted.
class GridRosterRecoveryAssessment {
  const GridRosterRecoveryAssessment({
    required this.scheduleId,
    required this.disposition,
    required this.currentSchedule,
    this.candidateSchedule,
    this.expectedRevision,
    this.importRunId,
    this.acceptedScheduleFingerprint,
    this.message,
  });

  final String scheduleId;
  final GridRosterRecoveryDisposition disposition;
  final Schedule? currentSchedule;
  final Schedule? candidateSchedule;
  final String? expectedRevision;
  final String? importRunId;
  final String? acceptedScheduleFingerprint;
  final String? message;

  bool get canRecover =>
      disposition == GridRosterRecoveryDisposition.ready;
}

/// A review session bound to the exact Schedule revision loaded for review.
class GridRosterImportReviewContext {
  const GridRosterImportReviewContext({
    required this.session,
    required this.targetSchedule,
    required this.targetExisted,
    this.sourceRevisionId,
    this.revisionDiff,
  });

  final GridRosterReviewSession session;
  final Schedule targetSchedule;
  final bool targetExisted;
  final String? sourceRevisionId;
  final RosterRevisionProvenanceDiff? revisionDiff;

  String get targetScheduleRevision => session.targetScheduleRevision;
}


/// OCR output for one rasterized PDF page. Page coordinates and observations
/// are intentionally not merged with any other page.
class PdfRosterPageOcrInput {
  const PdfRosterPageOcrInput({
    required this.pageIndex,
    required this.width,
    required this.height,
    required this.pageFingerprint,
    required this.recognizedText,
    this.sourceObservations = const [],
  });

  final int pageIndex;
  final int width;
  final int height;
  final String pageFingerprint;
  final String recognizedText;
  final List<RosterSourceObservation> sourceObservations;
}

/// Coordinates the local XLSX scan → review → canonical conversion →
/// journal commit → canonical repository save flow.
///
/// Calendar synchronization is deliberately not part of this service.
class GridRosterImportWorkflow {
  GridRosterImportWorkflow({
    required this.scheduleRepository,
    required this.journal,
    this.remoteJournalGateway,
    this.workbookScanner = const GridRosterWorkbookScanner(),
    this.imageRosterGridParser = const ImageRosterGridParser(),
    this.revisionDiffService = const RosterRevisionDiffService(),
    this.googleSheetsGridRosterAdapter = const GoogleSheetsGridRosterAdapter(),
    this.reviewSessionBuilder = const GridRosterReviewSessionBuilder(),
    this.canonicalConverter = const GridRosterCanonicalConverter(),
    this.scheduleCodec = const ScheduleJsonCodec(),
    this.templateCatalogService,
    this.sourceAnalysisClient,
  });

  static final Map<String, Future<void>> _scheduleMutationTails = {};

  final ScheduleRepository scheduleRepository;
  final GridRosterBundleJournal journal;
  final GridRosterImportJournalGateway? remoteJournalGateway;
  final GridRosterWorkbookScanner workbookScanner;
  final ImageRosterGridParser imageRosterGridParser;
  final RosterRevisionDiffService revisionDiffService;
  final GoogleSheetsGridRosterAdapter googleSheetsGridRosterAdapter;
  final GridRosterReviewSessionBuilder reviewSessionBuilder;
  final GridRosterCanonicalConverter canonicalConverter;
  final ScheduleJsonCodec scheduleCodec;
  /// Optional, authenticated personal layout-template catalog. Templates are
  /// suggestions only and never participate in source parsing or auto-approval.
  final RosterTemplateCatalogService? templateCatalogService;
  /// Optional authenticated Laravel proxy for server-side source evidence.
  final RosterAnalysisApiClient? sourceAnalysisClient;

  /// Inspects an XLSX/XLSM through Laravel/Python, then sends the returned
  /// original-coordinate evidence through the same local semantic parser.
  /// No Schedule write occurs here; callers must continue through prepareReview.
  /// Runs Thai/English server OCR and feeds its text into the existing
  /// source-aware image parser. Word boxes remain separate observations and
  /// are normalized against the exact uploaded image dimensions.
  Future<MonthlyRosterParseReport> inspectImageBytes({
    required List<int> bytes,
    required String filename,
    RosterImageProvenance? imageProvenance,
  }) async {
    final client = sourceAnalysisClient;
    if (client == null || !client.isConfigured) {
      throw StateError('ยังไม่ได้ตั้งค่า API สำหรับวิเคราะห์ตารางเวร');
    }
    final evidence = await client.inspectImage(bytes: bytes, filename: filename);
    if (!evidence.isImage) {
      throw const FormatException('Expected image OCR evidence.');
    }
    final ocr = evidence.evidence;
    final source = evidence.source;
    final width = source['width'];
    final height = source['height'];
    final fingerprint = source['sha256']?.toString();
    if (width is! int || height is! int || width <= 0 || height <= 0 ||
        fingerprint == null || fingerprint.isEmpty) {
      throw const FormatException('Image evidence has invalid source dimensions or fingerprint.');
    }

    final rawLines = ocr['lines'];
    final recognizedText = rawLines is List
        ? rawLines.whereType<Map>().map((line) => line['text']?.toString() ?? '').join('\n')
        : ocr['text']?.toString() ?? '';
    final observations = <RosterSourceObservation>[];
    final rawTokens = ocr['tokens'];
    if (rawTokens is List) {
      for (var index = 0; index < rawTokens.length; index++) {
        final rawToken = rawTokens[index];
        if (rawToken is! Map) continue;
        final token = rawToken.map((key, value) => MapEntry(key.toString(), value));
        final box = token['box'];
        if (box is! Map) continue;
        final left = box['left'];
        final top = box['top'];
        final boxWidth = box['width'];
        final boxHeight = box['height'];
        if (left is! int || top is! int || boxWidth is! int || boxHeight is! int ||
            left < 0 || top < 0 || boxWidth <= 0 || boxHeight <= 0 ||
            left + boxWidth > width || top + boxHeight > height) {
          continue;
        }
        final text = token['text']?.toString() ?? '';
        if (text.trim().isEmpty) continue;
        final rawConfidence = token['confidence'];
        final confidence = rawConfidence is num && rawConfidence >= 0 && rawConfidence <= 100
            ? rawConfidence.toDouble()
            : null;
        observations.add(
          RosterSourceObservation(
            id: 'python-ocr-$index',
            text: text,
            confidence: confidence,
            coordinateSpace: 'original_image_normalized_top_left',
            bounds: RosterSourceBounds(
              left: left / width,
              top: top / height,
              right: (left + boxWidth) / width,
              bottom: (top + boxHeight) / height,
            ),
          ),
        );
      }
    }

    final sourceHash = 'sha256:' + fingerprint;
    final provenance = imageProvenance ??
        RosterImageProvenance(
          sourceFileName: filename,
          originalFingerprint: sourceHash,
          croppedFingerprint: sourceHash,
          originalWidth: width,
          originalHeight: height,
          croppedWidth: width,
          croppedHeight: height,
          cropRectInOriginalImage: null,
        );
    if (provenance.croppedFingerprint != sourceHash ||
        provenance.croppedWidth != width ||
        provenance.croppedHeight != height) {
      throw StateError('OCR source fingerprint or dimensions do not match the selected image crop.');
    }
    return scanRecognizedImage(
      recognizedText: recognizedText,
      sourceFingerprint: sourceHash,
      sourceFileName: provenance.sourceFileName,
      sourceObservations: List.unmodifiable(observations),
      imageProvenance: provenance,
    );
  }

  Future<MonthlyRosterParseReport> inspectWorkbookBytes({
    required List<int> bytes,
    required String filename,
  }) async {
    final client = sourceAnalysisClient;
    if (client == null || !client.isConfigured) {
      throw StateError('ยังไม่ได้ตั้งค่า API สำหรับวิเคราะห์ตารางเวร');
    }
    final evidence = await client.inspectWorkbook(bytes: bytes, filename: filename);
    return const RosterAnalysisWorkbookAdapter().parse(evidence);
  }

  /// Converts corrected OCR text from a cropped image into the same
  /// source-bound Grid report consumed by [prepareReview], [convert] and
  /// [commit]. The image fingerprint is supplied by the capture layer; OCR
  /// never authorizes a Schedule write or bypasses human review.
  MonthlyRosterParseReport scanRecognizedImage({
    required String recognizedText,
    required String sourceFingerprint,
    required String sourceFileName,
    List<RosterSourceObservation> sourceObservations = const [],
    RosterImageProvenance? imageProvenance,
  }) {
    if (sourceFileName.trim().isEmpty) {
      throw ArgumentError.value(sourceFileName, 'sourceFileName');
    }
    if (imageProvenance != null &&
        imageProvenance.sourceFileName != sourceFileName.trim()) {
      throw ArgumentError.value(
        imageProvenance.sourceFileName,
        'imageProvenance.sourceFileName',
        'Must match the OCR source file name.',
      );
    }
    if (imageProvenance != null &&
        imageProvenance.croppedFingerprint != sourceFingerprint) {
      throw ArgumentError.value(
        imageProvenance.croppedFingerprint,
        'imageProvenance.croppedFingerprint',
        'Must match the Grid source fingerprint.',
      );
    }
    final input = const GridRosterOcrTextInputAdapter().toParserInput(
      recognizedText: recognizedText,
      sourceFileName: sourceFileName.trim(),
    );
    final sharedParsed = workbookScanner.sectionParser.parse(input);
    // The shared monthly-grid contract models shift labels on rows and assigned
    // people in date cells. A clearly labelled employee-row header is a
    // different source orientation (people on rows, shift codes in cells);
    // keep it on the OCR parser until the shared engine supports that semantic
    // mapping explicitly rather than silently reversing employee/shift roles.
    final hasEmployeeRowHeader = _hasEmployeeRowHeader(recognizedText);
    final usedLegacyFallback =
        hasEmployeeRowHeader || sharedParsed.sections.isEmpty;
    final parsed = usedLegacyFallback
        ? imageRosterGridParser.parse(
            recognizedText: recognizedText,
            sourceFingerprint: sourceFingerprint,
            sourceSheetTitle: sourceFileName.trim(),
          )
        : sharedParsed;
    final warnings = <String>[
      'ข้อมูลมาจาก OCR: กรุณาตรวจชื่อ วันที่ และรหัสเวรทุกช่องก่อนยืนยัน',
      if (hasEmployeeRowHeader)
        'ใช้ตัวอ่าน OCR สำรองเพื่อคงความหมายชื่อบุคลากรและรหัสเวรตามแกนต้นฉบับ',
      if (!hasEmployeeRowHeader && usedLegacyFallback)
        'ใช้ตัวอ่าน OCR สำรองสำหรับข้อความที่ยังไม่มีบริบทส่วนตารางจากตัววิเคราะห์กลาง',
      ...parsed.warnings,
    ];
    return MonthlyRosterParseReport(
      sections: parsed.sections,
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: parsed.sourceSheetCount == 0 ? 1 : parsed.sourceSheetCount,
      sheetSummaries: parsed.sheetSummaries.isEmpty
          ? [
              MonthlyRosterSheetScanSummary(
                sheetId: 0,
                title: sourceFileName.trim(),
                hidden: false,
                blockCount: parsed.sections.length,
                assignmentCount: parsed.assignments.length,
                warningCount: warnings.length,
              ),
            ]
          : parsed.sheetSummaries,
      sourceFingerprint: sourceFingerprint,
      sourceObservations: List.unmodifiable(sourceObservations),
      imageProvenance: imageProvenance,
      regionCandidates: parsed.regionCandidates,
    );
  }



  /// Compares a prior parse with a newly imported source revision. Results are
  /// reviewer guidance only; unchanged cells are not silently re-approved.
  RosterRevisionDiff compareSourceRevisions({
    required MonthlyRosterParseReport previous,
    required MonthlyRosterParseReport current,
  }) => revisionDiffService.compare(previous: previous, current: current);

  /// Parses each PDF page independently and then aggregates the reports while
  /// retaining the original PDF fingerprint, page index and page raster hash.
  /// OCR text is never concatenated across page boundaries.
  MonthlyRosterParseReport scanRecognizedPdfPages({
    required String recognizedTextSourceFileName,
    required String sourceFingerprint,
    required List<PdfRosterPageOcrInput> pages,
  }) {
    if (recognizedTextSourceFileName.trim().isEmpty ||
        sourceFingerprint.trim().isEmpty ||
        pages.isEmpty) {
      throw ArgumentError('PDF source identity and at least one page are required.');
    }
    final orderedPages = pages.toList()
      ..sort((left, right) => left.pageIndex.compareTo(right.pageIndex));
    final seenPages = <int>{};
    for (var index = 0; index < orderedPages.length; index++) {
      final page = orderedPages[index];
      if (page.pageIndex < 0 ||
          !seenPages.add(page.pageIndex) ||
          page.pageIndex != index ||
          page.width <= 0 ||
          page.height <= 0 ||
          page.pageFingerprint.trim().isEmpty) {
        throw ArgumentError(
          'PDF pages must have unique, contiguous zero-based indexes, '
          'positive dimensions and a page fingerprint.',
        );
      }
    }

    final sections = <MonthlyRosterSection>[];
    final warnings = <String>[];
    final summaries = <MonthlyRosterSheetScanSummary>[];
    final observations = <RosterSourceObservation>[];
    final regionCandidates = <RosterRegionCandidate>[];

    for (final page in orderedPages) {
      final pageTitle =
          '${recognizedTextSourceFileName.trim()} • Page ${page.pageIndex + 1}';
      final pageInput = const GridRosterOcrTextInputAdapter().toParserInput(
        recognizedText: page.recognizedText,
        sourceFileName: pageTitle,
        sourceUnitIndex: page.pageIndex,
        sourcePageIndex: page.pageIndex,
        sourcePageFingerprint: page.pageFingerprint,
      );
      final sharedReport = workbookScanner.sectionParser.parse(pageInput);
      // Employee-row OCR remains on the legacy semantic adapter until the
      // shared parser has an explicit employee-row/shift-cell mapping model.
      // Other page layouts use the shared context/section discovery engine.
      final useLegacyEmployeeRowParser =
          _hasEmployeeRowHeader(page.recognizedText) ||
          sharedReport.sections.isEmpty;
      final report = useLegacyEmployeeRowParser
          ? imageRosterGridParser.parse(
              recognizedText: page.recognizedText,
              sourceFingerprint: sourceFingerprint,
              sourceSheetTitle: pageTitle,
              sourcePageIndex: page.pageIndex,
              sourcePageFingerprint: page.pageFingerprint,
            )
          : sharedReport;
      sections.addAll(report.sections);
      warnings.addAll(
        report.warnings.map(
          (warning) => 'หน้า ${page.pageIndex + 1}: $warning',
        ),
      );
      summaries.addAll(report.sheetSummaries);
      regionCandidates.addAll(report.regionCandidates);

      for (final observation in page.sourceObservations) {
        if (observation.pageIndex != null &&
            observation.pageIndex != page.pageIndex) {
          throw ArgumentError(
            'OCR observation page index does not match its PDF page.',
          );
        }
        observations.add(
          RosterSourceObservation(
            id: 'pdf-page-${page.pageIndex + 1}:${observation.id}',
            text: observation.text,
            bounds: observation.bounds,
            confidence: observation.confidence,
            pageIndex: page.pageIndex,
            coordinateSpace: observation.coordinateSpace,
            textRedacted: observation.textRedacted,
          ),
        );
      }
    }

    return MonthlyRosterParseReport(
      sections: List.unmodifiable(sections),
      warnings: List.unmodifiable(warnings),
      sourceSheetCount: orderedPages.length,
      sheetSummaries: List.unmodifiable(summaries),
      sourceFingerprint: sourceFingerprint,
      sourceObservations: List.unmodifiable(observations),
      regionCandidates: List.unmodifiable(regionCandidates),
    );
  }

  /// Scans every worksheet in an owned Google Sheets snapshot through the
  /// same source-bound Grid review pipeline as XLSX and OCR imports.
  MonthlyRosterParseReport scanGoogleSheets({
    required SpreadsheetSnapshot snapshot,
  }) {
    return googleSheetsGridRosterAdapter.scan(snapshot);
  }

  MonthlyRosterParseReport scanWorkbook({
    required WorkbookInfo workbook,
    required GridRosterWorksheetRowsReader readWorksheet,
  }) {
    return workbookScanner.scan(
      workbook: workbook,
      readWorksheet: readWorksheet,
    );
  }

  /// Scans CSV, TSV and delimited text documents through the same review path.
  /// XLSX must use [scanWorkbook] so merged-cell and cell-style provenance is
  /// read from the original workbook rather than a lossy row snapshot.
  MonthlyRosterParseReport scanDelimitedDocument({
    required LocalRosterDocument document,
    required String fileName,
    String? timeZone,
  }) {
    if (document.extension == 'xlsx') {
      throw ArgumentError(
        'XLSX documents must use scanWorkbook to preserve workbook metadata.',
      );
    }
    final fingerprint = document.sourceFingerprint;
    if (fingerprint == null || fingerprint.trim().isEmpty) {
      throw ArgumentError(
        'Delimited roster document is missing its source fingerprint.',
      );
    }
    return workbookScanner.scanSnapshots(
      snapshots: document.snapshots,
      spreadsheetTitle: fileName,
      sourceFingerprint: fingerprint,
      timeZone: timeZone,
    );
  }

  /// Loads the current target from the canonical repository before review.
  /// A missing target is represented as an empty Schedule plus an explicit
  /// absent-revision token, not as a guessed existing revision.
  Future<Result<GridRosterImportReviewContext>> prepareReview({
    required MonthlyRosterParseReport report,
    required String targetScheduleId,
    required String targetScheduleName,
    required Iterable<Employee> employees,
    required Iterable<ShiftTemplate> shiftTemplates,
    String? sourceRevisionId,
  }) async {
    final sourceFingerprint = report.sourceFingerprint;
    if (report.sections.isEmpty) {
      return const ValidationFailure(
        'Workbook scan produced no Grid sections to review.',
      );
    }
    if (sourceFingerprint == null || sourceFingerprint.trim().isEmpty) {
      return const ValidationFailure(
        'Parsed workbook is missing its source fingerprint.',
      );
    }
    if (sourceRevisionId != null && sourceRevisionId.trim().isEmpty) {
      return const ValidationFailure('Source revision id must not be empty.');
    }
    if (targetScheduleId.trim().isEmpty || targetScheduleName.trim().isEmpty) {
      return const ValidationFailure(
        'Target Schedule id and name are required.',
      );
    }

    final recoveryResult = await inspectRecovery(targetScheduleId);
    if (recoveryResult case Failure<GridRosterRecoveryAssessment>()) {
      return _copyFailure<GridRosterRecoveryAssessment, GridRosterImportReviewContext>(
        recoveryResult,
      );
    }
    final recovery =
        (recoveryResult as Success<GridRosterRecoveryAssessment>).value;
    if (recovery.disposition == GridRosterRecoveryDisposition.ready ||
        recovery.disposition == GridRosterRecoveryDisposition.conflict) {
      return const ValidationFailure(
        'A previous committed Grid import journal must be reviewed or resolved before starting another import for this Schedule.',
      );
    }

    final loaded = await scheduleRepository.findById(targetScheduleId);
    if (loaded case Failure<Schedule?>()) {
      return _copyFailure<Schedule?, GridRosterImportReviewContext>(loaded);
    }
    final existing = (loaded as Success<Schedule?>).value;
    if (existing != null && existing.id != targetScheduleId) {
      return const ValidationFailure(
        'Schedule repository returned a different target identity.',
      );
    }
    final target = existing ??
        Schedule(id: targetScheduleId, name: targetScheduleName);
    final revision = revisionFor(existing, targetScheduleId);
    if (revision == null || revision.trim().isEmpty) {
      return const PersistenceFailure(
        'The Schedule repository did not provide an authoritative revision. '
        'Import review cannot continue without atomic conditional persistence.',
      );
    }
    try {
      final previousBundle = await journal.recover(targetScheduleId);
      final revisionDiff = previousBundle == null
          ? null
          : revisionDiffService.compareWithProvenance(
              previous: previousBundle.provenance,
              current: report,
            );
      final session = reviewSessionBuilder.build(
        report: report,
        employees: employees,
        shiftTemplates: shiftTemplates,
        sourceFingerprint: sourceFingerprint,
        targetScheduleId: targetScheduleId,
        targetScheduleRevision: revision,
      );
      return Success(
        GridRosterImportReviewContext(
          session: session,
          targetSchedule: target,
          targetExisted: existing != null,
          sourceRevisionId: sourceRevisionId,
          revisionDiff: revisionDiff,
        ),
      );
    } on Object catch (error, stackTrace) {
      return ValidationFailure(
        'Could not create the Grid review session.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Builds the canonical candidate from explicit per-assignment decisions.
  Result<GridRosterCanonicalConversionResult> convert({
    required GridRosterImportReviewContext context,
    required Iterable<Employee> employees,
    required Iterable<ShiftTemplate> shiftTemplates,
    required Map<String, GridRosterAssignmentDecision> decisions,
    required String importRunId,
    required String parserVersion,
    required DateTime createdAtUtc,
    GridRosterOcrLayoutReview? ocrLayoutReview,
    Map<String, GridRosterOcrLayoutReview> sectionOcrLayoutReviews = const {},
    Map<String, GridRosterOcrCellMapping> ocrCellMappings = const {},
  }) {
    try {
      return Success(
        canonicalConverter.convert(
          session: context.session,
          targetSchedule: context.targetSchedule,
          employees: employees,
          shiftTemplates: shiftTemplates,
          decisions: decisions,
          importRunId: importRunId,
          parserVersion: parserVersion,
          createdAtUtc: createdAtUtc,
          sourceRevisionId: context.sourceRevisionId,
          ocrLayoutReview: ocrLayoutReview,
          sectionOcrLayoutReviews: sectionOcrLayoutReviews,
          ocrCellMappings: ocrCellMappings,
        ),
      );
    } on Object catch (error, stackTrace) {
      return ValidationFailure(
        'Grid review could not be converted into a canonical Schedule.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Re-reads the live target revision, journals the accepted bundle, then
  /// saves the canonical Schedule through the existing repository API.
  ///
  /// If repository save fails after the journal commit, recover() can replay
  /// the committed Schedule only when the live repository is still at the
  /// original target revision. Repositories implementing
  /// ConditionalScheduleWriter receive that exact caller-owned revision at
  /// the write boundary. The built-in local repository serializes conditional
  /// writes within this process; custom repositories without the capability
  /// fail closed and cannot commit or recover a Schedule.
  Future<Result<Schedule>> commit({
    required GridRosterImportReviewContext context,
    required GridRosterCanonicalConversionResult conversion,
  }) =>
      _withScheduleMutationLock(
        context.session.targetScheduleId,
        () => _commitUnlocked(context: context, conversion: conversion),
      );

  Future<Result<Schedule>> _commitUnlocked({
    required GridRosterImportReviewContext context,
    required GridRosterCanonicalConversionResult conversion,
  }) async {
    if (conversion.schedule.id != context.session.targetScheduleId ||
        conversion.preparedProvenance.targetScheduleId !=
            context.session.targetScheduleId ||
        conversion.preparedProvenance.sourceFingerprint !=
            context.session.sourceFingerprint ||
        conversion.preparedProvenance.targetScheduleRevision !=
            context.targetScheduleRevision) {
      return const ValidationFailure(
        'Conversion result does not match the prepared target revision.',
      );
    }

    final liveResult = await scheduleRepository.findById(
      context.session.targetScheduleId,
    );
    if (liveResult case Failure<Schedule?>()) {
      return _copyFailure<Schedule?, Schedule>(liveResult);
    }
    final live = (liveResult as Success<Schedule?>).value;
    final liveRevision = revisionFor(live, context.session.targetScheduleId);
    if (liveRevision == null || liveRevision.trim().isEmpty) {
      return const PersistenceFailure(
        'The Schedule repository no longer provides an authoritative revision. '
        'No import data was committed.',
      );
    }
    if (liveRevision != context.targetScheduleRevision) {
      return const ValidationFailure(
        'Target Schedule changed after review. Reload and review again.',
      );
    }
    if (live != null &&
        scheduleCodec.encode(live) != scheduleCodec.encode(context.targetSchedule)) {
      return const ValidationFailure(
        'Loaded Schedule content no longer matches the review snapshot.',
      );
    }

    final acceptedFingerprint = scheduleFingerprint(conversion.schedule);
    final committedProvenance = conversion.committedProvenance(
      acceptedScheduleFingerprint: acceptedFingerprint,
    );
    try {
      await remoteJournalGateway?.appendPrepared(
        scheduleId: conversion.schedule.id,
        provenance: conversion.preparedProvenance,
      );
      final journalled = await journal.commit(
        schedule: conversion.schedule,
        preparedProvenance: conversion.preparedProvenance,
        committedProvenance: committedProvenance,
        currentTargetRevision: liveRevision,
      );
      await remoteJournalGateway?.appendCommitted(
        schedule: journalled.schedule,
        provenance: committedProvenance,
      );
      final beforeSaveResult = await scheduleRepository.findById(
        context.session.targetScheduleId,
      );
      if (beforeSaveResult case Failure<Schedule?>()) {
        return _copyFailure<Schedule?, Schedule>(beforeSaveResult);
      }
      final beforeSave =
          (beforeSaveResult as Success<Schedule?>).value;
      final beforeSaveRevision = revisionFor(
        beforeSave,
        context.session.targetScheduleId,
      );
      if (beforeSaveRevision == null || beforeSaveRevision != liveRevision) {
        return const ValidationFailure(
          'Target Schedule changed while the bundle was being committed. '
          'The journal is retained for conflict-aware recovery.',
        );
      }
      return await _saveAndVerifyWithRevision(journalled.schedule, liveRevision);
    } on Object catch (error, stackTrace) {
      return PersistenceFailure(
        'The Grid bundle could not be committed or saved. '
        'If the journal reached COMMITTED, run recovery before retrying.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Discovers Schedule IDs with local or account-owned remote import journals.
  ///
  /// Discovery never replays a journal. Each returned ID must be presented for
  /// explicit review and passed to [recover] only after the user selects it.
  Future<List<String>> discoverLocalRecoveryScheduleIds() =>
      journal.discoverScheduleIds();

  Future<List<String>> discoverRemoteRecoveryScheduleIds() async =>
      await remoteJournalGateway?.discoverScheduleIds() ?? const <String>[];

  Future<List<String>> discoverRecoveryScheduleIds() async {
    final localIds = await discoverLocalRecoveryScheduleIds();
    final remoteIds = await discoverRemoteRecoveryScheduleIds();
    return {...localIds, ...remoteIds}.toList()..sort();
  }

  /// Inspects a journal without mutating canonical Schedule storage.
  ///
  /// A configured remote journal is authoritative for discovery/recovery
  /// failures: network or authorization errors are surfaced, never treated as
  /// an empty journal. The caller must present a [ready] assessment to the
  /// user before calling [recover].
  Future<Result<GridRosterRecoveryAssessment>> inspectRecovery(
    String scheduleId,
  ) async {
    if (scheduleId.trim().isEmpty) {
      return const ValidationFailure('A Schedule ID is required for recovery.');
    }

    final liveResult = await scheduleRepository.findById(scheduleId);
    if (liveResult case Failure<Schedule?>()) {
      return _copyFailure<Schedule?, GridRosterRecoveryAssessment>(liveResult);
    }
    final live = (liveResult as Success<Schedule?>).value;

    try {
      final localSnapshot = await journal.recover(scheduleId);
      final remoteSnapshots = await _remoteSnapshots(scheduleId);
      final candidates = <GridRosterBundleJournalSnapshot>[
        ?localSnapshot,
        ...remoteSnapshots,
      ];
      final liveFingerprint =
          live == null ? null : scheduleFingerprint(live);
      final alreadyAppliedCandidates = liveFingerprint == null
          ? const <GridRosterBundleJournalSnapshot>[]
          : candidates
              .where(
                (candidate) =>
                    candidate.provenance.acceptedScheduleFingerprint ==
                    liveFingerprint,
              )
              .toList(growable: false);
      final snapshot = _newestJournalSnapshot(
        alreadyAppliedCandidates.isNotEmpty
            ? alreadyAppliedCandidates
            : candidates,
      );
      if (snapshot == null) {
        return Success(
          GridRosterRecoveryAssessment(
            scheduleId: scheduleId,
            disposition: GridRosterRecoveryDisposition.noCommittedBundle,
            currentSchedule: live,
            message: 'No committed import bundle is available.',
          ),
        );
      }

      final acceptedFingerprint =
          snapshot.provenance.acceptedScheduleFingerprint;
      if (acceptedFingerprint == null) {
        return const ValidationFailure(
          'Committed journal is missing its accepted Schedule fingerprint.',
        );
      }
      if (scheduleFingerprint(snapshot.schedule) != acceptedFingerprint) {
        return const ValidationFailure(
          'Committed journal fingerprint does not match its canonical Schedule payload.',
        );
      }
      if (live != null && scheduleFingerprint(live) == acceptedFingerprint) {
        return Success(
          GridRosterRecoveryAssessment(
            scheduleId: scheduleId,
            disposition: GridRosterRecoveryDisposition.alreadyApplied,
            currentSchedule: live,
            candidateSchedule: snapshot.schedule,
            expectedRevision: snapshot.provenance.targetScheduleRevision,
            importRunId: snapshot.provenance.importRunId,
            acceptedScheduleFingerprint: acceptedFingerprint,
            message: 'The accepted Schedule is already present.',
          ),
        );
      }

      final liveRevision = revisionFor(live, scheduleId);
      if (liveRevision == null || liveRevision.trim().isEmpty) {
        return const PersistenceFailure(
          'The Schedule repository cannot verify the journal base revision. '
          'Recovery is blocked without atomic conditional persistence.',
        );
      }
      if (liveRevision != snapshot.provenance.targetScheduleRevision) {
        return Success(
          GridRosterRecoveryAssessment(
            scheduleId: scheduleId,
            disposition: GridRosterRecoveryDisposition.conflict,
            currentSchedule: live,
            candidateSchedule: snapshot.schedule,
            expectedRevision: snapshot.provenance.targetScheduleRevision,
            importRunId: snapshot.provenance.importRunId,
            acceptedScheduleFingerprint: acceptedFingerprint,
            message:
                'Canonical Schedule changed after the journal base revision.',
          ),
        );
      }

      return Success(
        GridRosterRecoveryAssessment(
          scheduleId: scheduleId,
          disposition: GridRosterRecoveryDisposition.ready,
          currentSchedule: live,
          candidateSchedule: snapshot.schedule,
          expectedRevision: snapshot.provenance.targetScheduleRevision,
          importRunId: snapshot.provenance.importRunId,
          acceptedScheduleFingerprint: acceptedFingerprint,
          message: 'The committed bundle can be recovered against its base revision.',
        ),
      );
    } on Object catch (error, stackTrace) {
      return ValidationFailure(
        'Could not inspect the Grid import journal.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Applies the exact assessment shown to the reviewer.
  ///
  /// The current journal is re-read and must still match the preview's run ID,
  /// accepted fingerprint, candidate payload and base revision. This prevents
  /// a changed journal from being substituted after the user confirms a
  /// different preview.
  Future<Result<Schedule?>> recoverAssessment(
    GridRosterRecoveryAssessment assessment,
  ) =>
      _withScheduleMutationLock(
        assessment.scheduleId,
        () => _recoverAssessmentUnlocked(assessment),
      );

  Future<Result<Schedule?>> _recoverAssessmentUnlocked(
    GridRosterRecoveryAssessment assessment,
  ) async {
    if (!assessment.canRecover) {
      return const ValidationFailure(
        'Only a ready recovery assessment can be committed.',
      );
    }
    final candidate = assessment.candidateSchedule;
    final expectedRevision = assessment.expectedRevision;
    final importRunId = assessment.importRunId;
    final acceptedFingerprint = assessment.acceptedScheduleFingerprint;
    if (candidate == null ||
        expectedRevision == null ||
        importRunId == null ||
        acceptedFingerprint == null) {
      return const ValidationFailure(
        'Recovery assessment is missing its candidate or revision evidence.',
      );
    }

    try {
      final localSnapshot = await journal.recover(assessment.scheduleId);
      final remoteSnapshots = await _remoteSnapshots(assessment.scheduleId);
      final candidates = <GridRosterBundleJournalSnapshot>[
        ?localSnapshot,
        ...remoteSnapshots,
      ];
      final snapshot = _newestJournalSnapshot(
        candidates.where(
          (candidate) => candidate.provenance.importRunId == importRunId,
        ),
      );
      if (snapshot == null ||
          snapshot.provenance.importRunId != importRunId ||
          snapshot.provenance.targetScheduleRevision != expectedRevision ||
          snapshot.provenance.acceptedScheduleFingerprint !=
              acceptedFingerprint ||
          scheduleFingerprint(snapshot.schedule) != acceptedFingerprint ||
          scheduleCodec.encode(snapshot.schedule) !=
              scheduleCodec.encode(candidate)) {
        return const ValidationFailure(
          'The recovery journal changed after preview. Inspect it again before retrying.',
        );
      }

      final latestResult =
          await scheduleRepository.findById(assessment.scheduleId);
      if (latestResult case Failure<Schedule?>()) return latestResult;
      final latest = (latestResult as Success<Schedule?>).value;
      if (latest != null &&
          scheduleFingerprint(latest) == acceptedFingerprint) {
        return Success(latest);
      }
      final latestRevision = revisionFor(latest, assessment.scheduleId);
      if (latestRevision == null || latestRevision != expectedRevision) {
        return const ValidationFailure(
          'Recovery target changed after preview. No Schedule was overwritten.',
        );
      }

      final saved = await _saveAndVerifyWithRevision(candidate, expectedRevision);
      return switch (saved) {
        Success<Schedule>(value: final schedule) => Success(schedule),
        Failure<Schedule>() => _copyFailure<Schedule, Schedule?>(saved),
      };
    } on Object catch (error, stackTrace) {
      return ValidationFailure(
        'Could not commit the reviewed Grid recovery.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Read-only compatibility entry point. A ready journal is never replayed
  /// here; callers must show inspectRecovery to the user and then pass that
  /// exact assessment to recoverAssessment after explicit confirmation.
  Future<Result<Schedule?>> recover(String scheduleId) async {
    final assessmentResult = await inspectRecovery(scheduleId);
    if (assessmentResult case Failure<GridRosterRecoveryAssessment>()) {
      return _copyFailure<GridRosterRecoveryAssessment, Schedule?>(
        assessmentResult,
      );
    }
    final assessment =
        (assessmentResult as Success<GridRosterRecoveryAssessment>).value;
    switch (assessment.disposition) {
      case GridRosterRecoveryDisposition.noCommittedBundle:
      case GridRosterRecoveryDisposition.alreadyApplied:
        return Success(assessment.currentSchedule);
      case GridRosterRecoveryDisposition.conflict:
        return const ValidationFailure(
          'Recovery conflict: canonical Schedule changed after the journal base revision.',
        );
      case GridRosterRecoveryDisposition.ready:
        return const ValidationFailure(
          'Recovery is ready but requires explicit review and confirmation. '
          'Pass the reviewed assessment to recoverAssessment.',
        );
    }
  }

  Future<List<GridRosterBundleJournalSnapshot>> _remoteSnapshots(
    String scheduleId,
  ) async {
    final gateway = remoteJournalGateway;
    if (gateway == null) return const [];
    if (gateway is GridRosterImportJournalCandidateGateway) {
      return (gateway as GridRosterImportJournalCandidateGateway)
          .recoverCandidates(scheduleId);
    }
    final snapshot = await gateway.recover(scheduleId);
    return snapshot == null ? const [] : [snapshot];
  }

  /// Serializes the complete journal + canonical Schedule mutation for one
  /// Schedule ID across workflow instances in this Dart isolate.
  Future<T> _withScheduleMutationLock<T>(
    String scheduleId,
    Future<T> Function() action,
  ) async {
    final previous = _scheduleMutationTails[scheduleId] ?? Future<void>.value();
    final release = Completer<void>();
    final tail = release.future;
    _scheduleMutationTails[scheduleId] = tail;
    await previous;
    try {
      return await action();
    } finally {
      release.complete();
      if (identical(_scheduleMutationTails[scheduleId], tail)) {
        _scheduleMutationTails.remove(scheduleId);
      }
    }
  }

  Future<Result<Schedule>> _saveWithRevision(
    Schedule schedule,
    String expectedRevision,
  ) {
    final repository = scheduleRepository;
    if (repository is! ConditionalScheduleWriter) {
      return Future.value(
        const PersistenceFailure<Schedule>(
          'The Schedule repository does not support atomic conditional writes. '
          'No Schedule was saved.',
        ),
      );
    }
    return (repository as ConditionalScheduleWriter).saveIfRevision(
      schedule,
      expectedRevision,
    );
  }

  /// Saves with the caller-owned revision, then verifies the durable
  /// read-back before reporting success. A committed journal remains available
  /// for recovery if the repository acknowledges a write but returns stale,
  /// missing, or different content.
  Future<Result<Schedule>> _saveAndVerifyWithRevision(
    Schedule schedule,
    String expectedRevision,
  ) async {
    final saved = await _saveWithRevision(schedule, expectedRevision);
    if (saved case Failure<Schedule>()) return saved;

    final readbackResult = await scheduleRepository.findById(schedule.id);
    if (readbackResult case Failure<Schedule?>()) {
      return _copyFailure<Schedule?, Schedule>(readbackResult);
    }
    final readback = (readbackResult as Success<Schedule?>).value;
    if (readback == null ||
        scheduleCodec.encode(readback) != scheduleCodec.encode(schedule)) {
      return const PersistenceFailure<Schedule>(
        'Schedule write was acknowledged but read-back did not match the '
        'approved candidate. The committed journal is retained for recovery.',
      );
    }

    final readbackRevision = revisionFor(readback, schedule.id);
    if (readbackRevision == null || readbackRevision == expectedRevision) {
      return const PersistenceFailure<Schedule>(
        'Schedule read-back did not provide an advanced authoritative revision. '
        'The committed journal is retained for recovery.',
      );
    }
    return Success(readback);
  }

  String scheduleFingerprint(Schedule schedule) =>
      'sha256:${sha256.convert(utf8.encode(scheduleCodec.encode(schedule)))}';

  String? revisionFor(Schedule? schedule, String scheduleId) {
    final source = scheduleRepository;
    if (source is! ScheduleRevisionSource) return null;
    final revisionSource = source as ScheduleRevisionSource;
    return schedule == null
        ? revisionSource.revisionForAbsentSchedule(scheduleId)
        : revisionSource.revisionForSnapshot(schedule);
  }

}

GridRosterBundleJournalSnapshot? _newestJournalSnapshot(
  Iterable<GridRosterBundleJournalSnapshot> candidates,
) {
  GridRosterBundleJournalSnapshot? newest;
  for (final candidate in candidates) {
    final candidateTime =
        candidate.journaledAtUtc ?? candidate.provenance.createdAtUtc;
    final newestTime = newest == null
        ? null
        : newest.journaledAtUtc ?? newest.provenance.createdAtUtc;
    // Later entries win timestamp ties. Remote candidates are supplied in
    // backend record-ID order, so the highest committed record remains stable.
    if (newestTime == null || !candidateTime.isBefore(newestTime)) {
      newest = candidate;
    }
  }
  return newest;
}

Result<TTarget> _copyFailure<TSource, TTarget>(Result<TSource> result) {
  final failure = result as Failure<TSource>;
  return switch (failure) {
    ValidationFailure<TSource>() => ValidationFailure(
      failure.message,
      fieldErrors: failure.fieldErrors,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
    NetworkFailure<TSource>() => NetworkFailure(
      failure.message,
      statusCode: failure.statusCode,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
    ImportFailure<TSource>() => ImportFailure(
      failure.message,
      rowNumber: failure.rowNumber,
      column: failure.column,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
    PersistenceFailure<TSource>() => PersistenceFailure(
      failure.message,
      cause: failure.cause,
      stackTrace: failure.stackTrace,
    ),
  };
}
bool _hasEmployeeRowHeader(String recognizedText) {
  const employeeHeaderLabels = {
    'พนักงาน',
    'ชื่อ',
    'ชื่อบุคลากร',
    'บุคลากร',
    'ผู้ปฏิบัติงาน',
    'employee',
    'employees',
    'staff',
    'staffname',
    'name',
    'fullname',
  };
  for (final line in recognizedText.split(RegExp(r'\r\n|\n|\r'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    final cells = trimmed.contains('|')
        ? trimmed.split('|')
        : trimmed.contains('\t')
            ? trimmed.split('\t')
            : trimmed.split(RegExp(r'\s{2,}'));
    if (cells.length < 3) continue;
    final firstCell = cells.first
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s:：._-]+'), '');
    if (employeeHeaderLabels.contains(firstCell)) return true;
  }
  return false;
}


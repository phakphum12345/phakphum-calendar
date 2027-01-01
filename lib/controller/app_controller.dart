import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:googleapis/calendar/v3.dart' as calendar;
import 'package:url_launcher/url_launcher.dart';

import '../models/app_settings.dart';
import '../models/audit_entry.dart';
import '../models/calendar_busy_period.dart';
import '../models/roster_period.dart';
import '../models/roster_reference_comparison.dart';
import '../models/roster_assignment_timeline.dart';
import '../models/saved_sheet.dart';
import '../models/shift.dart';
import '../models/shift_alert.dart';
import '../models/tool_definition.dart';
import '../domain/entities/schedule.dart';
import '../domain/entities/schedule_month.dart';
import '../domain/entities/shift_template.dart';
import '../domain/repositories/schedule_repository.dart';
import '../domain/repositories/conditional_schedule_writer.dart';
import '../domain/repositories/schedule_revision_source.dart';
import '../domain/repositories/shift_template_repository.dart';
import '../core/result/result.dart';
import '../core/google/google_scopes.dart';
import '../features/schedule/data/legacy_schedule_adapter.dart';
import '../features/schedule/data/backend_schedule_repository.dart';
import '../features/schedule/data/shared_preferences_schedule_repository.dart';
import '../features/shift_templates/application/shift_template_controller.dart'
    show defaultShiftTemplates;
import '../features/shift_templates/infrastructure/backend_shift_template_repository.dart';
import '../features/shift_templates/infrastructure/shared_preferences_shift_template_repository.dart';
import '../features/schedule/data/schedule_json_codec.dart';
import '../features/shift_parser/application/monthly_roster_workbook_scanner.dart';
import '../features/shift_parser/application/monthly_roster_section_parser.dart';
import '../features/shift_exchange/application/shift_transaction_schedule_projector.dart';
import '../features/shift_exchange/infrastructure/shift_transaction_api_client.dart';
import '../features/shift_exchange/application/shift_transaction_calendar_sync_preview.dart';
import '../features/shift_exchange/application/shift_transaction_calendar_sync_mapper.dart';
import '../features/shift_parser/application/monthly_roster_conversion_diagnostics.dart';
import '../features/shift_parser/application/roster_import_target_resolver.dart';
import '../features/shift_parser/application/smart_roster_analyze_generator.dart';
import '../features/shift_parser/domain/monthly_roster_section.dart';
import '../features/shift_parser/domain/roster_sync_period_filter.dart';
import '../features/workflow/application/shift_calendar_workflow_controller.dart';
import '../features/diff_engine/domain/calendar_event_candidate.dart';
import '../services/calendar_service.dart';
import '../services/calendar_color_service.dart';
import '../services/drive_archive_service.dart';
import '../services/drive_ownership_service.dart';
import '../services/google_auth_service.dart';
import '../services/google_api_client.dart';
import '../services/local_roster_file_service.dart';
import '../services/roster_revision_service.dart';
import '../services/timeline_archive_service.dart';
import '../services/settings_service.dart';
import '../services/sheets_service.dart';
import '../services/shift_alert_service.dart';
import '../services/shift_parser.dart';
import '../core/state/controller_state.dart';
import '../features/diff_engine/domain/calendar_diff.dart';
import '../services/roster_timeline_generator.dart';

class AppController extends ChangeNotifier implements ControllerState {
  factory AppController({
    required GoogleAuthGateway auth,
    required AppSettingsStore settingsService,
    required RosterSheetsGateway sheetsService,
    required RosterShiftParser parser,
    required ShiftAlertPolicy alertService,
    required LegacyCalendarGateway calendarService,
    required DriveArchiveGateway archiveService,
    required DriveOwnershipGateway ownershipService,
    required LocalRosterSource localFileService,
    required ScheduleRepository scheduleRepository,
    ShiftTemplateRepository? shiftTemplateRepository,
    ShiftTemplateRepository? guestShiftTemplateRepository,
    required LegacyScheduleAdapter legacyScheduleAdapter,
    required Future<ShiftCalendarWorkflowController> Function()
    calendarWorkflowControllerFactory,
  }) {
    return AppController._(
      auth: auth,
      settingsService: settingsService,
      sheetsService: sheetsService,
      parser: parser,
      alertService: alertService,
      calendarService: calendarService,
      archiveService: archiveService,
      ownershipService: ownershipService,
      localFileService: localFileService,
      scheduleRepository: scheduleRepository,
      shiftTemplateRepository: shiftTemplateRepository,
      guestShiftTemplateRepository: guestShiftTemplateRepository,
      legacyScheduleAdapter: legacyScheduleAdapter,
      calendarWorkflowControllerFactory: calendarWorkflowControllerFactory,
    );
  }

  factory AppController.demo({
    required GoogleAuthGateway auth,
    required AppSettingsStore settingsService,
    required RosterSheetsGateway sheetsService,
    required RosterShiftParser parser,
    required ShiftAlertPolicy alertService,
    required LegacyCalendarGateway calendarService,
    required DriveArchiveGateway archiveService,
    required DriveOwnershipGateway ownershipService,
    required LocalRosterSource localFileService,
    required ScheduleRepository scheduleRepository,
    ShiftTemplateRepository? shiftTemplateRepository,
    ShiftTemplateRepository? guestShiftTemplateRepository,
    required LegacyScheduleAdapter legacyScheduleAdapter,
    required Future<ShiftCalendarWorkflowController> Function()
    calendarWorkflowControllerFactory,
  }) {
    final controller = AppController(
      auth: auth,
      settingsService: settingsService,
      sheetsService: sheetsService,
      parser: parser,
      alertService: alertService,
      calendarService: calendarService,
      archiveService: archiveService,
      ownershipService: ownershipService,
      localFileService: localFileService,
      scheduleRepository: scheduleRepository,
      shiftTemplateRepository: shiftTemplateRepository,
      guestShiftTemplateRepository: guestShiftTemplateRepository,
      legacyScheduleAdapter: legacyScheduleAdapter,
      calendarWorkflowControllerFactory: calendarWorkflowControllerFactory,
    );
    controller._initializeDemo();
    return controller;
  }

  AppController._({
    required this.auth,
    required this._settingsService,
    required this._sheetsService,
    required this._parser,
    required this._alertService,
    required this._calendarService,
    required this._archiveService,
    required this._ownershipService,
    required this._localFileService,
    required this._scheduleRepository,
    this._shiftTemplateRepository,
    this._guestShiftTemplateRepository,
    required this._legacyScheduleAdapter,
    required this._calendarWorkflowControllerFactory,
  });

  void _initializeDemo() {
    initialized = true;
    // Demo controllers already own a fully materialized in-memory Schedule;
    // they do not need the asynchronous account-context loader.
    _scheduleContextReady = true;
    settings = AppSettings.defaults();
    final sourceShifts = [
      Shift(
        code: 'UP1',
        rowLabel: 'P1 เช้า',
        assignedName: '',
        start: DateTime(2026, 8, 3, 8),
        end: DateTime(2026, 8, 3, 16),
        sheetTitle: 'ตัวอย่าง',
        cell: 'D5',
        category: ShiftCategory.own,
      ),
      Shift(
        code: 'UG',
        rowLabel: 'GEN',
        assignedName: '',
        start: DateTime(2026, 8, 8, 7, 30),
        end: DateTime(2026, 8, 8, 12),
        sheetTitle: 'ตัวอย่าง',
        cell: 'I40',
        category: ShiftCategory.clinic,
      ),
      Shift(
        code: 'NP2',
        rowLabel: 'P2 ดึก',
        assignedName: '',
        start: DateTime(2026, 8, 10),
        end: DateTime(2026, 8, 10, 8),
        sheetTitle: 'ตัวอย่าง',
        cell: 'K7',
        category: ShiftCategory.own,
      ),
      Shift(
        code: 'UP3',
        rowLabel: 'P3 เช้า',
        assignedName: '',
        start: DateTime(2026, 8, 11, 8),
        end: DateTime(2026, 8, 11, 16),
        sheetTitle: 'ตัวอย่าง',
        cell: 'K9',
        category: ShiftCategory.own,
      ),
    ];
    _loadedRosterShifts = sourceShifts;
    _replaceLegacyShifts(
      _alertService.addOffDutyPeriods(sourceShifts),
      persist: false,
    );
    _rebuildAlerts();
  }

  final GoogleAuthGateway auth;
  final AppSettingsStore _settingsService;
  final RosterSheetsGateway _sheetsService;
  RosterShiftParser _parser;
  final ShiftTemplateRepository? _shiftTemplateRepository;
  final ShiftTemplateRepository? _guestShiftTemplateRepository;
  int _shiftTemplateLoadGeneration = 0;
  List<ShiftTemplate> _shiftTemplates = const [];
  final ShiftAlertPolicy _alertService;
  final LegacyCalendarGateway _calendarService;
  final DriveArchiveGateway _archiveService;
  final DriveOwnershipGateway _ownershipService;
  final LocalRosterSource _localFileService;
  final ScheduleRepository _scheduleRepository;
  final SharedPreferencesScheduleRepository _guestScheduleRepository =
      SharedPreferencesScheduleRepository();
  bool _usingGuestScheduleRepository = false;
  final LegacyScheduleAdapter _legacyScheduleAdapter;
  final Future<ShiftCalendarWorkflowController> Function()
  _calendarWorkflowControllerFactory;

  AppSettings settings = AppSettings.defaults();
  late LegacyScheduleConversion _legacySchedule = _legacyScheduleAdapter
      .toCanonical(
        const [],
        id: _runtimeScheduleId,
        name: _runtimeScheduleName,
      );
  Future<void> _pendingScheduleWrite = Future.value();
  Schedule? _lastPersistedSchedule;
  bool _isDisposed = false;

  /// Canonical runtime schedule used by all legacy schedule orchestration.
  Schedule get canonicalSchedule => _legacySchedule.schedule;

  /// Read-only compatibility projection for source editing and import workflows.
  /// This remains the original canonical schedule, not a transaction overlay.
  List<Shift> get shifts => _legacySchedule.toLegacyShifts();

  int get loadedRosterShiftCount => _loadedRosterShifts.length;
  int get filteredRosterShiftCount =>
      _filterToSyncDateRange(_loadedRosterShifts).length;

  final ShiftTransactionScheduleProjector _shiftTransactionProjector =
      const ShiftTransactionScheduleProjector();
  List<ShiftTransactionSnapshot> _shiftTransactions = const [];

  ShiftTransactionScheduleProjection get _shiftTransactionProjection =>
      _shiftTransactionProjector.project(
        source: canonicalSchedule,
        transactions: _shiftTransactions,
      );

  /// Effective view with approved transfers applied; canonical source is untouched.
  Schedule get effectiveSchedule => _shiftTransactionProjection.schedule;

  /// Legacy read-only view of the effective schedule, retaining imported metadata.
  List<Shift> get effectiveShifts =>
      _legacySchedule.toLegacyShifts(schedule: effectiveSchedule);

  List<String> get shiftTransactionProjectionWarnings =>
      _shiftTransactionProjection.warnings;

  void updateShiftTransactions(List<ShiftTransactionSnapshot> transactions) {
    final pending = _pendingShiftTransactionCalendarSync;
    if (pending != null) {
      final latest = transactions.where(
        (item) => item.id == pending.transactionId,
      );
      if (latest.length != 1 ||
          latest.single.version != pending.transactionVersion) {
        cancelShiftTransactionCalendarSyncPreview();
      }
    }
    _shiftTransactions = List.unmodifiable(transactions);
    notifyListeners();
  }

  void clearShiftTransactions() {
    cancelShiftTransactionCalendarSyncPreview();
    if (_shiftTransactions.isEmpty) return;
    _shiftTransactions = const [];
    notifyListeners();
  }

  List<ShiftAlert> alerts = [];
  List<CalendarBusyPeriod> calendarPeriods = [];
  Set<String> _duplicateCalendarEventIds = {};
  List<ManagedCalendarDuplicateEvent> _duplicateCalendarEventSnapshots = [];
  Map<String, ShiftAlertDecision> alertDecisions = {};
  List<AuditEntry> auditEntries = [];
  List<SavedSheet> savedSheets = [];
  List<RecentOwnedSheet> recentOwnedSheets = [];
  Set<String> existingKeys = {};
  Map<String, RosterAssignmentTimeline> _revisionTimelines = const {};
  List<RosterRevisionDocument> _revisionDocuments = const [];

  /// Read-only historical roster ownership chains for connected workspaces.
  Map<String, RosterAssignmentTimeline> get revisionTimelines =>
      Map.unmodifiable(_revisionTimelines);

  /// Read-only archived Drive revisions available for explicit restore review.
  List<RosterRevisionDocument> get revisionDocuments =>
      List.unmodifiable(_revisionDocuments);
  int _loadedRevisionCount = 0;
  int _timelineLoadGeneration = 0;
  bool timelineLoading = false;
  String? _loadedTimelineScope;
  String? timelineWarning;
  List<String> sheetTitles = [];
  Set<String> pinnedToolIds = {...defaultPinnedToolIds};
  // Keep Google Calendar audit history enabled by default; callers can still
  // disable it explicitly for a session when the user requests that.
  bool shiftTimelineEnabled = true;
  bool initialized = false;
  bool busy = false;
  bool recentSheetHistoryLoaded = false;
  String? status;
  @override
  String? error;
  DateTime? lastRefresh;
  Timer? _autoRefreshTimer;
  String? _observedAccountId;
  int _scheduleContextLoadGeneration = 0;
  bool _scheduleContextLoading = false;
  bool _scheduleContextReady = false;
  String? localSourceLabel;
  String? localReferenceLabel;
  List<Shift> localReferenceShifts = [];
  List<Shift> _currentAllRosterShifts = [];
  List<Shift> _referenceAllRosterShifts = [];
  List<Shift> _loadedRosterShifts = [];
  bool _syncRangeCustomized = false;
  MonthlyRosterParseReport _allMonthlyRoster = const MonthlyRosterParseReport(
    sections: [],
    warnings: [],
  );
  MonthlyRosterParseReport monthlyRoster = const MonthlyRosterParseReport(
    sections: [],
    warnings: [],
  );
  MonthlyRosterConversionReport monthlyRosterConversion =
      const MonthlyRosterConversionReport(
        shifts: [],
        unconvertedAssignments: [],
      );
  DateTime? syncRangeStart;
  DateTime? syncRangeEnd;
  final Map<String, _ShiftOverride> _shiftOverrides = {};
  final Map<String, String> _shiftOverrideSourceKeys = {};
  ShiftCalendarWorkflowController? _pendingCalendarWorkflow;
  _PendingShiftTransactionCalendarSync? _pendingShiftTransactionCalendarSync;

  static const _runtimeScheduleId = 'legacy-runtime';
  static const _runtimeScheduleName = 'Legacy runtime schedule';

  @override
  bool get loading => busy || _scheduleContextLoading;
  bool get identityContextReady => _scheduleContextReady;
  bool get identityContextLoading => _scheduleContextLoading;

  @override
  bool get success =>
      initialized &&
      !busy &&
      !_scheduleContextLoading &&
      _scheduleContextReady &&
      error == null;

  @override
  String? get message => error ?? status;

  int get includedCount =>
      effectiveShifts.where((shift) => !shift.excluded).length;
  int get existingCount =>
      effectiveShifts.where(_matchesCurrentCalendar).length;
  int get duplicateCalendarEventCount => _duplicateCalendarEventIds.length;
  int get newCount => effectiveShifts
      .where((shift) => !shift.excluded && !_matchesCurrentCalendar(shift))
      .length;
  int get pendingAlertCount => alerts.where((alert) => alert.isPending).length;
  int get conflictAlertCount =>
      alerts.where((alert) => alert.isConflict).length;
  RosterReferenceComparison? get localReferenceComparison =>
      localReferenceLabel == null
      ? null
      : RosterReferenceComparison.compare(
          syncShifts: shifts,
          referenceShifts: localReferenceShifts,
        );
  int get localReceivedShiftCount => _relationshipCount(received: true);
  int get localGivenShiftCount => _relationshipCount(received: false);

  bool _matchesCurrentCalendar(Shift shift) =>
      _calendarService.matchesExistingShift(shift, existingKeys) ||
      calendarPeriods.any(
        (period) => CalendarService.matchesEquivalentPeriod(shift, period),
      );

  List<String> get rosterSearchNames {
    final names = <String>{};
    final enteredName = settings.targetName.trim();
    if (enteredName.isNotEmpty) names.add(enteredName);
    // A cached account object can outlive sign-out. Never use its profile
    // name to decide which person a local file import should select.
    final displayName = auth.isSignedIn
        ? auth.account?.displayName?.trim() ?? ''
        : '';
    if (displayName.isNotEmpty) {
      names.add(displayName);
      names.addAll(
        displayName
            .split(RegExp(r'\s+'))
            .map((part) => part.trim())
            .where((part) => part.length >= 2),
      );
    }
    return names.toList(growable: false);
  }

  Future<void> initialize() async {
    if (initialized) return;
    await Future.wait<void>([
      () async {
        try {
          settings = await _settingsService.load();
        } catch (caught) {
          error = 'โหลดการตั้งค่าไม่สำเร็จ: $caught';
        }
      }(),
      () async {
        try {
          auditEntries = await _settingsService.loadAudit();
        } catch (caught) {
          error ??= 'โหลดบันทึกไม่สำเร็จ: $caught';
        }
      }(),
      () async {
        try {
          savedSheets = await _settingsService.loadSavedSheets();
        } catch (caught) {
          error ??= 'โหลดรายการชีตที่บันทึกไม่สำเร็จ: $caught';
        }
      }(),
      () async {
        try {
          pinnedToolIds = await _settingsService.loadPinnedToolIds();
        } catch (caught) {
          error ??= 'โหลดแถบเครื่องมือไม่สำเร็จ: $caught';
        }
      }(),
      () async {
        try {
          alertDecisions = await _settingsService.loadAlertDecisions();
        } catch (caught) {
          error ??= 'โหลดการตัดสินใจแจ้งเตือนไม่สำเร็จ: $caught';
        }
      }(),
    ]);
    try {
      await _ensureActiveSavedSheetPerAccount();
    } catch (caught) {
      error ??= 'ปรับข้อมูลแหล่งชีตเดิมไม่สำเร็จ: $caught';
    }
    await auth.initialize(webClientId: settings.googleWebClientId);
    _observedAccountId = auth.account?.id;
    auth.addListener(_onAuthChanged);
    await _loadIdentityContextForCurrentAccount(auth.account?.id);
    initialized = true;
    notifyListeners();
  }

  Future<bool> _loadShiftTemplatesForCurrentIdentity() async {
    final generation = ++_shiftTemplateLoadGeneration;
    final accountId = auth.account?.id;
    final configuredRepository = _shiftTemplateRepository;
    if (configuredRepository == null) {
      _shiftTemplates = const [];
      if (_parser is ShiftParser) _parser = ShiftParser();
      return true;
    }

    final useGuestRepository =
        accountId == null &&
        configuredRepository is BackendShiftTemplateRepository;
    final repository = useGuestRepository
        ? _guestShiftTemplateRepository ?? configuredRepository
        : configuredRepository;
    try {
      var result = await repository.findAll(activeOnly: false);
      var seedSucceeded = true;
      if (result case Success<List<ShiftTemplate>>(value: final templates)
          when templates.isEmpty &&
              repository is SharedPreferencesShiftTemplateRepository) {
        // Seed starter templates only into an empty local namespace. A saved
        // guest/account template set is never overwritten by import-time load.
        for (final template in defaultShiftTemplates) {
          final savedResult = await repository.save(template);
          if (savedResult case Failure<ShiftTemplate>()) {
            seedSucceeded = false;
            error ??=
                'เตรียมรูปแบบเวรในอุปกรณ์ไม่สำเร็จ: ${savedResult.message}';
            break;
          }
        }
        result = await repository.findAll(activeOnly: false);
      }

      // Account changes while a local read is in flight must not leak one
      // namespace's template set into the other namespace.
      if (generation != _shiftTemplateLoadGeneration ||
          auth.account?.id != accountId) {
        return false;
      }
      switch (result) {
        case Success<List<ShiftTemplate>>(value: final templates):
          _shiftTemplates = List.unmodifiable(templates);
          if (_parser is ShiftParser) {
            _parser = ShiftParser(shiftTemplates: _shiftTemplates);
          }
          notifyListeners();
          return seedSucceeded;
        case Failure<List<ShiftTemplate>>():
          _shiftTemplates = const [];
          error ??= 'โหลดรูปแบบเวรไม่สำเร็จ: ${result.message}';
          if (_parser is ShiftParser) _parser = ShiftParser();
          notifyListeners();
          return false;
      }
    } catch (caught) {
      if (generation == _shiftTemplateLoadGeneration &&
          auth.account?.id == accountId) {
        _shiftTemplates = const [];
        if (_parser is ShiftParser) _parser = ShiftParser();
        error ??= 'โหลดรูปแบบเวรไม่สำเร็จ: $caught';
      }
      return false;
    }
  }

  Future<void> signIn() => auth.signIn();

  Future<void> authorizeReadAccess() async {
    await _run('ขอสิทธิ์อ่าน Google Sheets, Drive และ Calendar', () async {
      await auth.requestReadAccess();
      await _loadIdentityContextForCurrentAccount(auth.account?.id);
      if (!_scheduleContextReady) {
        throw StateError(
          'ยังไม่สามารถยืนยัน Schedule ของบัญชีปัจจุบันได้; '
          'ไม่เปิดให้เขียนหรือนำเข้าจนกว่าโหลดข้อมูลสำเร็จ',
        );
      }
      status = 'อนุญาตสิทธิ์อ่าน Google Sheets, Drive และ Calendar สำเร็จ';
      await _addAudit('auth.read', status!, true);
    });
  }

  /// Retries the current identity's Templates + Schedule read without
  /// requesting Google scopes again. This is safe after a transient API error.
  Future<void> retryIdentityContextLoad() async {
    await _loadIdentityContextForCurrentAccount(auth.account?.id);
    if (!_scheduleContextReady) {
      throw StateError(
        'ยังโหลดข้อมูลของบัญชีปัจจุบันไม่สำเร็จ กรุณาตรวจการเชื่อมต่อแล้วลองใหม่',
      );
    }
  }

  Future<void> signOut() async {
    _timelineLoadGeneration++;
    timelineLoading = false;
    _revisionTimelines = const {};
    _revisionDocuments = const [];
    _loadedRevisionCount = 0;
    _loadedTimelineScope = null;
    timelineWarning = null;
    await auth.signOut();
    _autoRefreshTimer?.cancel();
    _replaceLegacyShifts(const [], persist: false);
    _shiftTransactions = const [];
    alerts = [];
    calendarPeriods = [];
    existingKeys = {};
    sheetTitles = [];
    _allMonthlyRoster = const MonthlyRosterParseReport(
      sections: [],
      warnings: [],
    );
    monthlyRoster = const MonthlyRosterParseReport(sections: [], warnings: []);
    recentOwnedSheets = [];
    localSourceLabel = null;
    _shiftOverrides.clear();
    recentSheetHistoryLoaded = false;
    lastRefresh = null;
    await _loadIdentityContextForCurrentAccount(auth.account?.id);
    status = 'ออกจากระบบ Google แล้ว; ตารางส่วนตัวที่เก็บในอุปกรณ์ยังใช้งานได้';
    notifyListeners();
  }

  Future<void> configureGoogleWebClientId(String value) async {
    final clientId = value.trim();
    if (!auth.validateWebClientId(clientId)) {
      throw const FormatException(
        'รูปแบบ Google Web OAuth Client ID ไม่ถูกต้อง',
      );
    }
    settings = settings.copyWith(googleWebClientId: clientId);
    await _settingsService.save(settings);
    await auth.configureWebClientId(clientId);
    status = 'ตั้งค่า Google OAuth สำหรับ Web สำเร็จ';
    await _addAudit('auth.configure', status!, true);
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    final periodChanged = !listEquals(
      next.effectivePeriods,
      settings.effectivePeriods,
    );
    if (periodChanged) {
      _pendingCalendarWorkflow?.dispose();
      _pendingCalendarWorkflow = null;
      calendarPeriods = [];
      existingKeys = {};
      // A month change invalidates any previously customized date range.
      // Recompute it from the selected periods instead of retaining a stale
      // range that could silently point at a different month.
      syncRangeStart = null;
      syncRangeEnd = null;
      _syncRangeCustomized = false;
    }
    settings = next;
    await _settingsService.save(next);
    if (periodChanged) {
      monthlyRoster = _filterMonthlyReportToSelectedPeriods(_allMonthlyRoster);
      _setDefaultSyncDateRange(_loadedRosterShifts);
      if (_loadedRosterShifts.isNotEmpty) {
        final selectedShifts = _filterToSyncDateRange(_loadedRosterShifts);
        _replaceLegacyShifts(
          _alertService.addOffDutyPeriods(
            _applyReferenceRelationships(selectedShifts),
          ),
        );
      }
      _rebuildAlerts();
    }
    _scheduleAutoRefresh();
    notifyListeners();
  }

  Future<void> updateSyncDateRange(DateTime start, DateTime end) async {
    final normalizedStart = DateTime(start.year, start.month, start.day);
    final normalizedEnd = DateTime(end.year, end.month, end.day);
    if (normalizedEnd.isBefore(normalizedStart)) {
      throw const FormatException('วันสิ้นสุดต้องไม่อยู่ก่อนวันเริ่มต้น');
    }
    syncRangeStart = normalizedStart;
    syncRangeEnd = normalizedEnd;
    _syncRangeCustomized = true;
    _pendingCalendarWorkflow?.dispose();
    _pendingCalendarWorkflow = null;
    calendarPeriods = [];
    existingKeys = {};
    _replaceLegacyShifts(
      _filterToSyncDateRange(
        _alertService.addOffDutyPeriods(
          _applyReferenceRelationships(
            _filterToSyncDateRange(_loadedRosterShifts),
          ),
        ),
      ),
    );
    _rebuildAlerts();
    status =
        'กำหนดช่วงซิงก์ ${_dateLabel(normalizedStart)}–'
        '${_dateLabel(normalizedEnd)} แล้ว';
    notifyListeners();
  }

  Iterable<ToolDefinition> get pinnedTools =>
      toolCatalog.where((tool) => pinnedToolIds.contains(tool.id));

  List<SavedSheet> get savedSheetsForCurrentAccount {
    final accountId = auth.account?.id;
    if (accountId == null) return const [];
    return savedSheets
        .where((sheet) => sheet.ownerAccountId == accountId)
        .toList()
      ..sort((left, right) {
        if (left.isActive != right.isActive) return left.isActive ? -1 : 1;
        return right.savedAt.compareTo(left.savedAt);
      });
  }

  /// Only an explicitly selected source is used for roster import/sync.
  /// Saved sources are not automatically substituted when selection is empty.
  SavedSheet? get currentSourceSheet =>
      savedSheetsForCurrentAccount.where((sheet) => sheet.isActive).firstOrNull;

  String get currentSourceUrl => currentSourceSheet?.url ?? '';

  bool get hasSelectedSourceSheet => currentSourceSheet != null;
  bool get hasRosterSource =>
      currentSourceSheet != null || localSourceLabel != null;

  String get selectedSourceSheetTitle =>
      localSourceLabel ??
      currentSourceSheet?.displayTitle ??
      'ยังไม่ได้เลือกแหล่งข้อมูลเวร';

  bool isToolPinned(String id) => pinnedToolIds.contains(id);

  Future<void> toggleToolPinned(ToolDefinition tool) async {
    if (pinnedToolIds.contains(tool.id)) {
      pinnedToolIds = {...pinnedToolIds}..remove(tool.id);
      status = 'นำ ${tool.name} ออกจากแถบแล้ว';
    } else {
      pinnedToolIds = {...pinnedToolIds, tool.id};
      status = 'ติดตั้ง ${tool.name} ในแถบแล้ว';
    }
    await _settingsService.savePinnedToolIds(pinnedToolIds);
    notifyListeners();
  }

  Future<void> openTool(ToolDefinition tool) async {
    final opened = await launchUrl(
      tool.uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
    if (!opened) throw StateError('ไม่สามารถเปิด ${tool.name} ได้');
    status = 'เปิด ${tool.name} แล้ว';
    notifyListeners();
  }

  Future<void> saveCurrentSheet() async {
    final sourceUrl = currentSourceUrl;
    if (sourceUrl.isEmpty) {
      throw StateError('กรุณาเลือกไฟล์ Google Sheets หลักในหน้าแรกก่อน');
    }
    await selectSourceForCurrentAccount(sourceUrl);
  }

  Future<void> clearRosterSourceSelection() async {
    _timelineLoadGeneration++;
    timelineLoading = false;
    await _run('ยกเลิกการเลือกตารางเวร', () async {
      final accountId = auth.account?.id;
      if (accountId != null) {
        savedSheets = [
          for (final sheet in savedSheets)
            if (sheet.ownerAccountId != accountId)
              sheet
            else
              sheet.copyWith(isActive: false),
        ];
        await _settingsService.saveSavedSheets(savedSheets);
      }

      localSourceLabel = null;
      _autoRefreshTimer?.cancel();
      _replaceLegacyShifts(const [], persist: false);
      alerts = [];
      calendarPeriods = [];
      existingKeys = {};
      sheetTitles = [];
      monthlyRoster = const MonthlyRosterParseReport(
        sections: [],
        warnings: [],
      );
      monthlyRosterConversion = const MonthlyRosterConversionReport(
        shifts: [],
        unconvertedAssignments: [],
      );
      _loadedRosterShifts = [];
      _currentAllRosterShifts = [];
      _referenceAllRosterShifts = [];
      _revisionTimelines = const {};
      _revisionDocuments = const [];
      _loadedRevisionCount = 0;
      timelineWarning = null;
      _resetSyncRange();
      status = 'ยกเลิกการเลือกตารางแล้ว; ไฟล์ต้นฉบับยังอยู่ใน Google Sheets';
      await _addAudit(
        'sheet.source.clear',
        'ยกเลิกการเลือกแหล่งข้อมูลเวรสำหรับบัญชีปัจจุบัน; ไม่ได้ลบไฟล์ต้นฉบับ',
        true,
      );
    });
  }

  Future<void> findAvailableSourceSheets({
    OwnedSheetOrder order = OwnedSheetOrder.recentlyModified,
  }) async {
    if (!auth.isSignedIn) {
      throw StateError('กรุณาเข้าสู่ระบบ Google ก่อนเลือกไฟล์');
    }

    await _run('กำลังค้นหา Google Sheets จาก Google Drive', () async {
      final client = await auth.clientFor(GoogleScopes.driveFileDiscovery);
      try {
        recentOwnedSheets = await _ownershipService.listOwnedSpreadsheets(
          client,
          limit: 1000,
          order: order,
        );
        recentSheetHistoryLoaded = true;
        status = recentOwnedSheets.isEmpty
            ? 'ไม่พบ Google Sheets ที่บัญชีนี้เข้าถึงได้'
            : 'พบ Google Sheets ${recentOwnedSheets.length} ไฟล์';
        await _addAudit(
          'drive.sheet_picker.read',
          'อ่านรายการ Google Sheets แบบอ่านอย่างเดียว พบ '
              '${recentOwnedSheets.length} ไฟล์; ไม่บันทึกชื่อไฟล์ใน Audit log',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<void> findRecentSourceSheets() => findAvailableSourceSheets();

  Future<void> selectRecentSourceSheet(RecentOwnedSheet sheet) async {
    await selectRecentSourceSheets([sheet]);
  }

  Future<void> selectRecentSourceSheets(
    List<RecentOwnedSheet> selectedSheets,
  ) async {
    final account = auth.account;
    if (account == null) throw StateError('กรุณาล็อกอิน Google ก่อน');

    final uniqueSheets = <String, RecentOwnedSheet>{
      for (final sheet in selectedSheets) sheet.id: sheet,
    }.values.toList(growable: false);

    if (uniqueSheets.isEmpty) return;

    await _run('ตรวจและเพิ่ม Google Sheets ที่เลือก', () async {
      final client = await auth.clientFor([
        ...GoogleScopes.spreadsheetRead,
        ...GoogleScopes.driveFileDiscovery,
      ]);

      try {
        var addedCount = 0;
        final shouldActivateFirst = currentSourceSheet == null;
        final firstSelectedId = uniqueSheets.first.id;

        // Keep an existing explicit selection when adding more files.
        // If no source is active yet, use the first file the user selected.
        for (final selected in uniqueSheets.reversed) {
          await _ownershipService.requireOwnedSpreadsheet(client, selected.id);
          final reference = await _sheetsService.describeSpreadsheet(
            client,
            selected.url,
          );
          await _saveSheetReference(
            account.id,
            reference,
            setActive: shouldActivateFirst && selected.id == firstSelectedId,
          );
          addedCount++;
        }
        _resetSyncRange();

        status = addedCount == 1
            ? 'เพิ่ม Google Sheets 1 ไฟล์แล้ว'
            : 'เพิ่ม Google Sheets $addedCount ไฟล์แล้ว';
        await _addAudit(
          'sheet.source.add_many',
          'ตรวจสิทธิ์และบันทึก Google Sheets $addedCount ไฟล์ไว้เฉพาะในเครื่อง',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<void> selectSourceForCurrentAccount(String sourceUrl) async {
    _timelineLoadGeneration++;
    timelineLoading = false;
    final account = auth.account;
    if (account == null) throw StateError('กรุณาล็อกอิน Google ก่อน');
    final normalizedUrl = sourceUrl.trim();
    final spreadsheetId = _sheetsService.parseSpreadsheetId(normalizedUrl);
    await _run('ตรวจและเลือกไฟล์ชีตหลักของบัญชีนี้', () async {
      final client = await auth.clientFor([
        ...GoogleScopes.spreadsheetRead,
        ...GoogleScopes.driveFileDiscovery,
      ]);
      try {
        await _ownershipService.requireOwnedSpreadsheet(client, spreadsheetId);
        final reference = await _sheetsService.describeSpreadsheet(
          client,
          normalizedUrl,
        );
        final saved = await _saveSheetReference(account.id, reference);
        _resetSyncRange();
        _allMonthlyRoster = const MonthlyRosterParseReport(
          sections: [],
          warnings: [],
        );
        monthlyRoster = const MonthlyRosterParseReport(
          sections: [],
          warnings: [],
        );
        _replaceLegacyShifts(const [], persist: false);
        localSourceLabel = null;
        status = 'เลือก “${saved.displayTitle}” เป็นไฟล์หลักของบัญชีนี้แล้ว';
        await _addAudit(
          'sheet.source.select',
          'ตรวจสิทธิ์เข้าถึงและบันทึก “${saved.displayTitle}” '
              'ไว้เฉพาะในเครื่อง',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<void> activateSavedSheet(SavedSheet sheet) async {
    _requireSheetOwner(sheet);
    await selectSourceForCurrentAccount(sheet.url);
  }

  Future<void> openSavedSheet(SavedSheet sheet) async {
    _requireSheetOwner(sheet);
    await _run('เปิดชีตที่บันทึก', () async {
      final opened = await launchUrl(
        Uri.parse(sheet.url),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (!opened) throw StateError('ไม่สามารถเปิดลิงก์ Google Sheets ได้');
      status = 'เปิด “${sheet.displayTitle}” แล้ว';
      await _addAudit(
        'sheet.reference.open',
        'เปิดชีตที่บันทึก “${sheet.displayTitle}”',
        true,
      );
    });
  }

  Future<void> deleteSavedSheet(SavedSheet sheet) async {
    _requireSheetOwner(sheet);
    if (currentSourceSheet?.key == sheet.key) {
      _timelineLoadGeneration++;
      timelineLoading = false;
    }
    await _run('ลบชีตออกจากรายการบันทึก', () async {
      final wasCurrent = currentSourceSheet?.key == sheet.key;
      savedSheets.removeWhere(
        (item) =>
            item.ownerAccountId == sheet.ownerAccountId &&
            item.key == sheet.key,
      );
      await _settingsService.saveSavedSheets(savedSheets);
      if (wasCurrent) {
        _replaceLegacyShifts(const [], persist: false);
        alerts = [];
        calendarPeriods = [];
        existingKeys = {};
        sheetTitles = [];
        _allMonthlyRoster = const MonthlyRosterParseReport(
          sections: [],
          warnings: [],
        );
        monthlyRoster = const MonthlyRosterParseReport(
          sections: [],
          warnings: [],
        );
        _loadedRosterShifts = [];
        _resetSyncRange();
        _autoRefreshTimer?.cancel();
      }
      status = 'ลบ “${sheet.displayTitle}” ออกจากรายการแล้ว';
      await _addAudit(
        'sheet.reference.delete',
        'ลบ “${sheet.displayTitle}” ออกจากรายการในเครื่อง; ไม่ได้ลบไฟล์ Google Sheets',
        true,
      );
    });
  }

  /// Explicitly reloads the selected Google Sheet and its historical Drive
  /// revisions for Timeline. This operation is read-only and must never trigger
  /// automatic writes to Google Calendar.
  Future<void> syncHistoricalTimeline() async {
    if (busy) throw StateError('กำลังทำงานอื่นอยู่ กรุณารอสักครู่');
    if (!auth.isSignedIn) throw StateError('กรุณาเข้าสู่ระบบ Google ก่อน');
    if (!hasSelectedSourceSheet) {
      throw StateError(
        'กรุณาเลือก Google Sheets ที่ต้องการซิงค์ Timeline ก่อน',
      );
    }

    await loadRoster(
      allowAutomaticCalendarSync: false,
      refreshHistoricalTimeline: true,
    );
    if (error != null) return;

    final warning = timelineWarning;
    status = warning == null
        ? 'อ่านตารางเวรแล้ว; กำลังซิงค์ Timeline ย้อนหลังเบื้องหลัง'
        : 'อ่านตารางเวรแล้ว; Timeline ย้อนหลังมีข้อจำกัด: $warning';
    await _addAudit('sheet.timeline.sync.started', status!, true);
    notifyListeners();
  }

  Future<void> loadRoster({
    bool background = false,
    bool allowAutomaticCalendarSync = true,
    bool refreshHistoricalTimeline = false,
  }) async {
    final previousTimelineWasLoading = timelineLoading;
    final timelineGeneration = ++_timelineLoadGeneration;
    timelineLoading = false;
    if (previousTimelineWasLoading) {
      // Invalidate the old generation before a roster refresh can overlap it.
      // Its persisted archive remains intact; the user can explicitly resume
      // the history load after the current roster read has completed.
      _revisionTimelines = const {};
      _revisionDocuments = const [];
      _loadedRevisionCount = 0;
      timelineWarning =
          'การโหลด Timeline ก่อนหน้าถูกพักไว้; กดซิงค์ Timeline ย้อนหลังเพื่อทำต่อ';
    }
    dynamic pendingTimelineSnapshots;
    String? pendingTimelineSpreadsheetId;
    String? pendingTimelineAccountId;
    String? pendingTimelineScope;
    await _run('อ่านตารางเวร', () async {
      final sourceUrl = localSourceLabel == null ? currentSourceUrl : '';
      if (sourceUrl.isEmpty) {
        throw StateError(
          'กรุณาวางลิงก์และเลือกไฟล์ Google Sheets หลักของบัญชีนี้ก่อน',
        );
      }
      final searchNames = rosterSearchNames;
      if (searchNames.isEmpty) {
        throw const FormatException(
          'กรุณากรอกชื่อที่ต้องค้นหา หรือตรวจชื่อโปรไฟล์ Google',
        );
      }
      final client = await auth.clientFor([
        ...GoogleScopes.spreadsheetRead,
        ...GoogleScopes.driveFileDiscovery,
        GoogleScopes.driveReadOnly,
      ], promptIfNecessary: !background);
      try {
        final spreadsheetId = _sheetsService.parseSpreadsheetId(sourceUrl);
        await _ownershipService.requireOwnedSpreadsheet(client, spreadsheetId);
        final snapshots = await _sheetsService.readAll(client, sourceUrl);
        final legacyParsed = _parseRosterSnapshots(
          snapshots,
          searchNames: searchNames,
        );
        // Keep the complete parsed roster in memory. Month selection is
        // applied as a separate filter so changing months never reuses a
        // parser result that was already truncated to the previous month.
        final parsedMonthlyAll = _parseMonthlyRosterSnapshots(
          snapshots,
          spreadsheetId: spreadsheetId,
          applyPeriodFilter: false,
        );
        final monthlyConversion = const MonthlyRosterShiftAdapter()
            .parseForWorkersWithDiagnostics(
              parsedMonthlyAll,
              targetNames: searchNames,
              shiftTemplates: _shiftTemplates.isEmpty
                  ? defaultShiftTemplates
                  : _shiftTemplates,
            );
        monthlyRosterConversion = MonthlyRosterConversionReport(
          shifts: List.unmodifiable(
            monthlyConversion.shifts.map(_applyShiftOverride),
          ),
          unconvertedAssignments: monthlyConversion.unconvertedAssignments,
          blockingDateAnomalies: monthlyConversion.blockingDateAnomalies,
        );
        final monthlyParsed = monthlyRosterConversion.shifts;
        // Analyze both readers together; monthly-only candidates are retained
        // for review and are not synced until the normal sync confirmation flow.
        final smartAnalysis = const SmartRosterAnalyzeGenerator().analyze(
          legacyShifts: legacyParsed,
          monthlyShifts: monthlyParsed,
        );
        final recoveredMonthlyCount = smartAnalysis.recoveredCount;
        final parsed = smartAnalysis.mergedShifts;
        final usedMonthlyFallback =
            legacyParsed.isEmpty && monthlyParsed.isNotEmpty;
        final monthlyReportSource = parsedMonthlyAll.sections.isEmpty
            ? MonthlyRosterParseReport.fromShifts(parsed)
            : parsedMonthlyAll;
        _allMonthlyRoster = monthlyReportSource;
        monthlyRoster = _filterMonthlyReportToSelectedPeriods(
          _allMonthlyRoster,
        );
        _loadedRosterShifts = parsed;
        if (recoveredMonthlyCount > 0) {
          status =
              'ตัวอ่านรายเดือนช่วยเพิ่มเวรที่ตัวอ่านเดิมไม่พบ '
              '$recoveredMonthlyCount รายการ';
        }
        _setDefaultSyncDateRange(parsed);
        final rangedParsed = _filterToSyncDateRange(parsed);
        _currentAllRosterShifts = _parseAllRosterSnapshots(
          snapshots,
          fallback: rangedParsed,
        );
        _currentAllRosterShifts = _filterToSyncDateRange(
          _currentAllRosterShifts,
        );
        final accountId = auth.account?.id.trim();
        final timelineScope = '${accountId ?? ''}|$spreadsheetId';
        if (_loadedTimelineScope != timelineScope) {
          // Historical ownership chains belong to one account + source sheet.
          // Never let a previous scope annotate the newly selected roster.
          _revisionTimelines = const {};
          _revisionDocuments = const [];
          _loadedRevisionCount = 0;
          _loadedTimelineScope = timelineScope;
          timelineWarning =
              'ประวัติ Timeline ของชีตนี้ยังไม่ได้โหลด; กด “ซิงค์ Timeline ย้อนหลัง” เมื่อต้องการ';
        }
        pendingTimelineSnapshots = snapshots;
        pendingTimelineSpreadsheetId = spreadsheetId;
        pendingTimelineAccountId = accountId;
        pendingTimelineScope = timelineScope;
        final periods = _periodsForShifts(rangedParsed);
        _replaceLegacyShifts(
          _alertService.addOffDutyPeriods(
            _applyReferenceRelationships(rangedParsed),
          ),
        );
        localSourceLabel = null;
        sheetTitles = snapshots.map((sheet) => sheet.title).toList();
        existingKeys = {};
        calendarPeriods = [];
        _rebuildAlerts(applyDecisions: true);
        lastRefresh = DateTime.now();
        final offCount = shifts.where((shift) => shift.isOffDuty).length;
        final colorCount = rangedParsed
            .where((shift) => shift.sourceColorValue != null)
            .length;
        status =
            'พบเวรของ ${searchNames.first} ${rangedParsed.length} รายการ '
            'จาก ${periods.length} เดือน • '
            '${syncRangeStart == null || syncRangeEnd == null ? '' : 'ช่วง ${_dateLabel(syncRangeStart!)}–${_dateLabel(syncRangeEnd!)} • '}'
            'อ่านสีจากไฟล์หลัก $colorCount รายการ • '
            '${_loadedRevisionCount > 0 ? 'ใช้ Timeline ย้อนหลังที่โหลดไว้แล้ว' : 'Timeline ย้อนหลังโหลดเมื่อผู้ใช้สั่งเท่านั้น'}'
            '${timelineWarning == null ? '' : ' • $timelineWarning'} • '
            'สร้าง OFF $offCount รายการ • รอตัดสินใจ $pendingAlertCount รายการ';
        await _addAudit(
          'sheet.read',
          'อ่าน ${snapshots.length} แท็บ ${periods.length} เดือน '
              'พบ ${rangedParsed.length} เวรในช่วงที่กำหนด '
              '${usedMonthlyFallback ? 'ใช้ตัวแปลงตารางรายเดือนสำรอง ' : ''}'
              'ไม่ได้ดึงประวัติ Timeline ย้อนหลังอัตโนมัติ; ผู้ใช้สั่งโหลดได้จากปุ่ม Timeline '
              'อ่านสีจากไฟล์หลัก $colorCount รายการ และสร้าง OFF '
              '$offCount รายการ; ไม่มีการแก้ไขชีต',
          true,
        );
      } finally {
        client.close();
      }
    });
    if (refreshHistoricalTimeline &&
        pendingTimelineSnapshots != null &&
        pendingTimelineSpreadsheetId != null &&
        pendingTimelineScope != null) {
      timelineLoading = true;
      timelineWarning = 'กำลังโหลด Timeline ย้อนหลังเบื้องหลัง';
      notifyListeners();
      unawaited(
        _loadTimelineInBackground(
          snapshots: pendingTimelineSnapshots,
          spreadsheetId: pendingTimelineSpreadsheetId!,
          accountId: pendingTimelineAccountId,
          timelineScope: pendingTimelineScope!,
          background: background,
          refreshHistoricalTimeline: true,
          generation: timelineGeneration,
        ),
      );
    }
    _scheduleAutoRefresh();
    // A roster read must never write to Google Calendar. Keep compatibility
    // with legacy autoSync settings, but require the normal preview and the
    // explicit confirmation dialog for every Calendar mutation.
    if (allowAutomaticCalendarSync && settings.autoSync && auth.isSignedIn) {
      final message = pendingAlertCount > 0
          ? 'ข้ามการซิงก์อัตโนมัติเนื่องจากมีแจ้งเตือนค้าง $pendingAlertCount รายการ'
          : 'ยังไม่เขียน Google Calendar อัตโนมัติ; กรุณาตรวจตัวอย่างและยืนยันการซิงก์ด้วยตนเอง';
      await _addAudit('auto.sync.requires_confirmation', message, true);
    }
  }

  Future<void> _loadTimelineInBackground({
    required dynamic snapshots,
    required String spreadsheetId,
    required String? accountId,
    required String timelineScope,
    required bool background,
    required bool refreshHistoricalTimeline,
    required int generation,
  }) async {
    if (generation != _timelineLoadGeneration || !auth.isSignedIn) return;
    GoogleApiClient? client;
    try {
      client = await auth.clientFor([
        ...GoogleScopes.spreadsheetRead,
        ...GoogleScopes.driveFileDiscovery,
        GoogleScopes.driveReadOnly,
      ], promptIfNecessary: false);
      if (generation != _timelineLoadGeneration) return;
      final currentRevision = RosterRevisionDocument(
        revisionId: 'current',
        modifiedAt: DateTime.now(),
        snapshots: snapshots,
      );
      final timelineGenerator = RosterTimelineGenerator(
        shiftTemplates: _shiftTemplates.isEmpty
            ? defaultShiftTemplates
            : _shiftTemplates,
      );
      void appendTimelineGenerationWarnings(Iterable<String> source) {
        final messages = source.toList(growable: false);
        if (messages.isEmpty) return;
        final shown = messages.take(4).join('；');
        final more = messages.length > 4
            ? ' และอีก ${messages.length - 4} รายการ'
            : '';
        final warning = 'Timeline มีข้อมูลบางส่วนที่ถูกข้าม: $shown$more';
        timelineWarning = timelineWarning == null
            ? warning
            : '$timelineWarning; $warning';
      }

      if (background &&
          _loadedRevisionCount > 0 &&
          _loadedTimelineScope == timelineScope) {
        timelineWarning =
            'ใช้ประวัติ Timeline จากการอ่านล่าสุด; '
            'กดอ่านใหม่เพื่อโหลด revision ล่าสุดจาก Drive';
      } else {
        if (generation == _timelineLoadGeneration) timelineWarning = null;
        try {
          final skippedArchiveRevisionIds = <String>{};
          final skippedDriveRevisionIds = <String>{};
          final legacyAccountId = auth.account?.email.trim();
          const archive = TimelineArchiveService();
          var archivedRevisions = <RosterRevisionDocument>[];

          // Render the durable local archive first. A temporary Drive or
          // network failure must not hide history already saved on this device.
          if (accountId != null && accountId.isNotEmpty) {
            try {
              archivedRevisions = await archive.readRevisionsWithLegacyAccountScope(
                accountId: accountId,
                legacyAccountId: legacyAccountId,
                fileId: spreadsheetId,
                onRevisionSkipped: (revisionId, error) {
                  skippedArchiveRevisionIds.add(revisionId);
                },
                onMigrationError: (migrationError) {
                  final message =
                      'ย้ายคลัง Timeline จากอีเมลไปยังรหัสบัญชี Google ไม่สำเร็จ: '
                      '$migrationError';
                  if (generation == _timelineLoadGeneration)
                    timelineWarning = message;
                  unawaited(
                    _addAudit(
                      'sheet.timeline.archive.migration.failed',
                      message,
                      false,
                    ),
                  );
                },
              );
            } on Object catch (archiveReadError) {
              final archiveWarning =
                  'อ่านคลัง Timeline ในเครื่องไม่สำเร็จ: $archiveReadError';
              if (generation == _timelineLoadGeneration)
                timelineWarning = archiveWarning;
              await _addAudit(
                'sheet.timeline.archive.read.failed',
                archiveWarning,
                false,
              );
            }
          } else {
            if (generation == _timelineLoadGeneration) {
              timelineWarning =
                  'ไม่พบอีเมลบัญชี Google จึงไม่สามารถแยกคลัง Timeline ตามบัญชีได้';
            }
          }
          skippedArchiveRevisionIds.removeAll(
            archivedRevisions.map((revision) => revision.revisionId),
          );

          try {
            if (generation != _timelineLoadGeneration) return;
            final knownRevisionIds = archivedRevisions
                .map((revision) => revision.revisionId)
                .toSet();
            // Bootstrap an empty local archive once so historical Timeline
            // remains available on first use. Routine reads with an existing
            // archive avoid Drive revision exports; explicit refresh still
            // checks Drive for revisions added since the last archive.
            final shouldRefreshDriveHistory =
                refreshHistoricalTimeline ||
                archivedRevisions.isEmpty ||
                skippedArchiveRevisionIds.isNotEmpty;
            final missingRevisions = shouldRefreshDriveHistory
                ? await const RosterRevisionService().readHistoryTransient(
                    client,
                    spreadsheetId,
                    knownRevisionIds: knownRevisionIds,
                    onRevisionSkipped: (revisionId, error) {
                      skippedDriveRevisionIds.add(revisionId);
                    },
                  )
                : <RosterRevisionDocument>[];

            if (generation != _timelineLoadGeneration) return;
            final recoveredRevisionIds = missingRevisions
                .map((revision) => revision.revisionId)
                .toSet();
            final unresolvedRevisionIds = <String>{
              ...skippedArchiveRevisionIds.difference(recoveredRevisionIds),
              ...skippedDriveRevisionIds,
            };

            // Persist each downloaded revision before adding it to the
            // in-memory timeline. If a write fails, the local archive remains
            // valid and the warning makes the incomplete refresh visible.
            if (accountId != null && accountId.isNotEmpty) {
              for (final revision in missingRevisions) {
                await archive.putRevision(
                  accountId: accountId,
                  fileId: spreadsheetId,
                  document: revision,
                );
              }
            }

            final mergedRevisions =
                <String, RosterRevisionDocument>{
                  for (final revision in archivedRevisions)
                    revision.revisionId: revision,
                  for (final revision in missingRevisions)
                    revision.revisionId: revision,
                }.values.toList()..sort(
                  (left, right) => left.modifiedAt.compareTo(right.modifiedAt),
                );

            if (generation != _timelineLoadGeneration) return;
            _revisionDocuments = List.unmodifiable(mergedRevisions);
            _loadedRevisionCount = mergedRevisions.length + 1;
            final generatedTimeline = await timelineGenerator
                .generateFromDocumentsWithDiagnosticsAsync([
                  ...mergedRevisions,
                  currentRevision,
                ]);
            if (generation != _timelineLoadGeneration) return;
            _revisionTimelines = generatedTimeline.timelines;
            _loadedTimelineScope = timelineScope;
            if (mergedRevisions.isEmpty) {
              timelineWarning = shouldRefreshDriveHistory
                  ? 'ไม่พบประวัติ revision ที่อ่านได้ จึงแสดงเฉพาะรายชื่อเวรปัจจุบัน'
                  : 'ใช้คลัง Timeline ในเครื่อง; กด “ซิงค์ Timeline ย้อนหลัง” เพื่อตรวจ revision ใหม่จาก Drive';
            }
            appendTimelineGenerationWarnings(generatedTimeline.warnings);
            if (unresolvedRevisionIds.isNotEmpty) {
              final skippedIds = unresolvedRevisionIds.toList()..sort();
              final shownIds = skippedIds.take(5).join(', ');
              final more = skippedIds.length > 5
                  ? ' และอีก ${skippedIds.length - 5} รายการ'
                  : '';
              final skippedWarning =
                  'อ่าน revision ไม่สำเร็จ ${skippedIds.length} รายการ '
                  '($shownIds$more); Timeline อาจไม่ครบ';
              timelineWarning = timelineWarning == null
                  ? skippedWarning
                  : '$timelineWarning; $skippedWarning';
            }
          } on Object catch (historyError) {
            if (generation != _timelineLoadGeneration) return;
            _loadedRevisionCount = archivedRevisions.length + 1;
            final fallbackTimeline = await timelineGenerator
                .generateFromDocumentsWithDiagnosticsAsync([
                  ...archivedRevisions,
                  currentRevision,
                ]);
            if (generation != _timelineLoadGeneration) return;
            _revisionTimelines = fallbackTimeline.timelines;
            appendTimelineGenerationWarnings(fallbackTimeline.warnings);
            _loadedTimelineScope = timelineScope;
            final fallbackWarning = archivedRevisions.isEmpty
                ? 'อ่านประวัติ Timeline จาก Drive ไม่สำเร็จและไม่มีคลังในเครื่อง: $historyError'
                : 'Drive ยังอ่านประวัติใหม่ไม่ได้ จึงใช้ Timeline ที่บันทึกในเครื่อง '
                      '(${archivedRevisions.length} revision): $historyError';
            timelineWarning = timelineWarning == null
                ? fallbackWarning
                : '$timelineWarning; $fallbackWarning';
            await _addAudit(
              'sheet.timeline.drive.failed',
              fallbackWarning,
              false,
            );
          }
        } on Object catch (caught, stackTrace) {
          if (generation != _timelineLoadGeneration) return;
          _loadedRevisionCount = 1;
          final currentTimeline = await timelineGenerator
              .generateFromDocumentsWithDiagnosticsAsync([currentRevision]);
          if (generation != _timelineLoadGeneration) return;
          _revisionTimelines = currentTimeline.timelines;
          _loadedTimelineScope = timelineScope;
          timelineWarning =
              'อ่านประวัติ Timeline จาก Google Drive ไม่สำเร็จ: $caught';
          appendTimelineGenerationWarnings(currentTimeline.warnings);
          await _addAudit('sheet.timeline.failed', timelineWarning!, false);
          debugPrintStack(
            label: 'Could not load Google Sheets revision timeline',
            stackTrace: stackTrace,
          );
        }
      }

      if (generation == _timelineLoadGeneration) {
        if (_loadedRosterShifts.isNotEmpty) {
          final visibleShifts = _filterToSyncDateRange(_loadedRosterShifts);
          _replaceLegacyShifts(
            _alertService.addOffDutyPeriods(
              _applyReferenceRelationships(visibleShifts),
            ),
            persist: false,
          );
        }
        timelineLoading = false;
        notifyListeners();
      }
    } catch (caught, stackTrace) {
      if (generation == _timelineLoadGeneration) {
        timelineWarning = 'อ่านประวัติ Timeline เบื้องหลังไม่สำเร็จ: $caught';
        timelineLoading = false;
        _loadedRevisionCount = 1;
        _revisionTimelines = const {};
        _revisionDocuments = const [];
        await _addAudit(
          'sheet.timeline.background.failed',
          timelineWarning!,
          false,
        );
        notifyListeners();
      }
      debugPrintStack(
        label: 'Background roster Timeline load failed',
        stackTrace: stackTrace,
      );
    } finally {
      client?.close();
    }
  }

  Future<void> importLocalRosterFile({bool personalRoster = false}) async {
    if (_scheduleContextLoading || !_scheduleContextReady) {
      throw StateError(
        'ข้อมูลของบัญชีปัจจุบันยังโหลดไม่ครบหรือไม่พร้อม กรุณาแก้ปัญหาแล้วลองนำเข้าใหม่',
      );
    }
    final importContextGeneration = _scheduleContextLoadGeneration;
    final importAccountId = auth.account?.id;
    await _run('เลือกและอ่านไฟล์ตารางเวรในเครื่อง', () async {
      final document = await _localFileService.pickAndRead();
      if (importContextGeneration != _scheduleContextLoadGeneration ||
          auth.account?.id != importAccountId ||
          _scheduleContextLoading ||
          !_scheduleContextReady) {
        status =
            'บัญชีเปลี่ยนระหว่างเลือกไฟล์; ยกเลิกการนำเข้าเพื่อป้องกันการบันทึกข้ามบัญชี';
        return;
      }
      if (document == null) {
        status = 'ยกเลิกการเลือกไฟล์';
        return;
      }

      // ignore: avoid_print
      print(
        'SNAP>>> ${document.snapshots.map((s) => '${s.title}:${s.rows.length}').join(' ; ')}',
      );
      final parsedMonthlyAll = _parseMonthlyRosterSnapshots(
        document.snapshots,
        spreadsheetId: 'local-${document.extension}',
        applyPeriodFilter: false,
      );
      // ignore: avoid_print
      print(
        'SEC>>> ${parsedMonthlyAll.sections.map((s) => '${s.assignments.firstOrNull?.sheetTitle}|${s.title}|${s.assignments.length}').join(' ; ')}',
      );
      // Personal mode represents one source owner by explicit user choice;
      // it must not borrow a signed-in profile name or call a parser that
      // requires an employee-name row. Group mode can use configured names.
      final configuredSearchNames = personalRoster
          ? settings.targetName.trim().isEmpty
                ? const <String>[]
                : [settings.targetName.trim()]
          : rosterSearchNames;
      // Discover legacy-only tabs as well as monthly Grid regions. Some
      // legacy readers expose checkmark cells as assigned names, so remove
      // assignment markers before they participate in identity resolution
      // or conversion.
      final allWorkerParsed =
          _parseAllRosterSnapshots(document.snapshots, fallback: const [])
              .where((shift) => !_isRosterAssignmentMarker(shift.assignedName))
              .toList(growable: false);
      // A remembered target is only a candidate filter. A stale group name
      // must not prevent an explicitly personal, no-name Grid from importing;
      // the resolver below will ignore it when no source identity matches.
      final configuredLegacyParsed = configuredSearchNames.isEmpty
          ? const <Shift>[]
          : _parseRosterSnapshots(
                  document.snapshots,
                  searchNames: configuredSearchNames,
                )
                .where(
                  (shift) => !_isRosterAssignmentMarker(shift.assignedName),
                )
                .toList(growable: false);
      final observedWorkerNamesByKey = <String, String>{};
      for (final worker in [
        ...allWorkerParsed.map((shift) => shift.assignedName),
        ...configuredLegacyParsed.map((shift) => shift.assignedName),
        ...parsedMonthlyAll.sections
            .expand((section) => section.assignments)
            .map((assignment) => assignment.workerName),
      ]) {
        if (_isRosterAssignmentMarker(worker)) continue;
        final normalizedWorker = _compactRosterWorkerName(worker);
        if (normalizedWorker.isNotEmpty) {
          observedWorkerNamesByKey.putIfAbsent(
            normalizedWorker,
            () => worker.trim(),
          );
        }
      }
      final observedWorkerNames = observedWorkerNamesByKey.values.toList(
        growable: false,
      );
      final normalizedConfiguredNames = configuredSearchNames
          .map(_compactRosterWorkerName)
          .where((name) => name.isNotEmpty)
          .toList(growable: false);
      final hasConfiguredSourceMatch = observedWorkerNames.any((worker) {
        final normalizedWorker = _compactRosterWorkerName(worker);
        return normalizedConfiguredNames.any(
          (target) =>
              normalizedWorker == target || normalizedWorker.contains(target),
        );
      });
      final configuredNamesForResolution =
          personalRoster &&
              (observedWorkerNames.isEmpty ||
                  (observedWorkerNames.length == 1 &&
                      !hasConfiguredSourceMatch))
          ? const <String>[]
          : configuredSearchNames;
      final targetResolution = const RosterImportTargetResolver().resolve(
        configuredTargetNames: configuredNamesForResolution,
        observedWorkerNames: observedWorkerNames,
      );

      final needsTargetSelection =
          !targetResolution.hasTarget &&
          (!personalRoster ||
              targetResolution.requiresSelection ||
              targetResolution.configuredTargetNotFound);
      if (needsTargetSelection) {
        final reviewReport = parsedMonthlyAll.sections.isEmpty
            ? MonthlyRosterParseReport.fromShifts([
                ...allWorkerParsed,
                ...configuredLegacyParsed,
              ])
            : parsedMonthlyAll;
        _allMonthlyRoster = reviewReport;
        monthlyRoster = _filterMonthlyReportToSelectedPeriods(reviewReport);
        monthlyRosterConversion = MonthlyRosterConversionReport(
          shifts: const [],
          unconvertedAssignments: [
            for (final section in reviewReport.sections)
              if (!section.hasBlockingDateAnomalies) ...section.assignments,
          ],
          blockingDateAnomalies: reviewReport.blockingDateAnomalies,
        );
        sheetTitles = document.snapshots.map((sheet) => sheet.title).toList();
        lastRefresh = DateTime.now();
        status = targetResolution.requiresSelection
            ? personalRoster
                  ? 'ไฟล์นี้มีหลายคน กรุณาระบุชื่อเต็มของคนที่ต้องการในช่องชื่อก่อนนำเข้าตารางส่วนตัว; ยังไม่มีการเขียนทับตาราง'
                  : 'อ่านไฟล์แล้วพบรายชื่อหลายคน กรุณากรอกชื่อเต็มที่ตรงกับตาราง แล้วนำเข้าอีกครั้ง (ไม่ต้องลงชื่อ Google); ยังไม่ได้เขียนทับตารางปัจจุบัน'
            : targetResolution.configuredTargetNotFound
            ? 'ไม่พบชื่อที่ระบุในไฟล์ กรุณาตรวจชื่อหรือเลือกชื่อเต็มที่ตรงกับต้นฉบับ; ยังไม่ได้เขียนทับตารางปัจจุบัน'
            : 'ไม่พบชื่อบุคลากรในไฟล์ หากเป็นตารางส่วนตัวให้เลือก “นำเข้าตารางส่วนตัว”; หากเป็นตารางกลุ่มให้กรอกชื่อผู้ปฏิบัติงานก่อน (ไม่ต้องลงชื่อ Google)';
        await _addAudit(
          'local_file.review_required',
          'สแกนไฟล์ในเครื่องแล้ว แต่ยังไม่เลือกเจ้าของรายการ; '
              'ไม่เปลี่ยน Schedule ปัจจุบันและไม่บันทึกชื่อหรือเนื้อหาไฟล์',
          true,
        );
        return;
      }

      final personalDisplayName = personalRoster
          ? targetResolution.targetNames.length == 1
                ? targetResolution.targetNames.single
                : auth.isSignedIn &&
                      auth.account?.displayName?.trim().isNotEmpty == true
                ? auth.account!.displayName!.trim()
                : 'ส่วนตัว'
          : settings.targetName.trim().isNotEmpty
          ? settings.targetName.trim()
          : auth.isSignedIn &&
                auth.account?.displayName?.trim().isNotEmpty == true
          ? auth.account!.displayName!.trim()
          : 'ส่วนตัว';
      final searchNames = targetResolution.targetNames;
      // A sole worker can be inferred from the monthly scan even when the
      // legacy reader only supports parsing one configured person. Re-run
      // that reader with the resolved source identity so legacy-only tabs in
      // a mixed-format workbook are not discarded.
      // A personal Grid can legitimately have no employee-name row; in
      // that layout the monthly adapter is authoritative. Calling the legacy
      // target-name parser with a shift label such as "GEN" would incorrectly
      // treat the shift label as a person and throw "กรุณาระบุชื่อผู้ปฏิบัติงาน".
      final resolvedLegacyParsed =
          searchNames.isEmpty || configuredLegacyParsed.isNotEmpty
          ? configuredLegacyParsed
          : _parseRosterSnapshots(document.snapshots, searchNames: searchNames);
      List<Shift> legacyCandidates;
      if (resolvedLegacyParsed.isNotEmpty) {
        legacyCandidates = resolvedLegacyParsed;
      } else if (searchNames.isNotEmpty) {
        final normalizedTargets = searchNames
            .map(_compactRosterWorkerName)
            .where((value) => value.isNotEmpty)
            .toList(growable: false);
        legacyCandidates = allWorkerParsed
            .where((shift) {
              final worker = _compactRosterWorkerName(shift.assignedName);
              return worker.isNotEmpty &&
                  normalizedTargets.any(worker.contains);
            })
            .toList(growable: false);
      } else {
        legacyCandidates = allWorkerParsed;
      }
      if (personalRoster && searchNames.isNotEmpty) {
        // The legacy parser's configured-name API may use substring matching.
        // Once the resolver has selected a source identity, only exact
        // normalized identities may be relabeled as the personal owner.
        final exactTargetKeys = searchNames
            .map(_compactRosterWorkerName)
            .where((value) => value.isNotEmpty)
            .toSet();
        legacyCandidates = legacyCandidates
            .where(
              (shift) => exactTargetKeys.contains(
                _compactRosterWorkerName(shift.assignedName),
              ),
            )
            .toList(growable: false);
      }

      final List<Shift> legacyParsed = personalRoster
          ? legacyCandidates
                .map(
                  (shift) => shift.copyWith(assignedName: personalDisplayName),
                )
                .toList(growable: false)
          : legacyCandidates;

      final personalSourceHasMultipleWorkers =
          personalRoster && targetResolution.availableNames.length > 1;
      final monthlyConversion = const MonthlyRosterShiftAdapter()
          .parseForWorkersWithDiagnostics(
            parsedMonthlyAll,
            targetNames: personalRoster
                ? personalSourceHasMultipleWorkers
                      ? searchNames
                      : const []
                : searchNames,
            shiftTemplates: _shiftTemplates.isEmpty
                ? defaultShiftTemplates
                : _shiftTemplates,
            includeAllAssignments:
                personalRoster && !personalSourceHasMultipleWorkers,
            personalDisplayName:
                personalRoster && !personalSourceHasMultipleWorkers
                ? personalDisplayName
                : null,
            exactTargetMatch:
                personalSourceHasMultipleWorkers ||
                (!personalRoster && searchNames.isNotEmpty),
          );
      monthlyRosterConversion = MonthlyRosterConversionReport(
        shifts: List.unmodifiable(
          monthlyConversion.shifts.map((shift) {
            final withOverrides = _applyShiftOverride(shift);
            return personalRoster
                ? withOverrides.copyWith(assignedName: personalDisplayName)
                : withOverrides;
          }),
        ),
        unconvertedAssignments: monthlyConversion.unconvertedAssignments,
        blockingDateAnomalies: monthlyConversion.blockingDateAnomalies,
      );
      final monthlyParsed = monthlyRosterConversion.shifts;
      // The monthly reader and legacy reader can cover different tabs or
      // regions. Merge both and deduplicate only identical source identities;
      // never drop legacy-only tabs because one monthly section was found.
      final smartAnalysis = const SmartRosterAnalyzeGenerator().analyze(
        legacyShifts: legacyParsed,
        monthlyShifts: monthlyParsed,
      );
      final parsed = smartAnalysis.mergedShifts;
      if (personalRoster && parsed.isEmpty) {
        // Keep the parser diagnostics visible for reviewer correction, but
        // never persist an empty personal Schedule just because a monthly
        // section was detected without an active shift-template mapping.
        _allMonthlyRoster = parsedMonthlyAll;
        monthlyRoster = _filterMonthlyReportToSelectedPeriods(
          _allMonthlyRoster,
        );
        sheetTitles = document.snapshots
            .map((sheet) => sheet.title)
            .toList(growable: false);
        localSourceLabel = 'ไฟล์ .${document.extension} (ยังไม่ได้บันทึกตาราง)';
        status =
            'ยังไม่พบรายการเวรที่แปลงเป็นตารางส่วนตัวได้ กรุณาตรวจหัววันที่/หัวเวร การกำหนดแม่แบบ และไฟล์ต้นฉบับ; ตารางเดิมยังคงอยู่';
        await _addAudit(
          'local_file.personal_review_required',
          'ไฟล์ตารางส่วนตัวไม่มีรายการที่แปลงได้; ไม่เปลี่ยน Schedule ปัจจุบัน',
          true,
        );
        return;
      }
      final monthlyReportSource = parsedMonthlyAll.sections.isEmpty
          ? MonthlyRosterParseReport.fromShifts(parsed)
          : parsedMonthlyAll;
      _allMonthlyRoster = monthlyReportSource;
      monthlyRoster = _filterMonthlyReportToSelectedPeriods(_allMonthlyRoster);
      _loadedRosterShifts = parsed;
      _syncRangeCustomized = false;
      _setDefaultSyncDateRange(parsed);
      final rangedParsed = _filterToSyncDateRange(parsed);
      _currentAllRosterShifts = personalRoster
          ? rangedParsed
          : _parseAllRosterSnapshots(
              document.snapshots,
              fallback: rangedParsed,
            );
      _currentAllRosterShifts = _filterToSyncDateRange(_currentAllRosterShifts);
      _revisionTimelines = const {};
      _revisionDocuments = const [];
      _loadedRevisionCount = 0;
      timelineWarning = null;
      if (importContextGeneration != _scheduleContextLoadGeneration ||
          auth.account?.id != importAccountId ||
          _scheduleContextLoading ||
          !_scheduleContextReady) {
        status =
            'บัญชีเปลี่ยนระหว่างวิเคราะห์ไฟล์; ยกเลิกการบันทึกเพื่อป้องกันการเขียนข้ามบัญชี';
        return;
      }
      _replaceLegacyShifts(
        _alertService.addOffDutyPeriods(
          _applyReferenceRelationships(rangedParsed),
        ),
      );
      sheetTitles = document.snapshots.map((sheet) => sheet.title).toList();
      localSourceLabel = personalRoster
          ? 'ตารางส่วนตัวจากไฟล์ .${document.extension}'
          : 'ไฟล์ .${document.extension} ในเครื่อง';
      existingKeys = {};
      calendarPeriods = [];
      _autoRefreshTimer?.cancel();
      _rebuildAlerts(applyDecisions: true);
      lastRefresh = DateTime.now();
      status = personalRoster
          ? 'นำเข้าตารางส่วนตัวจากไฟล์ .${document.extension} จำนวน '
                '${document.snapshots.length} แท็บ พบ ${rangedParsed.length} เวร; '
                'ไม่ต้องลงชื่อ Google และไฟล์ไม่ถูกอัปโหลด'
          : 'อ่านไฟล์ .${document.extension} ${document.snapshots.length} แท็บ '
                'พบ ${rangedParsed.length} เวรที่ตรงกับชื่อที่เลือก; '
                'ไฟล์ไม่ถูกอัปโหลด';
      await _addAudit(
        personalRoster ? 'local_file.personal_import' : 'local_file.read',
        personalRoster
            ? 'นำเข้าตารางส่วนตัวจากไฟล์ .${document.extension} พบ '
                  '${rangedParsed.length} เวร; '
                  'ไม่บันทึกชื่อหรือเนื้อหาไฟล์ใน Audit log'
            : 'อ่านไฟล์ .${document.extension} พบ ${rangedParsed.length} '
                  'เวรสำหรับชื่อที่เลือก; '
                  'ไม่บันทึกชื่อหรือเนื้อหาไฟล์ใน Audit log',
        true,
      );
    });
  }

  String _compactRosterWorkerName(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();

  bool _isRosterAssignmentMarker(String value) {
    // Excel/Office commonly appends U+FE0F to emoji-style checkmarks.
    final normalized = value.trim().replaceAll(RegExp(r'[\uFE0E\uFE0F]'), '');
    return const {
      '✓',
      '✔',
      '☑',
      '☒',
      '✅',
      '✕',
      '✖',
      '×',
      'x',
      'X',
    }.contains(normalized);
  }

  Future<void> loadMonthlyRoster() async {
    final sourceUrl = currentSourceUrl;
    if (sourceUrl.isEmpty) {
      throw StateError('กรุณาเลือก Google Sheets ก่อนอ่านตารางรายเดือน');
    }
    await _run('อ่านตารางเวรรายเดือน', () async {
      final client = await auth.clientFor([
        ...GoogleScopes.spreadsheetRead,
        ...GoogleScopes.driveFileDiscovery,
      ]);
      try {
        final spreadsheetId = _sheetsService.parseSpreadsheetId(sourceUrl);
        await _ownershipService.requireOwnedSpreadsheet(client, spreadsheetId);
        final snapshots = await _sheetsService.readAll(client, sourceUrl);
        final parsedMonthly = _parseMonthlyRosterSnapshots(
          snapshots,
          spreadsheetId: spreadsheetId,
          applyPeriodFilter: false,
        );
        if (parsedMonthly.sections.isEmpty) {
          final recovered = MonthlyRosterParseReport.fromShifts(
            _parseAllRosterSnapshots(snapshots, fallback: const []),
          );
          _allMonthlyRoster = MonthlyRosterParseReport(
            sections: recovered.sections,
            warnings: [...parsedMonthly.warnings, ...recovered.warnings],
            sourceSheetCount: parsedMonthly.sourceSheetCount,
            sheetSummaries: parsedMonthly.sheetSummaries,
          );
        } else {
          _allMonthlyRoster = parsedMonthly;
        }
        monthlyRoster = _filterMonthlyReportToSelectedPeriods(
          _allMonthlyRoster,
        );
        sheetTitles = snapshots.map((sheet) => sheet.title).toList();
        localSourceLabel = null;
        lastRefresh = DateTime.now();
        final emptySheetCount = monthlyRoster.sheetSummaries
            .where((sheet) => sheet.blockCount == 0)
            .length;
        status =
            'สแกน ${monthlyRoster.sourceSheetCount} แท็บ • '
            'พบ ${monthlyRoster.sections.length} บล็อก '
            '${monthlyRoster.assignments.length} ช่อง • '
            'แท็บไม่พบบล็อก $emptySheetCount';
        await _addAudit(
          'monthly_roster.sheet.read',
          'อ่านตารางรายเดือนจาก Google Sheets แบบ read-only '
              '${monthlyRoster.sections.length} บล็อก',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<void> importLocalMonthlyRosterFile({
    bool personalRoster = false,
  }) async {
    if (_scheduleContextLoading || !_scheduleContextReady) {
      throw StateError(
        'ข้อมูลของบัญชีปัจจุบันยังโหลดไม่ครบหรือไม่พร้อม กรุณาแก้ปัญหาแล้วลองนำเข้าใหม่',
      );
    }
    final importContextGeneration = _scheduleContextLoadGeneration;
    final importAccountId = auth.account?.id;
    await _run('นำเข้าไฟล์ตารางเวรรายเดือน', () async {
      final document = await _localFileService.pickAndRead();
      if (importContextGeneration != _scheduleContextLoadGeneration ||
          auth.account?.id != importAccountId ||
          _scheduleContextLoading ||
          !_scheduleContextReady) {
        status =
            'บัญชีเปลี่ยนระหว่างเลือกไฟล์; ยกเลิกการอ่านเพื่อป้องกันการผสมข้อมูลข้ามบัญชี';
        return;
      }
      if (document == null) {
        status = 'ยกเลิกการเลือกไฟล์';
        return;
      }
      final parsedMonthly = _parseMonthlyRosterSnapshots(
        document.snapshots,
        spreadsheetId: 'local-monthly-${document.extension}',
        applyPeriodFilter: false,
      );
      final allWorkerParsed =
          _parseAllRosterSnapshots(document.snapshots, fallback: const [])
              .where((shift) => !_isRosterAssignmentMarker(shift.assignedName))
              .toList(growable: false);
      final observedWorkerNamesByKey = <String, String>{};
      for (final worker in [
        ...allWorkerParsed.map((shift) => shift.assignedName),
        ...parsedMonthly.sections
            .expand((section) => section.assignments)
            .map((assignment) => assignment.workerName),
      ]) {
        if (_isRosterAssignmentMarker(worker)) continue;
        final normalizedWorker = _compactRosterWorkerName(worker);
        if (normalizedWorker.isNotEmpty) {
          observedWorkerNamesByKey.putIfAbsent(
            normalizedWorker,
            () => worker.trim(),
          );
        }
      }
      final observedWorkerNames = observedWorkerNamesByKey.values.toList(
        growable: false,
      );
      final configuredTargetNames = rosterSearchNames;
      final normalizedConfiguredNames = configuredTargetNames
          .map(_compactRosterWorkerName)
          .where((name) => name.isNotEmpty)
          .toList(growable: false);
      final hasConfiguredSourceMatch = observedWorkerNames.any((worker) {
        final normalizedWorker = _compactRosterWorkerName(worker);
        return normalizedConfiguredNames.any(
          (target) =>
              normalizedWorker == target || normalizedWorker.contains(target),
        );
      });
      final targetNamesForResolution =
          personalRoster &&
              (observedWorkerNames.isEmpty ||
                  (observedWorkerNames.length == 1 &&
                      !hasConfiguredSourceMatch))
          ? const <String>[]
          : configuredTargetNames;
      final targetResolution = const RosterImportTargetResolver().resolve(
        configuredTargetNames: targetNamesForResolution,
        observedWorkerNames: observedWorkerNames,
      );
      final personalDisplayName = personalRoster
          ? targetResolution.targetNames.length == 1
                ? targetResolution.targetNames.single
                : auth.isSignedIn &&
                      auth.account?.displayName?.trim().isNotEmpty == true
                ? auth.account!.displayName!.trim()
                : 'ส่วนตัว'
          : settings.targetName.trim().isNotEmpty
          ? settings.targetName.trim()
          : auth.isSignedIn &&
                auth.account?.displayName?.trim().isNotEmpty == true
          ? auth.account!.displayName!.trim()
          : 'ส่วนตัว';
      final targetNames = targetResolution.targetNames;
      final List<Shift> legacyParsed = personalRoster
          ? allWorkerParsed
                .map(
                  (shift) => shift.copyWith(assignedName: personalDisplayName),
                )
                .toList(growable: false)
          : targetNames.isEmpty
          ? allWorkerParsed
          : _parseRosterSnapshots(document.snapshots, searchNames: targetNames);
      final monthlyParsed = const MonthlyRosterShiftAdapter()
          .parseForWorkers(
            parsedMonthly,
            targetNames: personalRoster ? const [] : targetNames,
            includeAllAssignments: personalRoster,
            personalDisplayName: personalRoster ? personalDisplayName : null,
          )
          .map(_applyShiftOverride)
          .toList(growable: false);
      final smartAnalysis = const SmartRosterAnalyzeGenerator().analyze(
        legacyShifts: legacyParsed,
        monthlyShifts: monthlyParsed,
      );
      if (parsedMonthly.sections.isEmpty) {
        final recovered = MonthlyRosterParseReport.fromShifts(
          smartAnalysis.mergedShifts,
        );
        _allMonthlyRoster = MonthlyRosterParseReport(
          sections: recovered.sections,
          warnings: [...parsedMonthly.warnings, ...recovered.warnings],
          sourceSheetCount: parsedMonthly.sourceSheetCount,
          sheetSummaries: parsedMonthly.sheetSummaries,
        );
      } else {
        _allMonthlyRoster = parsedMonthly;
      }
      monthlyRoster = _filterMonthlyReportToSelectedPeriods(_allMonthlyRoster);
      sheetTitles = document.snapshots.map((sheet) => sheet.title).toList();
      localSourceLabel = personalRoster
          ? 'ตารางส่วนตัวจากไฟล์ .${document.extension}'
          : 'ไฟล์ .${document.extension} ในเครื่อง';
      lastRefresh = DateTime.now();
      final emptySheetCount = monthlyRoster.sheetSummaries
          .where((sheet) => sheet.blockCount == 0)
          .length;
      final statusSummary =
          'สแกน ${monthlyRoster.sourceSheetCount} แท็บ • '
          'พบ ${monthlyRoster.sections.length} บล็อก '
          '${monthlyRoster.assignments.length} ช่อง • '
          'แท็บไม่พบบล็อก $emptySheetCount • '
          'ตัวอ่านอัจฉริยะกู้คืนเพิ่ม ${smartAnalysis.recoveredCount} เวร';
      status = personalRoster
          ? '$statusSummary • ตารางส่วนตัวจากไฟล์ในเครื่อง; ไม่ต้องลงชื่อ Google และไม่มีการอัปโหลด'
          : '$statusSummary • ไฟล์ไม่ถูกอัปโหลด';
      await _addAudit(
        personalRoster
            ? 'monthly_roster.local.personal_read'
            : 'monthly_roster.local.read',
        personalRoster
            ? 'อ่านตารางส่วนตัวจากไฟล์ในหน่วยความจำ; '
                  'ไม่บันทึกชื่อไฟล์หรือเนื้อหาใน Audit log'
            : 'อ่านไฟล์ตารางรายเดือนในหน่วยความจำ; '
                  'ไม่บันทึกชื่อไฟล์หรือเนื้อหาใน Audit log',
        true,
      );
    });
  }

  MonthlyRosterParseReport _parseMonthlyRosterSnapshots(
    List<SheetSnapshot> snapshots, {
    required String spreadsheetId,
    bool applyPeriodFilter = true,
  }) {
    final report = const MonthlyRosterWorkbookScanner().scan(
      snapshots: snapshots,
      spreadsheetId: spreadsheetId,
      spreadsheetTitle: selectedSourceSheetTitle,
      timeZone: 'Asia/Bangkok',
    );
    return !applyPeriodFilter || settings.effectivePeriods.isEmpty
        ? report
        : _filterMonthlyReportToSelectedPeriods(report);
  }

  MonthlyRosterParseReport _filterMonthlyReportToSelectedPeriods(
    MonthlyRosterParseReport report,
  ) {
    if (settings.effectivePeriods.isEmpty) return report;
    return report.filtered(
      includesDate: (date) => settings.includesPeriod(date.year, date.month),
    );
  }

  Future<void> attachLocalReferenceFile() async {
    final searchNames = rosterSearchNames;
    if (searchNames.isEmpty) {
      throw const FormatException(
        'กรุณากรอกชื่อที่ต้องค้นหา หรือล็อกอินเพื่อใช้ชื่อโปรไฟล์ Google',
      );
    }
    if (shifts.isEmpty) {
      throw StateError('กรุณาอ่านไฟล์หลักที่จะซิงก์ก่อนแนบไฟล์ต้นฉบับ');
    }
    await _run('แนบไฟล์ต้นฉบับเพื่อเปรียบเทียบ', () async {
      final document = await _localFileService.pickAndRead();
      if (document == null) {
        status = 'ยกเลิกการแนบไฟล์ต้นฉบับ';
        return;
      }
      localReferenceShifts = _parseRosterSnapshots(
        document.snapshots,
        searchNames: searchNames,
      );
      _referenceAllRosterShifts = _parseAllRosterSnapshots(
        document.snapshots,
        fallback: localReferenceShifts,
      );
      localReferenceLabel =
          'ไฟล์ต้นฉบับ .${document.extension} • '
          '${document.snapshots.length} แท็บ';
      final primary = shifts
          .where((shift) => !shift.generated)
          .map((shift) => shift.copyWith(clearRelationshipComment: true))
          .toList(growable: false);
      _replaceLegacyShifts(
        _alertService.addOffDutyPeriods(_applyReferenceRelationships(primary)),
      );
      final comparison = localReferenceComparison!;
      status =
          'แนบไฟล์ต้นฉบับแล้ว • ตรงกัน ${comparison.matched} • '
          'เปลี่ยน ${comparison.changed} • '
          'ขาดจากไฟล์ซิงก์ ${comparison.missingFromSync} • '
          'มีเฉพาะไฟล์ซิงก์ ${comparison.onlyInSync} • '
          'รับ/แทนเวร $localReceivedShiftCount • '
          'ยกเวร $localGivenShiftCount';
      await _addAudit(
        'local_reference.read',
        'อ่านไฟล์ต้นฉบับในหน่วยความจำ '
            '${document.snapshots.length} แท็บ '
            'พบ ${localReferenceShifts.length} เวร; '
            'ไม่อัปโหลดและไม่บันทึกชื่อไฟล์',
        true,
      );
    });
  }

  Future<void> clearLocalReferenceFile() async {
    localReferenceLabel = null;
    localReferenceShifts = [];
    _referenceAllRosterShifts = [];
    final primary = shifts
        .where((shift) => !shift.generated)
        .map((shift) => shift.copyWith(clearRelationshipComment: true))
        .toList(growable: false);
    _replaceLegacyShifts(_alertService.addOffDutyPeriods(primary));
    status = 'ถอดไฟล์ต้นฉบับที่ใช้เปรียบเทียบแล้ว';
    notifyListeners();
    await _addAudit(
      'local_reference.clear',
      'ถอดไฟล์ต้นฉบับออกจากหน่วยความจำ',
      true,
    );
  }

  void refreshNow() {
    if (!busy && auth.isSignedIn) {
      unawaited(loadRoster());
    }
  }

  Future<void> compareCalendar() async {
    if (effectiveShifts.isEmpty) throw StateError('กรุณาอ่านตารางเวรก่อน');
    await _run('เปรียบเทียบ Google Calendar', () async {
      final periods = _activeRosterPeriods();
      final client = await auth.clientFor(GoogleScopes.calendarRead);
      try {
        final snapshot = await _readCalendarPeriods(client, periods);
        existingKeys = snapshot.sourceKeys;
        calendarPeriods = snapshot.busyPeriods;
        _rebuildAlerts();
        final reference = localReferenceComparison;
        status =
            'มีแล้ว $existingCount รายการ • เตรียมเพิ่ม $newCount รายการ • '
            'แจ้งเตือนรอตัดสินใจ $pendingAlertCount รายการ'
            '${reference == null ? '' : ' • ไฟล์ต้นฉบับต่าง ${reference.issueCount} รายการ'}';
        await _addAudit(
          'calendar.compare',
          'ตรวจแบบอ่านอย่างเดียว: มีแล้ว $existingCount, ใหม่ $newCount, '
              'กิจกรรมที่นำมาตรวจชน ${calendarPeriods.length}',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<int> findDuplicateCalendarEvents() async {
    if (!auth.isSignedIn) {
      throw StateError('กรุณาเชื่อมต่อบัญชี Google ก่อนตรวจเวรซ้ำ');
    }
    await _run('ตรวจหาเวรซ้ำใน Google Calendar', () async {
      final client = await auth.clientFor(GoogleScopes.calendarRead);
      try {
        final snapshots = <ManagedCalendarDuplicateEvent>[];
        for (final period in _activeRosterPeriods()) {
          final desired = effectiveShifts
              .where(
                (shift) =>
                    !shift.excluded &&
                    shift.start.year == period.year &&
                    shift.start.month == period.month,
              )
              .toList(growable: false);
          final gateway = _calendarService;
          if (gateway is ConditionalLegacyCalendarGateway) {
            final conditionalGateway =
                gateway as ConditionalLegacyCalendarGateway;
            snapshots.addAll(
              await conditionalGateway.findManagedDuplicateEventSnapshots(
                client,
                year: period.year,
                month: period.month,
                desiredShifts: desired,
              ),
            );
          } else {
            final ids = await gateway.findManagedDuplicateEventIds(
              client,
              year: period.year,
              month: period.month,
              desiredShifts: desired,
            );
            snapshots.addAll(
              ids.map(
                (id) => ManagedCalendarDuplicateEvent(
                  eventId: id,
                  managedKey: '',
                  etag: null,
                ),
              ),
            );
          }
        }
        _duplicateCalendarEventSnapshots = List.unmodifiable(snapshots);
        _duplicateCalendarEventIds = snapshots
            .map((item) => item.eventId)
            .toSet();
        final safeCount = snapshots
            .where((item) => item.canDeleteConditionally)
            .length;
        final blockedCount = snapshots.length - safeCount;
        status = snapshots.isEmpty
            ? 'ไม่พบเวรซ้ำที่สร้างโดย Shift Tools'
            : blockedCount == 0
            ? 'พบเวรซ้ำที่ตรวจ ETag แล้ว $safeCount รายการ'
            : 'พบเวรซ้ำ $safeCount รายการที่มี ETag; อีก $blockedCount รายการต้องตรวจใหม่ก่อนลบ';
        await _addAudit(
          'calendar.duplicate.scan',
          'ตรวจแบบอ่านอย่างเดียว พบเวรซ้ำที่มี metadata ของระบบ '
              '${snapshots.length} รายการ; พร้อมลบแบบมี ETag $safeCount รายการ',
          true,
        );
      } finally {
        client.close();
      }
    });
    return duplicateCalendarEventCount;
  }

  Future<void> deleteDuplicateCalendarEvents() async {
    final snapshots = List<ManagedCalendarDuplicateEvent>.of(
      _duplicateCalendarEventSnapshots,
    );
    if (snapshots.isEmpty) {
      throw StateError('กรุณากดตรวจหาเวรซ้ำก่อนลบ');
    }
    if (snapshots.any(
      (item) => !item.canDeleteConditionally || item.managedKey.isEmpty,
    )) {
      throw StateError(
        'รายการซ้ำบางรายการไม่มี ETag หรือ managed identity กรุณาตรวจใหม่ก่อนลบ',
      );
    }
    final gateway = _calendarService;
    if (gateway is! ConditionalLegacyCalendarGateway) {
      throw StateError('Calendar gateway นี้ไม่รองรับการลบแบบตรวจ ETag');
    }
    final conditionalGateway = gateway as ConditionalLegacyCalendarGateway;
    await _run('ลบเวรซ้ำจาก Google Calendar', () async {
      final client = await auth.clientFor(GoogleScopes.calendarWrite);
      final deletedIds = <String>{};
      final failedIds = <String>[];
      try {
        for (final snapshot in snapshots) {
          try {
            await conditionalGateway.deleteEventConditionally(
              client,
              eventId: snapshot.eventId,
              expectedEtag: snapshot.etag!,
              expectedManagedKey: snapshot.managedKey,
            );
            deletedIds.add(snapshot.eventId);
          } catch (_) {
            failedIds.add(snapshot.eventId);
          }
        }
        _duplicateCalendarEventSnapshots = List.unmodifiable(
          snapshots.where((item) => !deletedIds.contains(item.eventId)),
        );
        _duplicateCalendarEventIds.removeAll(deletedIds);
        if (deletedIds.isNotEmpty) {
          existingKeys = {};
          calendarPeriods = [];
          _rebuildAlerts();
        }
        status = failedIds.isEmpty
            ? 'ลบเวรซ้ำจาก Google Calendar แล้ว ${deletedIds.length} รายการ'
            : 'ลบได้ ${deletedIds.length} รายการ; อีก ${failedIds.length} รายการเปลี่ยนแปลงหรือยืนยัน ETag ไม่ผ่าน กรุณาตรวจใหม่';
        await _addAudit(
          'calendar.duplicate.delete',
          'ผู้ใช้ยืนยันลบเวรซ้ำแบบ If-Match สำเร็จ ${deletedIds.length}; ไม่สำเร็จ ${failedIds.length}',
          failedIds.isEmpty,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<void> syncCalendar({required bool userConfirmed}) async {
    if (!userConfirmed) {
      throw StateError(
        'ต้องยืนยันการซิงก์จากหน้าตรวจตัวอย่างก่อนบันทึก Google Calendar',
      );
    }
    final preparedWorkflow = _pendingCalendarWorkflow;
    if (preparedWorkflow == null) {
      throw StateError('ยังไม่มีแผนซิงก์ที่เตรียมไว้ กรุณาตรวจตัวอย่างก่อน');
    }
    if (shifts.isEmpty) throw StateError('กรุณาอ่านตารางเวรก่อน');
    if (pendingAlertCount > 0) {
      throw StateError(
        'มีแจ้งเตือน $pendingAlertCount รายการที่ยังไม่ได้ตัดสินใจ '
        'กรุณาตรวจแจ้งเตือนก่อนบันทึก Calendar',
      );
    }

    // A preview is an approval of one exact Schedule snapshot. The source can
    // change through imports, edits or transaction projection while the preview
    // is open, so re-read the effective snapshot before any Drive or Calendar
    // write and fail closed if it no longer matches.
    final preparedSchedule = preparedWorkflow.schedule;
    final currentSchedule = _scheduleForActivePeriods();
    if (preparedSchedule == null ||
        const ScheduleJsonCodec().encode(preparedSchedule) !=
            const ScheduleJsonCodec().encode(currentSchedule)) {
      cancelCalendarSyncPreparation();
      throw StateError(
        'ตารางเวรเปลี่ยนหลัง Preview กรุณาตรวจสอบและยืนยัน Preview ใหม่ก่อนซิงก์',
      );
    }

    await _run('สร้างสำเนาและบันทึกปฏิทิน', () async {
      final sourceUrl = localSourceLabel == null ? currentSourceUrl : '';
      if (sourceUrl.isEmpty && localSourceLabel == null) {
        throw StateError('ไม่พบแหล่งข้อมูลเวรของรอบนี้');
      }
      final periods = _activeRosterPeriods();
      final workflow = preparedWorkflow;
      _pendingCalendarWorkflow = null;
      try {
        if (settings.archiveOriginal && sourceUrl.isNotEmpty) {
          final driveClient = await auth.clientFor(GoogleScopes.driveArchive);
          try {
            for (final period in periods) {
              final archive = await _archiveService.copyMonthlyOriginal(
                driveClient,
                sourceFileId: _sheetsService.parseSpreadsheetId(sourceUrl),
                year: period.year,
                month: period.month,
              );
              await _addAudit(
                'drive.copy',
                archive.alreadyExisted
                    ? 'ใช้สำเนาเดิม ${archive.name}; ไม่สร้างซ้ำ'
                    : 'สร้างสำเนาต้นฉบับ ${archive.name}',
                true,
              );
            }
          } finally {
            driveClient.close();
          }
        } else if (settings.archiveOriginal && localSourceLabel != null) {
          await _addAudit(
            'local_file.archive.skip',
            'ไม่อัปโหลดไฟล์ในเครื่องไป Drive อัตโนมัติเพื่อคุ้มครองข้อมูล',
            true,
          );
        }

        await workflow.synchronize();
        final result = workflow.lastResult;
        if (result == null) {
          throw StateError(
            workflow.message ?? 'ซิงก์ Google Calendar ไม่สำเร็จ',
          );
        }
        final inserted = result.historyEntry.inserted;
        final updated = result.historyEntry.updated;
        final deleted = result.historyEntry.deleted;
        status = result.hasFailures
            ? 'ซิงก์ Google Calendar สำเร็จบางส่วน กรุณาตรวจสอบประวัติ'
            : 'ซิงก์ Google Calendar สำเร็จ';
        await _addAudit(
          'calendar.write',
          'เพิ่ม $inserted แก้ไข $updated ลบ $deleted '
              'ล้มเหลว ${result.historyEntry.failed}',
          !result.hasFailures,
        );
      } finally {
        workflow.dispose();
      }
    });
  }

  /// Validates and prepares the canonical diff before the existing UI asks
  /// the user to confirm execution.
  Future<void> prepareCalendarSync() async {
    await _run('ตรวจสอบตารางเวรและเตรียมแผนซิงก์', () async {
      _pendingCalendarWorkflow?.dispose();
      _pendingCalendarWorkflow = null;
      _pendingCalendarWorkflow = await _createPreparedCalendarWorkflow();
      final warnings =
          _pendingCalendarWorkflow!.validationResult?.warnings.length ?? 0;
      final timelineContextNotice =
          _loadedTimelineScope != null && _loadedRevisionCount == 0
          ? 'ยังไม่ได้โหลด Timeline ย้อนหลัง; Preview นี้ใช้ข้อมูลผู้ปฏิบัติงานจากชีตปัจจุบัน'
          : null;
      status = [
        warnings == 0
            ? 'ตรวจสอบแล้ว พร้อมยืนยันการซิงก์'
            : 'ตรวจสอบแล้ว พบคำเตือน $warnings รายการ พร้อมให้ผู้ใช้ยืนยัน',
        ?timelineContextNotice,
      ].join(' • ');
    });
  }

  /// Builds and returns a prepared calendar diff for preview purposes.
  Future<CalendarDiff> previewCalendarDiff() {
    return _run('เตรียมตัวอย่างการซิงก์ปฏิทิน', () async {
      _pendingCalendarWorkflow?.dispose();
      _pendingCalendarWorkflow = null;
      final workflow = await _createPreparedCalendarWorkflow();
      _pendingCalendarWorkflow = workflow;
      final prep = workflow.schedulePreparation;
      if (prep == null) {
        throw StateError('ไม่พบแผนการซิงก์ที่เตรียมไว้');
      }
      return prep.diff;
    });
  }

  Future<ShiftTransactionCalendarSyncPreview>
  previewShiftTransactionCalendarSync(ShiftTransactionSnapshot transaction) {
    return _run('ตรวจสอบตัวอย่าง Calendar สำหรับธุรกรรมเวร', () async {
      if (transaction.status != 'approved') {
        throw StateError('ต้องอนุมัติธุรกรรมก่อนเตรียม Calendar');
      }
      if (transaction.syncStatus == 'pending' ||
          transaction.syncStatus == 'synced') {
        throw StateError('ธุรกรรมนี้กำลังซิงก์หรือซิงก์สำเร็จแล้ว');
      }
      if (shiftTransactionProjectionWarnings.isNotEmpty) {
        throw StateError(
          'มีธุรกรรมที่นำไปใช้กับตารางไม่ได้ กรุณาแก้ไขก่อนซิงก์ Calendar',
        );
      }
      _pendingShiftTransactionCalendarSync?.workflow.dispose();
      _pendingShiftTransactionCalendarSync = null;
      final schedule = _scheduleForActivePeriods();
      final syncTargets = const ShiftTransactionCalendarSyncMapper().mapTargets(
        schedule: schedule,
        transaction: transaction,
      );
      final syncIds = syncTargets
          .map((target) => target.syncId)
          .toList(growable: false);
      final workflow = await _calendarWorkflowControllerFactory();
      try {
        await workflow.prepareSchedule(schedule);
        if (workflow.hasBlockingFailures) {
          throw StateError(
            workflow.validationResult?.errors
                    .map((item) => item.message)
                    .join('\n') ??
                'ตารางเวรไม่ผ่านการตรวจสอบ',
          );
        }
        final preparation = workflow.schedulePreparation;
        if (preparation == null)
          throw StateError('ไม่พบแผน Calendar ที่ผ่านการตรวจสอบ');
        final plannedIds = {
          ...preparation.existingEventIdsBySyncId.keys,
          ...preparation.plan.inserts.map((item) => item.syncId),
          ...preparation.plan.updates.map((item) => item.command.syncId),
        };
        if (syncIds.any((id) => !plannedIds.contains(id))) {
          throw StateError(
            'ไม่พบรายการเวรของธุรกรรมในแผน Calendar ที่เตรียมไว้',
          );
        }
        _pendingShiftTransactionCalendarSync =
            _PendingShiftTransactionCalendarSync(
              transactionId: transaction.id,
              transactionVersion: transaction.version,
              sourceSchedule: canonicalSchedule,
              schedule: schedule,
              workflow: workflow,
              calendarId: preparation.plan.calendarId,
              syncTargets: syncTargets,
            );
        return ShiftTransactionCalendarSyncPreview(
          transactionId: transaction.id,
          transactionVersion: transaction.version,
          insertCount: preparation.diff.toAdd.length,
          updateCount: preparation.diff.toUpdate.length,
          deleteCount: preparation.diff.toDelete.length,
          transferLines: [
            for (final transfer in transaction.transfers)
              '${transfer['shift_code'] ?? 'Shift'} · ${transfer['from_employee_id'] ?? '?'} → ${transfer['to_employee_id'] ?? '?'} · ${transfer['starts_at'] ?? ''} – ${transfer['ends_at'] ?? ''}',
          ],
          insertTitles: [for (final item in preparation.diff.toAdd) item.title],
          updateTitles: [
            for (final item in preparation.diff.toUpdate) item.title,
          ],
          deleteTitles: [
            for (final item in preparation.diff.toDelete) item.title,
          ],
          warnings:
              workflow.validationResult?.warnings
                  .map((item) => item.message)
                  .toList(growable: false) ??
              const <String>[],
        );
      } catch (_) {
        workflow.dispose();
        rethrow;
      }
    });
  }

  Future<ShiftTransactionSnapshot> verifyShiftTransactionCalendarEvents({
    required ShiftTransactionSnapshot transaction,
    required ShiftTransactionApiClient apiClient,
  }) {
    return _run('ตรวจสอบ Google Calendar Event จาก Backend', () async {
      return _verifyShiftTransactionCalendarEvents(
        transaction: transaction,
        apiClient: apiClient,
        promptIfNecessary: true,
      );
    });
  }

  Future<ShiftTransactionSnapshot> _verifyShiftTransactionCalendarEvents({
    required ShiftTransactionSnapshot transaction,
    required ShiftTransactionApiClient apiClient,
    required bool promptIfNecessary,
  }) async {
    final accessToken = await auth.accessTokenFor(
      GoogleScopes.calendarVerification,
      promptIfNecessary: promptIfNecessary,
    );
    final result = await apiClient.verifyCalendarSync(
      transaction.id,
      googleAccessToken: accessToken,
    );
    if (result['verification_status'] != 'verified') {
      throw StateError(
        'Backend ไม่สามารถยืนยัน Google Calendar Event ได้ครบถ้วน',
      );
    }
    final updated = await apiClient.getTransaction(transaction.id);
    _shiftTransactions = List.unmodifiable([
      for (final item in _shiftTransactions)
        if (item.id == updated.id) updated else item,
    ]);
    status = 'Backend อ่าน Google Calendar Event และยืนยันข้อมูลแล้ว';
    notifyListeners();
    return updated;
  }

  Future<ShiftTransactionSnapshot> confirmShiftTransactionCalendarSync({
    required ShiftTransactionSnapshot transaction,
    required ShiftTransactionApiClient apiClient,
    required bool userConfirmed,
  }) {
    return _run('ยืนยันและซิงก์ Calendar สำหรับธุรกรรมเวร', () async {
      if (!userConfirmed)
        throw StateError('ต้องยืนยันจากหน้าตัวอย่างก่อนบันทึก Calendar');
      final pending = _pendingShiftTransactionCalendarSync;
      final currentTransactions = _shiftTransactions.where(
        (item) => item.id == transaction.id,
      );
      if (pending == null ||
          currentTransactions.length != 1 ||
          currentTransactions.single.version != transaction.version ||
          pending.transactionId != transaction.id ||
          pending.transactionVersion != transaction.version ||
          !identical(pending.sourceSchedule, canonicalSchedule)) {
        throw StateError('ตัวอย่างหมดอายุแล้ว กรุณาเตรียม Preview ใหม่');
      }
      final currentTargets = const ShiftTransactionCalendarSyncMapper()
          .mapTargets(
            schedule: _scheduleForActivePeriods(),
            transaction: transaction,
          );
      if (currentTargets.length != pending.syncTargets.length ||
          List.generate(currentTargets.length, (index) {
            final current = currentTargets[index];
            final expected = pending.syncTargets[index];
            return current.transferId != expected.transferId ||
                current.syncId != expected.syncId;
          }).any((changed) => changed)) {
        throw StateError('ตารางเวรเปลี่ยนหลัง Preview กรุณาตรวจสอบใหม่');
      }
      var syncStartAttempted = false;
      var syncCompleted = false;
      ShiftCalendarWorkflowController? verification;
      try {
        syncStartAttempted = true;
        await apiClient.startCalendarSync(
          transaction.id,
          previewConfirmed: true,
        );
        await pending.workflow.synchronize();
        final result = pending.workflow.lastResult;
        if (result == null || result.hasFailures) {
          throw StateError('Calendar ซิงก์ไม่ครบ กรุณาตรวจประวัติและลองใหม่');
        }
        verification = await _calendarWorkflowControllerFactory();
        await verification.prepareSchedule(pending.schedule);
        if (verification.hasBlockingFailures ||
            verification.schedulePreparation == null) {
          throw StateError('อ่านยืนยันรายการ Calendar หลังซิงก์ไม่สำเร็จ');
        }
        final providerIds =
            verification.schedulePreparation!.existingEventIdsBySyncId;
        final writtenIds = {
          for (final operation in result.operations)
            if (operation.success &&
                operation.providerEventId != null &&
                operation.providerEventId!.isNotEmpty)
              operation.referenceId: operation.providerEventId!,
        };
        final eventIds = <String>[];
        final eventMappings = <ShiftTransactionCalendarEventMapping>[];
        for (final target in pending.syncTargets) {
          final readBackId = providerIds[target.syncId];
          final writtenId = writtenIds[target.syncId];
          if (readBackId == null ||
              readBackId.isEmpty ||
              (writtenId != null && writtenId != readBackId)) {
            throw StateError(
              'Calendar read-back ไม่ตรงกับ Event ID ที่ได้จากการเขียน',
            );
          }
          eventIds.add(readBackId);
          eventMappings.add(
            ShiftTransactionCalendarEventMapping(
              transferId: target.transferId,
              syncId: target.syncId,
              provider: 'google',
              calendarId: pending.calendarId,
              eventId: readBackId,
            ),
          );
        }
        if (eventIds.toSet().length != pending.syncTargets.length) {
          throw StateError(
            'Calendar read-back ไม่พบ Event ID ที่ไม่ซ้ำกันครบทุกเวร',
          );
        }
        final updated = await apiClient.completeCalendarSyncWithEvents(
          transaction.id,
          calendarEvents: eventMappings,
        );
        syncCompleted = true;
        _shiftTransactions = List.unmodifiable([
          for (final item in _shiftTransactions)
            if (item.id == updated.id) updated else item,
        ]);
        final verified = await _verifyShiftTransactionCalendarEvents(
          transaction: updated,
          apiClient: apiClient,
          promptIfNecessary: true,
        );
        await _addAudit(
          'shift_transaction.calendar_sync_verified',
          'Backend ยืนยัน Google Calendar Event ${eventIds.length} รายการสำหรับธุรกรรม ${transaction.id}',
          true,
        );
        return verified;
      } catch (error) {
        if (syncStartAttempted && !syncCompleted) {
          try {
            await apiClient.failCalendarSync(
              transaction.id,
              reason: error.toString(),
            );
          } catch (_) {}
        }
        rethrow;
      } finally {
        verification?.dispose();
        pending.workflow.dispose();
        if (identical(_pendingShiftTransactionCalendarSync, pending)) {
          _pendingShiftTransactionCalendarSync = null;
        }
      }
    });
  }

  void cancelShiftTransactionCalendarSyncPreview() {
    _pendingShiftTransactionCalendarSync?.workflow.dispose();
    _pendingShiftTransactionCalendarSync = null;
  }

  /// Prepares a preview for a pre-mapped list of desired calendar event
  /// candidates (used for swap/one-off previews) and returns the computed diff.
  Future<CalendarDiff> previewCandidates(List<CalendarEventCandidate> desired) {
    return _run('เตรียมตัวอย่างรายการปฏิทิน', () async {
      final workflow = await _calendarWorkflowControllerFactory();
      try {
        await workflow.prepareCandidatePreview(
          desired: desired,
          scheduleId: canonicalSchedule.id,
        );
        final preview = workflow.preview;
        if (preview == null) throw StateError('ไม่พบ preview หลังจากเตรียม');
        return preview.diff;
      } finally {
        workflow.dispose();
      }
    });
  }

  /// Executes synchronization for a pre-mapped set of desired candidates.
  Future<void> syncCandidates(List<CalendarEventCandidate> desired) {
    return _run('ซิงก์รายการปฏิทิน', () async {
      final workflow = await _calendarWorkflowControllerFactory();
      try {
        await workflow.prepareCandidatePreview(
          desired: desired,
          scheduleId: canonicalSchedule.id,
        );
        if (workflow.preview == null) {
          throw StateError('ไม่พบแผนการซิงก์สำหรับรายการนี้');
        }
        await workflow.synchronize();
        final result = workflow.lastResult;
        if (result != null) {
          await _addAudit(
            'calendar.sync.candidates',
            'ซิงก์ candidates: เพิ่ม ${result.historyEntry.inserted} แก้ไข ${result.historyEntry.updated} ลบ ${result.historyEntry.deleted}',
            !result.hasFailures,
          );
        }
      } finally {
        workflow.dispose();
      }
    });
  }

  /// Releases an authorized prepared workflow when confirmation is cancelled.
  void cancelCalendarSyncPreparation() {
    _pendingCalendarWorkflow?.dispose();
    _pendingCalendarWorkflow = null;
  }

  Future<ShiftCalendarWorkflowController>
  _createPreparedCalendarWorkflow() async {
    final dateAnomalies = monthlyRoster.blockingDateAnomalies;
    if (dateAnomalies.isNotEmpty) {
      final details = monthlyRoster.sections
          .where((section) => section.hasBlockingDateAnomalies)
          .expand(
            (section) => section.dateAnomalies.map(
              (anomaly) => '${section.title}: ${anomaly.message}',
            ),
          )
          .take(8)
          .join('；');
      throw StateError(
        'พบข้อผิดปกติของแถววันที่ในตารางเวร จึงหยุดก่อนสร้าง Preview และก่อนเชื่อมต่อ Google Calendar '
        'กรุณาตรวจสอบวันที่ซ้ำ วันที่ขาด หรือวันที่เรียงผิดลำดับ: $details',
      );
    }
    final schedule = _scheduleForActivePeriods();
    final assignmentCount = schedule.months.fold<int>(
      0,
      (total, month) =>
          total +
          month.days.fold<int>(
            0,
            (dayTotal, day) => dayTotal + day.assignments.length,
          ),
    );
    if (assignmentCount == 0) {
      final selectedPeriods = _activeRosterPeriods();
      final selectedLabel = selectedPeriods
          .map((period) => '${period.month}/${period.year + 543}')
          .join(', ');
      final parsedCount = _loadedRosterShifts.length;
      final filteredCount = _filterToSyncDateRange(_loadedRosterShifts).length;
      throw StateError(
        'ไม่พบรายการเวรในตารางสำหรับเดือนที่เลือก ($selectedLabel) '
        'จึงยังสร้าง Preview ไม่ได้ '
        '(อ่านเวรต้นทางได้ $parsedCount รายการ; หลังกรองเดือน/ช่วงวันที่เหลือ $filteredCount รายการ; '
        'ช่องตารางรายเดือนที่อ่านได้ ${monthlyRoster.assignments.length}; '
        'ช่องที่ยังแปลงเป็นเวรไม่ได้ ${monthlyRosterConversion.unconvertedAssignments.length}). '
        'ระบบหยุดก่อนอ่านหรือเขียน Google Calendar เพื่อป้องกันการสร้างแผนจากตารางว่าง '
        'กรุณาตรวจปี/เดือนและผลการแปลงตารางเวร',
      );
    }

    final workflow = await _calendarWorkflowControllerFactory();
    try {
      await workflow.prepareSchedule(schedule);
      if (workflow.hasBlockingFailures) {
        throw StateError(
          workflow.validationResult?.errors
                  .map((violation) => violation.message)
                  .join('\n') ??
              'ตารางเวรไม่ผ่านการตรวจสอบ',
        );
      }
      return workflow;
    } catch (_) {
      workflow.dispose();
      rethrow;
    }
  }

  Future<void> createFutureSheet({
    required String templateTitle,
    required String newTitle,
  }) async {
    if (templateTitle.trim().isEmpty || newTitle.trim().isEmpty) {
      throw StateError('กรุณาระบุแท็บต้นแบบและชื่อแท็บใหม่');
    }
    final sourceUrl = currentSourceUrl;
    if (sourceUrl.isEmpty) {
      throw StateError('กรุณาเลือกไฟล์ Google Sheets หลักของบัญชีนี้ก่อน');
    }
    await _run('สร้างชีตเดือนล่วงหน้า', () async {
      final client = await auth.clientFor([
        ...GoogleScopes.spreadsheetWrite,
        ...GoogleScopes.driveFileDiscovery,
      ]);
      try {
        final spreadsheetId = _sheetsService.parseSpreadsheetId(sourceUrl);
        await _ownershipService.requireOwnedSpreadsheet(client, spreadsheetId);
        final created = await _sheetsService.duplicateSheet(
          client,
          sourceUrl: sourceUrl,
          templateTitle: templateTitle.trim(),
          newTitle: newTitle.trim(),
        );
        final createdTitle = created.sheetTitle ?? newTitle.trim();
        if (!sheetTitles.contains(createdTitle)) {
          sheetTitles.add(createdTitle);
        }
        final accountId = auth.account?.id;
        if (accountId != null) {
          await _saveSheetReference(accountId, created);
        }
        status = 'สร้างและบันทึกแท็บ “$createdTitle” สำเร็จ';
        await _addAudit(
          'sheet.create',
          'ทำสำเนาแท็บ “$templateTitle” เป็น “$createdTitle”; ไม่แก้แท็บต้นแบบ',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  void updateShift(int index, {ShiftCategory? category, bool? excluded}) {
    final updatedShifts = shifts.toList();
    final shift = updatedShifts[index];
    updatedShifts[index] = shift.copyWith(
      category: category,
      excluded: excluded,
    );
    if (!shift.generated) {
      _rememberShiftOverride(updatedShifts[index]);
      _replaceLegacyShifts(
        _alertService.addOffDutyPeriods(
          updatedShifts.where((item) => !item.generated).toList(),
        ),
      );
    } else {
      _replaceLegacyShifts(updatedShifts);
    }
    _rebuildAlerts();
    unawaited(
      recordShiftTimelineEvent(
        action: excluded == true || category == ShiftCategory.given
            ? 'SHIFT_CANCELLED'
            : (category == ShiftCategory.majorSwap ||
                  category == ShiftCategory.borrowedPaid ||
                  category == ShiftCategory.borrowedUnpaid)
            ? 'SHIFT_EXCHANGED'
            : 'SHIFT_UPDATED',
        summary: excluded == true || category == ShiftCategory.given
            ? 'ยกเวร'
            : (category == ShiftCategory.majorSwap ||
                  category == ShiftCategory.borrowedPaid ||
                  category == ShiftCategory.borrowedUnpaid)
            ? 'แลกเวร'
            : 'ปรับสถานะเวร',
        details:
            'เวร: ${shift.displayName}\nผู้ปฏิบัติงาน: ${shift.assignedName}\nเวลาเดิม: ${shift.start}–${shift.end}\nประเภทเดิม: ${shift.category.label}\nประเภทใหม่: ${updatedShifts[index].category.label}\nยกเวร: ${excluded == true}',
        shift: shift,
      ).catchError((Object error) {
        status = 'บันทึก Timeline ไม่สำเร็จ: $error';
        notifyListeners();
      }),
    );
    notifyListeners();
  }

  void customizeShift(
    int index, {
    required String title,
    required DateTime start,
    required DateTime end,
    required ShiftCategory category,
    required String colorCommand,
  }) {
    final updatedShifts = shifts.toList();
    final shift = updatedShifts[index];
    if (!end.isAfter(start)) {
      throw const FormatException('เวลาสิ้นสุดต้องอยู่หลังเวลาเริ่ม');
    }
    final color = CalendarColorService.parseCommand(colorCommand);
    final sourceKey =
        _shiftOverrideSourceKeys[shift.sourceKey] ?? shift.sourceKey;
    final updated = shift.copyWith(
      customTitle: title.trim().isEmpty ? shift.displayName : title.trim(),
      start: start,
      end: end,
      category: category,
      generated: false,
      calendarColorId: color?.id,
      clearCalendarColor: color == null,
    );
    updatedShifts[index] = updated;
    _rememberShiftOverride(updated, sourceKey: sourceKey);
    _replaceLegacyShifts(
      _alertService.addOffDutyPeriods(
        updatedShifts.where((item) => !item.generated).toList(),
      ),
    );
    calendarPeriods = [];
    existingKeys = {};
    _rebuildAlerts();
    status = 'ปรับชื่อ เวลา ประเภท และสีของรายการแล้ว';
    unawaited(
      recordShiftTimelineEvent(
        action: 'SHIFT_UPDATED',
        summary: 'แก้ไขรายละเอียดเวร',
        details:
            'เวรเดิม: ${shift.displayName}\nเวรใหม่: ${updated.displayName}\nผู้ปฏิบัติงาน: ${shift.assignedName}\nเวลาเดิม: ${shift.start}–${shift.end}\nเวลาใหม่: ${updated.start}–${updated.end}\nสีใหม่: ${updated.effectiveCalendarColorId}\nประเภทใหม่: ${updated.category.label}',
        shift: shift,
      ).catchError((Object error) {
        status = 'บันทึก Timeline ไม่สำเร็จ: $error';
        notifyListeners();
      }),
    );
    notifyListeners();
  }

  void dismissUnconvertedAssignments(Set<String> sourceKeys) {
    if (sourceKeys.isEmpty) return;
    final report = monthlyRosterConversion;
    monthlyRosterConversion = MonthlyRosterConversionReport(
      shifts: report.shifts,
      unconvertedAssignments: report.unconvertedAssignments
          .where((item) => !sourceKeys.contains(item.sourceIdentityKey))
          .toList(growable: false),
      blockingDateAnomalies: report.blockingDateAnomalies,
    );
    status = 'ลบรายการที่ยังแปลงไม่ได้ ${sourceKeys.length} รายการแล้ว';
    notifyListeners();
  }

  Future<void> convertUnconvertedAssignment(
    MonthlyRosterAssignment assignment, {
    required String title,
    required DateTime start,
    required DateTime end,
    required ShiftCategory category,
    required String colorCommand,
  }) async {
    await addManualShift(
      sourceKind: 'รายการที่ยังแปลงไม่ได้',
      title: title,
      start: start,
      end: end,
      category: category,
      colorCommand: colorCommand,
    );
    dismissUnconvertedAssignments({assignment.sourceIdentityKey});
  }

  Future<void> addManualShift({
    required String sourceKind,
    required String title,
    required DateTime start,
    required DateTime end,
    required ShiftCategory category,
    required String colorCommand,
  }) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw const FormatException('กรุณากรอกชื่อกิจกรรมที่อ่านจากต้นฉบับ');
    }
    if (!end.isAfter(start)) {
      throw const FormatException('เวลาสิ้นสุดต้องอยู่หลังเวลาเริ่ม');
    }
    final searchNames = rosterSearchNames;
    final color = CalendarColorService.parseCommand(colorCommand);
    final code =
        'MANUAL-${start.year}${start.month.toString().padLeft(2, '0')}'
        '${start.day.toString().padLeft(2, '0')}-'
        '${start.hour.toString().padLeft(2, '0')}'
        '${start.minute.toString().padLeft(2, '0')}-${shifts.length + 1}';
    final shift = Shift(
      code: code,
      rowLabel: normalizedTitle,
      assignedName: searchNames.firstOrNull ?? '',
      start: start,
      end: end,
      sheetTitle: 'ต้นฉบับ: $sourceKind',
      cell: 'ผู้ใช้กำหนด',
      category: category,
      customTitle: normalizedTitle,
      calendarColorId: color?.id,
    );
    _replaceLegacyShifts(
      _alertService.addOffDutyPeriods([
        ...shifts.where((item) => !item.generated),
        shift,
      ]),
    );
    monthlyRoster = monthlyRoster.appendShift(shift);
    localSourceLabel = 'รายการจาก $sourceKind (ผู้ใช้ตรวจแล้ว)';
    existingKeys = {};
    calendarPeriods = [];
    _rebuildAlerts();
    status = 'เพิ่มรายการจาก $sourceKind แล้ว กรุณาตรวจในแท็บตัวอย่าง';
    await _addAudit(
      'manual_source.add',
      'เพิ่มรายการจาก $sourceKind 1 รายการ; '
          'ไม่บันทึกชื่อกิจกรรมหรือข้อมูลต้นฉบับใน Audit log',
      true,
    );
    unawaited(
      recordShiftTimelineEvent(
        action: 'SHIFT_CREATED',
        summary: 'เพิ่มเวรใหม่',
        details:
            'เวร: ${shift.displayName}\nผู้รับเวร: ${shift.assignedName}\nเวลา: ${shift.start}–${shift.end}\nประเภท: ${shift.category.label}\nสี Calendar: ${shift.effectiveCalendarColorId}',
        shift: shift,
      ).catchError((Object error) {
        status = 'บันทึก Timeline ไม่สำเร็จ: $error';
        notifyListeners();
      }),
    );
    notifyListeners();
  }

  Future<void> openCalendarConflict(ShiftAlert alert) async {
    final rawUrl = alert.calendarEventUrl;
    if (rawUrl == null || rawUrl.isEmpty) {
      throw StateError('กิจกรรมนี้ไม่มีลิงก์สำหรับเปิดจาก Google Calendar');
    }
    final opened = await launchUrl(
      Uri.parse(rawUrl),
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
    if (!opened) throw StateError('ไม่สามารถเปิดกิจกรรม Google Calendar ได้');
  }

  Future<void> deleteCalendarConflict(ShiftAlert alert) async {
    final eventId = alert.calendarEventId;
    if (eventId == null || eventId.isEmpty) {
      throw StateError('ไม่พบรหัสกิจกรรม Google Calendar ที่ต้องการลบ');
    }
    await _run('ลบกิจกรรมที่เลือกจาก Google Calendar', () async {
      final client = await auth.clientFor(GoogleScopes.calendarWrite);
      try {
        final etag = alert.calendarEventEtag;
        if (etag == null || etag.trim().isEmpty) {
          throw StateError(
            'กิจกรรมนี้ไม่มี ETag จากการเปรียบเทียบล่าสุด กรุณาเปรียบเทียบ Calendar ใหม่',
          );
        }
        final gateway = _calendarService;
        if (gateway is! ConditionalLegacyCalendarGateway) {
          throw StateError('Calendar gateway นี้ไม่รองรับการลบแบบตรวจ ETag');
        }
        final conditionalGateway = gateway as ConditionalLegacyCalendarGateway;
        await conditionalGateway.deleteEventConditionally(
          client,
          eventId: eventId,
          expectedEtag: etag,
        );
        calendarPeriods.removeWhere((period) => period.id == eventId);
        alertDecisions.remove(alert.id);
        _rebuildAlerts();
        status = 'ลบกิจกรรมที่เลือกจาก Google Calendar แล้ว';
        await _addAudit(
          'calendar.delete_conflict',
          'ผู้ใช้ยืนยันลบกิจกรรมที่ชน 1 รายการ',
          true,
        );
      } finally {
        client.close();
      }
    });
  }

  Future<void> resolveAlert(String alertId, ShiftAlertDecision decision) async {
    ShiftAlert? alert;
    for (final item in alerts) {
      if (item.id == alertId) {
        alert = item;
        break;
      }
    }
    if (alert == null || !alert.requiresDecision) return;
    alertDecisions[alertId] = decision;
    await _settingsService.saveAlertDecision(alertId, decision);
    _applyAlertDecision(alert, decision);
    _rebuildAlerts();
    status = switch (decision) {
      ShiftAlertDecision.acknowledged => 'รับทราบคำเตือนและคงรายการไว้',
      ShiftAlertDecision.accepted => 'ยืนยันรายการที่ชนแล้ว',
      ShiftAlertDecision.cancelled => 'ไม่นำรายการที่ชนเข้าปฏิทิน',
      ShiftAlertDecision.pending => 'ตั้งเป็นรอตัดสินใจ',
    };
    await _addAudit('alert.${decision.name}', '${alert.title}: $status', true);
    notifyListeners();
  }

  void _rebuildAlerts({bool applyDecisions = false}) {
    alerts = _alertService.build(
      shifts: shifts,
      calendarPeriods: calendarPeriods,
      decisions: alertDecisions,
      existingKeys: existingKeys,
    );
    if (!applyDecisions) return;
    for (final alert in alerts) {
      _applyAlertDecision(alert, alert.decision);
    }
    alerts = _alertService.build(
      shifts: shifts,
      calendarPeriods: calendarPeriods,
      decisions: alertDecisions,
      existingKeys: existingKeys,
    );
  }

  void _applyAlertDecision(ShiftAlert alert, ShiftAlertDecision decision) {
    if (!alert.requiresDecision) return;
    switch (decision) {
      case ShiftAlertDecision.pending:
      case ShiftAlertDecision.acknowledged:
        return;
      case ShiftAlertDecision.accepted:
        _setExcluded(alert.targetShiftKey, false);
        if (alert.type == ShiftAlertType.offConflict) {
          _setExcluded(alert.offShiftKey, true);
        }
        return;
      case ShiftAlertDecision.cancelled:
        _setExcluded(alert.targetShiftKey, true);
        return;
    }
  }

  void _setExcluded(String? sourceKey, bool excluded) {
    if (sourceKey == null) return;
    final updatedShifts = shifts.toList();
    final index = updatedShifts.indexWhere(
      (shift) => shift.sourceKey == sourceKey,
    );
    if (index >= 0) {
      updatedShifts[index] = updatedShifts[index].copyWith(excluded: excluded);
      _replaceLegacyShifts(updatedShifts);
    }
  }

  Future<void> _ensureActiveSavedSheetPerAccount() async {
    final accountIds = savedSheets
        .map((sheet) => sheet.ownerAccountId)
        .where((id) => id.isNotEmpty)
        .toSet();
    var changed = false;

    for (final accountId in accountIds) {
      final accountSheets =
          savedSheets
              .where((sheet) => sheet.ownerAccountId == accountId)
              .toList()
            ..sort((left, right) => right.savedAt.compareTo(left.savedAt));

      if (accountSheets.any((sheet) => sheet.isActive)) continue;
      // Migrate only accounts whose records all predate explicit selection.
      // If the user already has explicit inactive records, preserve that choice.
      if (accountSheets.any((sheet) => sheet.hasExplicitActiveState)) continue;
      if (accountSheets.isEmpty) continue;

      final activeKey = accountSheets.first.key;
      savedSheets = [
        for (final item in savedSheets)
          if (item.ownerAccountId == accountId)
            item.copyWith(isActive: item.key == activeKey)
          else
            item,
      ];
      changed = true;
    }

    if (changed) await _settingsService.saveSavedSheets(savedSheets);
  }

  Future<SavedSheet> _saveSheetReference(
    String accountId,
    SheetReference reference, {
    bool setActive = true,
  }) async {
    final key =
        '$accountId:${reference.spreadsheetId}:${reference.sheetId ?? 'all'}';
    final existing = savedSheets
        .where((item) => item.ownerAccountId == accountId && item.key == key)
        .firstOrNull;
    final saved = SavedSheet(
      ownerAccountId: accountId,
      spreadsheetId: reference.spreadsheetId,
      spreadsheetTitle: reference.spreadsheetTitle,
      sheetId: reference.sheetId,
      sheetTitle: reference.sheetTitle,
      url: reference.url,
      savedAt: DateTime.now(),
      isActive: setActive || (existing?.isActive ?? false),
    );

    savedSheets = [
      for (final item in savedSheets)
        if (item.key != saved.key)
          (setActive && item.ownerAccountId == accountId)
              ? item.copyWith(isActive: false)
              : item,
    ];
    savedSheets.insert(0, saved);
    await _settingsService.saveSavedSheets(savedSheets);
    return saved;
  }

  void _requireSheetOwner(SavedSheet sheet) {
    final accountId = auth.account?.id;
    if (accountId == null) throw StateError('กรุณาล็อกอิน Google ก่อน');
    if (accountId != sheet.ownerAccountId) {
      throw StateError('รายการนี้เป็นของ Google อีกบัญชีหนึ่ง');
    }
  }

  Future<T> _run<T>(String action, Future<T> Function() body) async {
    if (busy) {
      throw StateError(
        'กำลังทำงาน “${status ?? 'รายการก่อนหน้า'}” อยู่ กรุณารอให้เสร็จก่อนเริ่ม “$action”',
      );
    }
    busy = true;
    status = action;
    error = null;
    notifyListeners();
    try {
      return await body();
    } catch (caught, stack) {
      debugPrint('STACK>>> ' + action + ' :: ' + caught.toString());
      debugPrint(stack.toString());
      error = caught.toString().replaceFirst('Bad state: ', '');
      await _addAudit('error', '$action: $error', false);
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Writes a structured audit record to the shift event description and a separate Calendar event.
  Future<void> recordShiftTimelineEvent({
    required String action,
    required String summary,
    required String details,
    Shift? shift,
  }) async {
    if (!shiftTimelineEnabled) return;

    final account = auth.account;
    if (account == null) {
      throw StateError('กรุณาล็อกอิน Google ก่อนบันทึก Timeline');
    }
    final timestamp = DateTime.now();
    final actor = account.displayName?.trim().isNotEmpty == true
        ? account.displayName!.trim()
        : account.email;
    final record =
        '[$action] ${timestamp.toIso8601String()} | ผู้แก้ไข: $actor\n$details';
    var sourceEventStatus = '';
    final client = await auth.clientFor(GoogleScopes.calendarWrite);
    try {
      final api = calendar.CalendarApi(client);
      if (shift != null) {
        // Interpret the month in the device's local timezone, then query using
        // absolute UTC instants. Never subtract a fixed Bangkok offset.
        final rangeStart = DateTime(
          shift.start.year,
          shift.start.month,
          1,
        ).toUtc();
        final rangeEnd = DateTime(
          shift.start.year,
          shift.start.month + 1,
          1,
        ).toUtc();
        String? token;
        calendar.Event? matched;
        do {
          final page = await api.events.list(
            'primary',
            timeMin: rangeStart,
            timeMax: rangeEnd,
            singleEvents: true,
            showDeleted: false,
            maxResults: 2500,
            pageToken: token,
          );
          for (final event in page.items ?? const <calendar.Event>[]) {
            final eventStart = event.start?.dateTime;
            if ((event.summary ?? '').trim() ==
                    CalendarService.summaryFor(shift) &&
                eventStart != null &&
                eventStart
                        .toUtc()
                        .difference(shift.start.toUtc())
                        .inMinutes
                        .abs() <=
                    1) {
              matched = event;
              break;
            }
          }
          token = matched == null ? page.nextPageToken : null;
        } while (token != null && token.isNotEmpty);

        final matchedEvent = matched;
        if (matchedEvent != null && matchedEvent.id != null) {
          final etag = matchedEvent.etag;
          final gateway = _calendarService;
          if (etag == null ||
              etag.trim().isEmpty ||
              gateway is! ConditionalLegacyCalendarGateway) {
            sourceEventStatus =
                'พบรายการเวรต้นฉบับ แต่ไม่มี ETag สำหรับแก้ไขอย่างปลอดภัย จึงไม่ได้แก้ไขรายการเดิม';
          } else {
            final conditionalGateway =
                gateway as ConditionalLegacyCalendarGateway;
            await conditionalGateway.appendTimelineRecordConditionally(
              client,
              eventId: matchedEvent.id!,
              expectedEtag: etag,
              expectedSummary: CalendarService.summaryFor(shift),
              expectedStart: shift.start,
              record: record,
            );
            sourceEventStatus =
                'พบรายการเวรต้นฉบับและเพิ่มรายละเอียด Timeline ด้วย If-Match แล้ว';
          }
        } else if (action != 'SHIFT_CREATED') {
          // Keep the separate Timeline entry, but be explicit that the source
          // event could not be matched and was not modified.
          sourceEventStatus =
              'ไม่พบรายการเวรต้นฉบับที่ตรงกัน จึงไม่ได้แก้ไขคำอธิบายรายการเดิม';
        }
      }

      final recordedDetails = sourceEventStatus.isEmpty
          ? details
          : '$details\n\nสถานะรายการเวรต้นฉบับ: $sourceEventStatus';
      final endTime = timestamp.add(const Duration(minutes: 10));
      await api.events.insert(
        calendar.Event(
          summary: 'Timeline: $summary',
          description:
              'ประเภทเหตุการณ์: $action\nผู้แก้ไข: $actor (${account.email})'
              '\nเวลา: ${timestamp.toIso8601String()}\n\n$recordedDetails',
          colorId: '8',
          // Use absolute instants. The timeZone controls calendar display;
          // shifting the hour manually would record the wrong instant.
          start: calendar.EventDateTime(
            dateTime: timestamp.toUtc(),
            timeZone: CalendarService.timeZone,
          ),
          end: calendar.EventDateTime(
            dateTime: endTime.toUtc(),
            timeZone: CalendarService.timeZone,
          ),
          extendedProperties: calendar.EventExtendedProperties(
            private: {
              'sourceApp': CalendarService.sourceApp,
              'auditType': 'shift_timeline',
              'action': action,
              'actorEmail': account.email,
            },
          ),
        ),
        'primary',
        sendUpdates: 'none',
      );
      await _addAudit(
        action,
        '$summary — ผู้แก้ไข: $actor; $recordedDetails',
        true,
      );
    } finally {
      client.close();
    }
  }

  Future<void> _addAudit(String action, String message, bool success) async {
    // Use the stable authenticated account ID, never a display name, for actor
    // attribution. A null ID deliberately remains "unknown" in the audit UI.
    final actorId = auth.account?.id.trim();
    final entry = AuditEntry(
      timestamp: DateTime.now(),
      action: action,
      message: message,
      success: success,
      actorId: actorId == null || actorId.isEmpty ? null : actorId,
    );
    auditEntries.insert(0, entry);
    await _settingsService.appendAudit(entry);
  }

  void _onAuthChanged() {
    final accountId = auth.account?.id;
    if (_observedAccountId != accountId) {
      _timelineLoadGeneration++;
      timelineLoading = false;
      _observedAccountId = accountId;
      // The identity-scoped loader below waits for templates and Schedule.
      _shiftTransactions = const [];
      settings = settings.clearRosterSelection();
      _autoRefreshTimer?.cancel();
      _replaceLegacyShifts(const [], persist: false);
      alerts = [];
      calendarPeriods = [];
      existingKeys = {};
      sheetTitles = [];
      recentOwnedSheets = [];
      localSourceLabel = null;
      localReferenceLabel = null;
      localReferenceShifts = [];
      _currentAllRosterShifts = [];
      _referenceAllRosterShifts = [];
      _revisionTimelines = const {};
      _revisionDocuments = const [];
      _loadedRevisionCount = 0;
      timelineWarning = null;
      _loadedRosterShifts = [];
      _allMonthlyRoster = const MonthlyRosterParseReport(
        sections: [],
        warnings: [],
      );
      monthlyRoster = const MonthlyRosterParseReport(
        sections: [],
        warnings: [],
      );
      syncRangeStart = null;
      syncRangeEnd = null;
      _syncRangeCustomized = false;
      _shiftOverrides.clear();
      recentSheetHistoryLoaded = false;
      lastRefresh = null;
      unawaited(_loadIdentityContextForCurrentAccount(accountId));
    }
    notifyListeners();
  }

  List<RosterPeriod> _requirePeriods() {
    final periods = settings.effectivePeriods;
    if (periods.isEmpty) {
      throw StateError('กรุณาเลือกและเพิ่มเดือน/ปี ค.ศ. ก่อนอ่านตารางเวร');
    }
    return periods;
  }

  List<Shift> _parseRosterSnapshots(
    List<SheetSnapshot> snapshots, {
    required List<String> searchNames,
  }) {
    final parser = _parser;
    if (parser is AllPeriodRosterShiftParser) {
      final allPeriodParser = parser as AllPeriodRosterShiftParser;
      final allPeriods = allPeriodParser.parseAllPeriods(
        snapshots: snapshots,
        targetName: searchNames.first,
        targetAliases: searchNames.skip(1),
      );
      // Keep the complete multi-period parse as the source of truth.
      // The selected month is applied later to the visible/syncable shifts;
      // filtering here would make a later month change reuse a truncated roster.
      if (allPeriods.isNotEmpty || settings.effectivePeriods.isEmpty) {
        return allPeriods
            .map(
              (shift) => _applyShiftOverride(
                _attachRosterSourceIdentity(shift, snapshots),
              ),
            )
            .toList(growable: false)
          ..sort((left, right) => left.start.compareTo(right.start));
      }
    }

    final parsedByKey = <String, Shift>{};
    for (final period in _requirePeriods()) {
      final periodShifts = parser.parse(
        snapshots: snapshots,
        targetName: searchNames.first,
        targetAliases: searchNames.skip(1),
        year: period.year,
        month: period.month,
      );
      for (final rawShift in periodShifts) {
        final shift = _attachRosterSourceIdentity(rawShift, snapshots);
        parsedByKey[shift.sourceIdentityKey] = _applyShiftOverride(shift);
      }
    }
    return parsedByKey.values.toList()
      ..sort((left, right) => left.start.compareTo(right.start));
  }

  Shift _attachRosterSourceIdentity(
    Shift shift,
    List<SheetSnapshot> snapshots,
  ) {
    if (shift.sourceSpreadsheetId != null && shift.sourceSheetId != null) {
      return shift;
    }
    final source = snapshots
        .where((snapshot) => snapshot.title == shift.sheetTitle)
        .firstOrNull;
    final sheetId = source?.sheetId;
    final spreadsheetId = source?.spreadsheetId;
    if (sheetId == null || spreadsheetId == null || shift.cell.isEmpty)
      return shift;
    return shift.withSourceIdentity(
      spreadsheetId: spreadsheetId,
      sheetId: sheetId,
    );
  }

  List<Shift> _parseAllRosterSnapshots(
    List<SheetSnapshot> snapshots, {
    required List<Shift> fallback,
  }) {
    final parser = _parser;
    return parser is FullRosterShiftParser
        ? (parser as FullRosterShiftParser).parseAllWorkersAllPeriods(
            snapshots: snapshots,
          )
        : fallback;
  }

  List<Shift> _applyReferenceRelationships(List<Shift> primary) {
    if (_revisionTimelines.isEmpty &&
        (localReferenceLabel == null ||
            _referenceAllRosterShifts.isEmpty ||
            _currentAllRosterShifts.isEmpty)) {
      return primary;
    }
    final originalByPosition = {
      for (final shift in _referenceAllRosterShifts)
        _rosterPositionKey(shift): shift,
    };
    final currentByPosition = {
      for (final shift in _currentAllRosterShifts)
        _rosterPositionKey(shift): shift,
    };
    return [
      for (final shift in primary)
        _annotateKnownRelationship(
          shift,
          originalByPosition,
          currentByPosition,
        ),
    ];
  }

  Shift _annotateKnownRelationship(
    Shift shift,
    Map<String, Shift> originalByPosition,
    Map<String, Shift> currentByPosition,
  ) {
    final position = _rosterPositionKey(shift);
    final timeline = _revisionTimelines[position];
    if (timeline != null && timeline.versions.length > 1) {
      return _annotateTimelineRelationship(shift, timeline);
    }
    if (localReferenceLabel == null) {
      return shift.copyWith(clearRelationshipComment: true);
    }
    return _annotateRelationship(
      shift,
      originalByPosition[position],
      currentByPosition[position] ?? shift,
    );
  }

  Shift _annotateTimelineRelationship(
    Shift shift,
    RosterAssignmentTimeline timeline,
  ) {
    final versions = timeline.versions;
    final workers = timeline.workerChain;
    final first = _normalizeWorker(workers.first);
    final last = _normalizeWorker(workers.last);
    final changedBack = versions.length >= 3 && first == last;
    final receivedOnward =
        versions.length >= 3 &&
        !changedBack &&
        _matchesRosterUser(workers.last);
    final status = changedBack
        ? 'สถานะ: เปลี่ยนเวรแล้วเปลี่ยนกลับ'
        : receivedOnward
        ? 'สถานะ: รับต่อ/แลกมา'
        : 'สถานะ: รับเวร/แลกมา';
    return shift.copyWith(
      relationshipComment: <String>[
        status,
        'Timeline: ${workers.join(' → ')}',
        'ประวัติจาก Google Sheets (อ่านอย่างเดียว):',
        for (final version in versions)
          '- ${_revisionTimeLabel(version.modifiedAt)}: ${version.assignedName}',
      ].join('\n'),
    );
  }

  String _revisionTimeLabel(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year + 543;
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  Shift _annotateRelationship(Shift shift, Shift? original, Shift current) {
    if (shift.category == ShiftCategory.given) {
      return shift.copyWith(
        relationshipComment: <String>[
          'สถานะ: ยกเวร',
          if (original != null) 'เจ้าของเวรเดิม: ${original.assignedName}',
          'ผู้ปฏิบัติงานตามไฟล์ล่าสุด: ${current.assignedName}',
        ].join('\n'),
      );
    }
    if (original == null ||
        _normalizeWorker(original.assignedName) ==
            _normalizeWorker(current.assignedName)) {
      return shift.copyWith(clearRelationshipComment: true);
    }
    return shift.copyWith(
      relationshipComment: <String>[
        'สถานะ: รับเวร/คนแทนเวร',
        'เจ้าของเวรเดิม: ${original.assignedName}',
        'ผู้ปฏิบัติงานปัจจุบัน: ${current.assignedName}',
      ].join('\n'),
    );
  }

  int _relationshipCount({required bool received}) {
    if (localReferenceLabel == null) return 0;
    final originalByPosition = {
      for (final shift in _referenceAllRosterShifts)
        _rosterPositionKey(shift): shift,
    };
    final currentByPosition = {
      for (final shift in _currentAllRosterShifts)
        _rosterPositionKey(shift): shift,
    };
    final positions = <String>{
      ...originalByPosition.keys,
      ...currentByPosition.keys,
    };
    return positions.where((position) {
      final before = originalByPosition[position]?.assignedName ?? '';
      final after = currentByPosition[position]?.assignedName ?? '';
      final wasUser = _matchesRosterUser(before);
      final isUser = _matchesRosterUser(after);
      return received ? !wasUser && isUser : wasUser && !isUser;
    }).length;
  }

  bool _matchesRosterUser(String value) {
    final normalized = _normalizeWorker(value);
    return normalized.isNotEmpty &&
        rosterSearchNames.map(_normalizeWorker).any(normalized.contains);
  }

  String _rosterPositionKey(Shift shift) => rosterPositionKey(shift);

  String _normalizeWorker(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  List<RosterPeriod> _periodsForShifts(Iterable<Shift> source) {
    final periods = <RosterPeriod>{
      for (final shift in source)
        if (!shift.generated)
          RosterPeriod(year: shift.start.year, month: shift.start.month),
    }.toList()..sort((left, right) => left.key.compareTo(right.key));
    return List.unmodifiable(periods);
  }

  List<RosterPeriod> _activeRosterPeriods() {
    final selectedPeriods = settings.effectivePeriods;
    if (selectedPeriods.isNotEmpty) return selectedPeriods;
    final periods = _periodsForShifts(shifts);
    return periods.isEmpty ? _requirePeriods() : periods;
  }

  Schedule _scheduleForActivePeriods() {
    final activePeriods = _activeRosterPeriods().toSet();
    final schedule = effectiveSchedule;
    return schedule.copyWith(
      months: schedule.months
          .where(
            (month) => activePeriods.contains(
              RosterPeriod(year: month.month.year, month: month.month.month),
            ),
          )
          .map(
            (month) => ScheduleMonth(
              month: month.month,
              days: month.days
                  .where((day) => _includesSyncDate(day.date))
                  .toList(growable: false),
            ),
          )
          .where((month) => month.days.isNotEmpty)
          .toList(growable: false),
    );
  }

  void _setDefaultSyncDateRange(List<Shift> parsed) {
    // ignore: avoid_print
    print(
      'RNG>>> ranges=${monthlyRoster.dateRanges.map((r) => '${r.start}..${r.end}').join(' | ')} '
      'parsed=${parsed.length} '
      'min=${parsed.isEmpty ? null : parsed.map((s) => s.start).reduce((a, b) => a.isBefore(b) ? a : b)} '
      'max=${parsed.isEmpty ? null : parsed.map((s) => s.start).reduce((a, b) => a.isAfter(b) ? a : b)} '
      'custom=$_syncRangeCustomized sync=$syncRangeStart..$syncRangeEnd '
      'periods=${settings.effectivePeriods.map((e) => e.key).join(',')} '
      'byMonth=${() {
        final m = <String, int>{};
        for (final s in parsed) {
          final k = '${s.start.year}-${s.start.month}';
          m[k] = (m[k] ?? 0) + 1;
        }
        return m;
      }()} '
      'dec16plus=${parsed.where((s) => !s.start.isBefore(DateTime(2026, 12, 16)) && !s.start.isAfter(DateTime(2027, 1, 15))).length}',
    );
    if (_syncRangeCustomized &&
        syncRangeStart != null &&
        syncRangeEnd != null) {
      return;
    }

    // Explicit month selection is authoritative. Use calendar-month
    // boundaries and separately exclude unselected months, including gaps
    // when multiple non-consecutive months are selected.
    final selectedRange = RosterSyncPeriodFilter.rangeFor(
      settings.effectivePeriods,
    );
    if (selectedRange != null) {
      syncRangeStart = selectedRange.start;
      syncRangeEnd = selectedRange.end;
      return;
    }

    final ranges = monthlyRoster.dateRanges;
    if (ranges.isEmpty) {
      if (parsed.isEmpty) return;
      syncRangeStart = parsed.first.start;
      syncRangeEnd = parsed.last.start;
      return;
    }
    syncRangeStart = ranges
        .map((range) => range.start)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    syncRangeEnd = ranges
        .map((range) => range.end)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  void _resetSyncRange() {
    syncRangeStart = null;
    syncRangeEnd = null;
    _syncRangeCustomized = false;
    _loadedRosterShifts = [];
  }

  List<Shift> _filterToSyncDateRange(Iterable<Shift> source) => source
      .where((shift) => _includesSyncDate(shift.start))
      .toList(growable: false);

  bool _includesSyncDate(DateTime date) {
    if (!RosterSyncPeriodFilter.includes(date, settings.effectivePeriods)) {
      return false;
    }
    final start = syncRangeStart;
    final end = syncRangeEnd;
    if (start == null || end == null) return true;
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  String _dateLabel(DateTime date) =>
      '${date.day}/${date.month}/${date.year + 543}';

  void _rememberShiftOverride(Shift shift, {String? sourceKey}) {
    final stableSourceKey =
        sourceKey ??
        _shiftOverrideSourceKeys[shift.sourceKey] ??
        shift.sourceKey;
    _shiftOverrides[stableSourceKey] = _ShiftOverride(
      category: shift.category,
      excluded: shift.excluded,
      start: shift.start,
      end: shift.end,
      customTitle: shift.customTitle,
      calendarColorId: shift.calendarColorId,
    );
    _shiftOverrideSourceKeys[shift.sourceKey] = stableSourceKey;
  }

  Shift _applyShiftOverride(Shift shift) {
    final override = _shiftOverrides[shift.sourceKey];
    if (override == null) return shift;
    final updated = shift.copyWith(
      category: override.category,
      excluded: override.excluded,
      start: override.start,
      end: override.end,
      customTitle: override.customTitle,
      calendarColorId: override.calendarColorId,
      clearCalendarColor: override.calendarColorId == null,
    );
    _shiftOverrideSourceKeys[updated.sourceKey] = shift.sourceKey;
    return updated;
  }

  Future<CalendarReadResult> _readCalendarPeriods(
    GoogleApiClient client,
    List<RosterPeriod> periods,
  ) async {
    final sourceKeys = <String>{};
    final busyByKey = <String, CalendarBusyPeriod>{};
    for (final period in periods) {
      final snapshot = await _calendarService.readCalendar(
        client,
        year: period.year,
        month: period.month,
      );
      sourceKeys.addAll(snapshot.sourceKeys);
      for (final busyPeriod in snapshot.busyPeriods) {
        busyByKey['${busyPeriod.id}|${busyPeriod.start.toIso8601String()}'] =
            busyPeriod;
      }
    }
    return CalendarReadResult(
      sourceKeys: sourceKeys,
      busyPeriods: busyByKey.values.toList()
        ..sort((left, right) => left.start.compareTo(right.start)),
    );
  }

  void _scheduleAutoRefresh() {
    _autoRefreshTimer?.cancel();
    if (!settings.autoRefresh ||
        shifts.isEmpty ||
        !auth.isSignedIn ||
        currentSourceSheet == null ||
        localSourceLabel != null) {
      return;
    }
    _autoRefreshTimer = Timer.periodic(
      Duration(seconds: settings.refreshSeconds.clamp(1, 60)),
      (_) {
        if (busy || !auth.isSignedIn) return;
        unawaited(loadRoster(background: true).catchError((_) {}));
      },
    );
  }

  void _replaceLegacyShifts(List<Shift> next, {bool persist = true}) {
    if (persist && (_scheduleContextLoading || !_scheduleContextReady)) {
      throw StateError(
        'กำลังโหลดตารางของบัญชีปัจจุบัน กรุณาลองบันทึกหรือนำเข้าใหม่หลังโหลดเสร็จ',
      );
    }
    cancelShiftTransactionCalendarSyncPreview();
    final previousSchedule = _legacySchedule.schedule;
    final conversion = _legacyScheduleAdapter.toCanonical(
      next,
      id: _runtimeScheduleId,
      name: _runtimeScheduleName,
    );
    _legacySchedule = conversion;
    if (persist) {
      // Pin both repository and caller-owned snapshot before this write is
      // queued. An auth change while waiting must never reroute account data
      // into the guest device namespace (or vice versa).
      final repositoryForWrite = _scheduleRepositoryForCurrentContext();
      final accountIdForWrite = auth.account?.id;
      _pendingScheduleWrite = _pendingScheduleWrite.catchError((_) {}).then((
        _,
      ) async {
        final writeContextStillMatches =
            auth.account?.id == accountIdForWrite &&
            identical(
              _scheduleRepositoryForCurrentContext(),
              repositoryForWrite,
            );
        final baseForWrite = writeContextStillMatches
            ? (_lastPersistedSchedule ?? previousSchedule)
            : previousSchedule;
        final result = await _saveCanonicalSchedule(
          next: conversion.schedule,
          base: baseForWrite,
          repositoryOverride: repositoryForWrite,
          expectedAccountId: accountIdForWrite,
        );
        if (_isDisposed) return;
        if (result case Failure<Schedule>()) {
          error = 'บันทึกตารางไม่สำเร็จ: ${result.message}';
          notifyListeners();
          throw StateError(result.message);
        }
        error = null;
        notifyListeners();
      });
    }
  }

  /// Loads both configuration and the canonical Schedule for one identity.
  ///
  /// Imports and Schedule mutations are rejected until both identity-scoped
  /// reads settle. This prevents stale guest/account repositories or shift
  /// templates from being used while switching authentication identities.
  Future<void> _loadIdentityContextForCurrentAccount(String? accountId) async {
    if (auth.account?.id != accountId) return;
    final generation = ++_scheduleContextLoadGeneration;
    _scheduleContextLoading = true;
    _scheduleContextReady = false;
    var contextReady = false;
    try {
      final templatesReady = await _loadShiftTemplatesForCurrentIdentity();
      if (!templatesReady ||
          generation != _scheduleContextLoadGeneration ||
          auth.account?.id != accountId) {
        return;
      }

      if (accountId == null &&
          _scheduleRepository is BackendScheduleRepository) {
        _usingGuestScheduleRepository = true;
        contextReady = await _loadGuestCanonicalRuntimeSchedule(
          generation: generation,
          accountId: accountId,
        );
      } else {
        contextReady = await _loadCanonicalRuntimeSchedule(
          generation: generation,
          accountId: accountId,
        );
      }
    } finally {
      // A slower read from an older account must not unlock writes for a
      // newer identity that is still loading. A failed read also stays closed.
      if (!_isDisposed &&
          generation == _scheduleContextLoadGeneration &&
          auth.account?.id == accountId) {
        _scheduleContextReady = contextReady;
        _scheduleContextLoading = false;
        if (!contextReady) {
          error ??=
              'ยังไม่พร้อมนำเข้าหรือบันทึก: โหลดข้อมูลของบัญชีปัจจุบันไม่สำเร็จ กรุณาลองใหม่';
        } else if (error?.startsWith('ยังไม่พร้อมนำเข้าหรือบันทึก:') == true ||
            error?.startsWith('โหลดรูปแบบเวรไม่สำเร็จ:') == true ||
            error?.startsWith('เตรียมรูปแบบเวรในอุปกรณ์ไม่สำเร็จ:') == true ||
            error?.startsWith('โหลดตารางหลักจาก Backend ไม่สำเร็จ:') == true ||
            error?.startsWith('โหลดตารางส่วนตัวจากอุปกรณ์ไม่สำเร็จ:') == true ||
            error?.startsWith('โหลดตารางหลักไม่สำเร็จ:') == true) {
          // A successful identity-context retry supersedes errors produced by
          // the previous identity-scoped read. Do not leave the retry UI closed.
          error = null;
        }
        notifyListeners();
      }
    }
  }

  bool _isCurrentIdentityScheduleLoad({
    required int generation,
    required String? accountId,
  }) =>
      !_isDisposed &&
      generation == _scheduleContextLoadGeneration &&
      auth.account?.id == accountId;

  Future<bool> _loadGuestCanonicalRuntimeSchedule({
    required int generation,
    required String? accountId,
  }) async {
    try {
      final result = await _guestScheduleRepository.findById(
        _runtimeScheduleId,
      );
      if (!_isCurrentIdentityScheduleLoad(
        generation: generation,
        accountId: accountId,
      )) {
        return false;
      }
      switch (result) {
        case Success<Schedule?>(value: final schedule):
          _lastPersistedSchedule = schedule;
          if (schedule != null) {
            _legacySchedule = _legacyScheduleAdapter.wrapCanonical(schedule);
          }
          _rebuildAlerts();
          notifyListeners();
          return true;
        case Failure<Schedule?>():
          error ??= 'โหลดตารางส่วนตัวจากอุปกรณ์ไม่สำเร็จ: ${result.message}';
          notifyListeners();
          return false;
      }
    } catch (caught) {
      if (_isCurrentIdentityScheduleLoad(
        generation: generation,
        accountId: accountId,
      )) {
        error ??= 'โหลดตารางส่วนตัวจากอุปกรณ์ไม่สำเร็จ: $caught';
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> _loadCanonicalRuntimeSchedule({
    required int generation,
    required String? accountId,
  }) async {
    if (_scheduleRepository is! ConditionalScheduleWriter ||
        _scheduleRepository is! ScheduleRevisionSource) {
      if (_isCurrentIdentityScheduleLoad(
        generation: generation,
        accountId: accountId,
      )) {
        error ??=
            'Schedule repository ไม่รองรับ conditional read/write และ revision source สำหรับการบันทึกอย่างปลอดภัย';
      }
      return false;
    }
    try {
      final result = await _scheduleRepository.findById(_runtimeScheduleId);
      if (!_isCurrentIdentityScheduleLoad(
        generation: generation,
        accountId: accountId,
      )) {
        return false;
      }
      switch (result) {
        case Success<Schedule?>(value: final schedule):
          if (schedule != null) {
            _usingGuestScheduleRepository = false;
            _lastPersistedSchedule = schedule;
            _legacySchedule = _legacyScheduleAdapter.wrapCanonical(schedule);
          } else if (_scheduleRepository is BackendScheduleRepository) {
            // An account without a remote Schedule may still have a private
            // device-only Schedule. Keep it local; never upload it implicitly
            // merely because the user signed in.
            final local = await _guestScheduleRepository.findById(
              _runtimeScheduleId,
            );
            if (!_isCurrentIdentityScheduleLoad(
              generation: generation,
              accountId: accountId,
            )) {
              return false;
            }
            switch (local) {
              case Success<Schedule?>(value: final localSchedule):
                _usingGuestScheduleRepository = localSchedule != null;
                _lastPersistedSchedule = localSchedule;
                if (localSchedule != null) {
                  _legacySchedule = _legacyScheduleAdapter.wrapCanonical(
                    localSchedule,
                  );
                  status =
                      'พบตารางส่วนตัวที่เก็บไว้ในอุปกรณ์; ยังไม่ได้อัปโหลดไปยังบัญชี Google';
                }
              case Failure<Schedule?>():
                error ??=
                    'โหลดตารางส่วนตัวจากอุปกรณ์ไม่สำเร็จ: ${local.message}';
                notifyListeners();
                return false;
            }
          }
          _rebuildAlerts();
          notifyListeners();
          return true;
        case Failure<Schedule?>():
          error ??= 'โหลดตารางหลักจาก Backend ไม่สำเร็จ: ${result.message}';
          notifyListeners();
          return false;
      }
    } catch (caught) {
      if (_isCurrentIdentityScheduleLoad(
        generation: generation,
        accountId: accountId,
      )) {
        error ??= 'โหลดตารางหลักไม่สำเร็จ: $caught';
        notifyListeners();
      }
      return false;
    }
  }

  ScheduleRepository _scheduleRepositoryForCurrentContext() {
    final useGuestRepository =
        _usingGuestScheduleRepository ||
        (!auth.isSignedIn && _scheduleRepository is BackendScheduleRepository);
    return useGuestRepository ? _guestScheduleRepository : _scheduleRepository;
  }

  Future<Result<Schedule>> _saveCanonicalSchedule({
    required Schedule next,
    required Schedule base,
    ScheduleRepository? repositoryOverride,
    String? expectedAccountId,
  }) async {
    if (expectedAccountId != null && auth.account?.id != expectedAccountId) {
      return const PersistenceFailure(
        'The authenticated account changed while this Schedule write was queued. '
        'No data was redirected to the guest device store; reload before saving.',
      );
    }
    final repository =
        repositoryOverride ?? _scheduleRepositoryForCurrentContext();
    if (repository is! ConditionalScheduleWriter ||
        repository is! ScheduleRevisionSource) {
      return const PersistenceFailure(
        'The configured Schedule repository does not support atomic conditional writes. '
        'Reload with a revision-aware repository before saving.',
      );
    }

    if (base.id != next.id) {
      return const PersistenceFailure(
        'The Schedule identity changed during the edit. Reload before saving.',
      );
    }
    final currentResult = await repository.findById(next.id);
    if (expectedAccountId != null && auth.account?.id != expectedAccountId) {
      return const PersistenceFailure(
        'The authenticated account changed while the Schedule was being revalidated. '
        'No conditional write was sent; reload before saving.',
      );
    }
    if (currentResult case Failure<Schedule?>()) {
      return PersistenceFailure<Schedule>(
        currentResult.message,
        cause: currentResult,
      );
    }
    final current = (currentResult as Success<Schedule?>).value;
    const codec = ScheduleJsonCodec();
    if (current == null) {
      if (base.months.isNotEmpty) {
        return const PersistenceFailure(
          'The persisted Schedule is absent but the editor has a non-empty base snapshot. Reload before saving.',
        );
      }
    } else if (codec.encode(current) != codec.encode(base)) {
      return const PersistenceFailure(
        'The Schedule changed on another device. Reload and review before saving.',
      );
    }

    final revisionSource = repository as ScheduleRevisionSource;
    final conditionalWriter = repository as ConditionalScheduleWriter;
    final expectedRevision = current == null
        ? revisionSource.revisionForAbsentSchedule(next.id)
        : revisionSource.revisionForSnapshot(base);
    if (expectedRevision == null || expectedRevision.trim().isEmpty) {
      return const PersistenceFailure(
        'The Schedule repository did not provide a caller-owned revision.',
      );
    }
    // Keep this check adjacent to the conditional write: the repository may
    // resolve its bearer token asynchronously, so never begin a PUT for an
    // identity that has already changed while the snapshot was being checked.
    if (expectedAccountId != null && auth.account?.id != expectedAccountId) {
      return const PersistenceFailure(
        'The authenticated account changed before the conditional Schedule write. '
        'No conditional write was sent; reload before saving.',
      );
    }
    final saved = await conditionalWriter.saveIfRevision(
      next,
      expectedRevision,
    );
    if (saved case Success<Schedule>(value: final value)) {
      _lastPersistedSchedule = value;
      if (const ScheduleJsonCodec().encode(_legacySchedule.schedule) ==
          const ScheduleJsonCodec().encode(next)) {
        _legacySchedule = _legacySchedule.withSchedule(value);
      }
    }
    return saved;
  }

  /// Waits until canonical schedule mutations queued by synchronous legacy
  /// compatibility APIs have reached the repository.
  Future<void> flushSchedulePersistence() => _pendingScheduleWrite;

  /// Adopts a manually edited canonical schedule at the legacy UI boundary.
  ///
  /// The canonical aggregate remains authoritative; legacy shifts are generated
  /// only when compatibility widgets read [shifts].
  Future<void> adoptCanonicalSchedule(
    Schedule schedule, {
    bool persist = true,
  }) async {
    if (persist && (_scheduleContextLoading || !_scheduleContextReady)) {
      throw StateError(
        'กำลังโหลดตารางของบัญชีปัจจุบัน กรุณาลองบันทึกใหม่หลังโหลดเสร็จ',
      );
    }
    await flushSchedulePersistence();
    cancelShiftTransactionCalendarSyncPreview();
    final previousSchedule = _lastPersistedSchedule ?? _legacySchedule.schedule;
    _legacySchedule = _legacyScheduleAdapter.wrapCanonical(schedule);
    _rebuildAlerts();
    if (persist) {
      final result = await _saveCanonicalSchedule(
        next: schedule,
        base: previousSchedule,
      );
      if (result case Failure<Schedule>()) {
        error = 'บันทึกตารางไม่สำเร็จ: ${result.message}';
        notifyListeners();
        throw StateError(result.message);
      }
      error = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _autoRefreshTimer?.cancel();
    _pendingCalendarWorkflow?.dispose();
    cancelShiftTransactionCalendarSyncPreview();
    auth.removeListener(_onAuthChanged);
    auth.dispose();
    super.dispose();
  }
}

class _PendingShiftTransactionCalendarSync {
  const _PendingShiftTransactionCalendarSync({
    required this.transactionId,
    required this.transactionVersion,
    required this.sourceSchedule,
    required this.schedule,
    required this.workflow,
    required this.calendarId,
    required this.syncTargets,
  });

  final String transactionId;
  final int transactionVersion;
  final Schedule sourceSchedule;
  final Schedule schedule;
  final ShiftCalendarWorkflowController workflow;
  final String calendarId;
  final List<ShiftTransactionTransferSyncTarget> syncTargets;
}

class _ShiftOverride {
  const _ShiftOverride({
    required this.category,
    required this.excluded,
    required this.start,
    required this.end,
    required this.customTitle,
    required this.calendarColorId,
  });

  final ShiftCategory category;
  final bool excluded;
  final DateTime start;
  final DateTime end;
  final String? customTitle;
  final String? calendarColorId;
}
